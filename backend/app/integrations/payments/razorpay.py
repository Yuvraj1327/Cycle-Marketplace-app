"""Razorpay adapter (Orders API + Standard Checkout + webhooks). Works with Test Mode (`rzp_test_...`) and Live keys alike.

  create_payment : POST /v1/orders (amount in paise)  -> provider_order_id = Razorpay `order_...`
  client_payload : PUBLIC values only (key id, order id, amount, currency) for the app's Standard Checkout; the key SECRET never leaves the server
  parse_webhook  : HMAC-SHA256 of the RAW body with the *webhook* secret must equal `X-Razorpay-Signature`; anything else raises InvalidWebhookSignature
  refund         : POST /v1/payments/{id}/refund
  fetch_payment  : GET  /v1/orders/{id}/payments (used by admin reconcile)

Configuration (server side only): PAYMENT_PROVIDER=razorpay, PAYMENT_PROVIDER_KEY_ID, PAYMENT_PROVIDER_KEY_SECRET, PAYMENT_WEBHOOK_SECRET.
Without all three secrets the adapter reports "not configured" instead of accepting orders it could never confirm."""
import hashlib
import json
import logging
from decimal import ROUND_HALF_UP, Decimal
from typing import Any, Mapping

import httpx

from app.core.config import Settings
from app.integrations.payments.base import (
    InvalidWebhookSignature,
    PaymentInitiation,
    PaymentProviderError,
    ProviderPaymentState,
    ProviderRefund,
    WebhookEvent,
    verify_hmac_sha256,
)

logger = logging.getLogger(__name__)

API_BASE = "https://api.razorpay.com/v1"
TIMEOUT = httpx.Timeout(15.0, connect=5.0)

# Razorpay webhook event -> canonical event (see base.PAYMENT_EVENTS). Everything else is acknowledged and ignored.
#   payment.captured and order.paid both mean "money received" and both carry the payment entity; they arrive as two events with different ids, so
#   whichever lands second is reported by apply_payment_event as `already_applied` (no double processing).
EVENT_MAP = {
    "payment.captured": "payment.succeeded",
    "order.paid": "payment.succeeded",
    "payment.failed": "payment.failed",
    "payment.authorized": "payment.processing",
    "refund.processed": "refund.processed",
    "refund.failed": "refund.failed",
}


def to_paise(amount: Decimal) -> int:
    return int((Decimal(amount) * 100).quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def from_paise(paise: Any) -> Decimal | None:
    return None if paise is None else (Decimal(int(paise)) / 100).quantize(Decimal("0.01"))


class RazorpayProvider:
    name = "razorpay"

    def __init__(self, key_id: str, key_secret: str, webhook_secret: str, *, client: httpx.Client | None = None):
        self.key_id, self.key_secret, self.webhook_secret = key_id.strip(), key_secret.strip(), webhook_secret.strip()
        self._client = client

    # ------------------------------------------------------------------ plumbing
    def is_configured(self) -> bool:
        return bool(self.key_id and self.key_secret and self.webhook_secret)

    def _request(self, method: str, path: str, **kw) -> dict:
        try:
            if self._client is not None:
                res = self._client.request(method, f"{API_BASE}{path}", auth=(self.key_id, self.key_secret), **kw)
            else:
                with httpx.Client(timeout=TIMEOUT) as c:
                    res = c.request(method, f"{API_BASE}{path}", auth=(self.key_id, self.key_secret), **kw)
        except httpx.HTTPError as exc:
            logger.error("razorpay %s %s unreachable: %s", method, path, exc.__class__.__name__)
            raise PaymentProviderError() from exc
        if res.status_code >= 400:
            # log Razorpay's reason (never the credentials) so a wrong key / bad amount is diagnosable from the server logs
            logger.error("razorpay %s %s -> HTTP %s: %s", method, path, res.status_code, res.text[:500])
            raise PaymentProviderError()
        try:
            return res.json()
        except ValueError as exc:
            raise PaymentProviderError() from exc

    # ------------------------------------------------------------------ contract
    def create_payment(self, *, reference: str, amount: Decimal, currency: str, customer_id: str, description: str) -> PaymentInitiation:
        paise = to_paise(amount)
        if paise < 100:
            logger.error("razorpay requires at least 1.00 %s; got %s", currency, amount)
            raise PaymentProviderError()
        data = self._request("POST", "/orders", json={
            "amount": paise, "currency": currency.upper(), "receipt": reference[:40],
            "notes": {"payment_id": reference, "customer_id": customer_id, "description": description[:200]}})
        order_id = data.get("id")
        if not order_id:
            raise PaymentProviderError()
        return PaymentInitiation(provider_order_id=order_id, client_payload=self.client_payload(provider_order_id=order_id, amount=amount, currency=currency))

    def client_payload(self, *, provider_order_id: str, amount: Decimal, currency: str) -> dict[str, Any]:
        return {"provider": self.name, "key_id": self.key_id, "order_id": provider_order_id, "amount": to_paise(amount), "currency": currency.upper()}

    def parse_webhook(self, headers: Mapping[str, str], body: bytes) -> list[WebhookEvent]:
        if not self.webhook_secret or not verify_hmac_sha256(self.webhook_secret, body, headers.get("x-razorpay-signature", "")):
            raise InvalidWebhookSignature()
        try:
            data = json.loads(body)
        except ValueError as exc:
            raise InvalidWebhookSignature() from exc
        raw_type = data.get("event", "")
        event_type = EVENT_MAP.get(raw_type)
        if event_type is None:
            return []                                              # e.g. order.paid, refund.created: acknowledged, nothing to apply
        # X-Razorpay-Event-Id is unique per event and identical on retries; fall back to a body hash so duplicates are still caught
        event_id = headers.get("x-razorpay-event-id") or "body:" + hashlib.sha256(body).hexdigest()
        entities = (data.get("payload") or {})
        if event_type.startswith("refund."):
            rf = (entities.get("refund") or {}).get("entity") or {}
            pay = (entities.get("payment") or {}).get("entity") or {}
            return [WebhookEvent(event_id=event_id, event_type=event_type, provider_payment_id=rf.get("payment_id") or pay.get("id"),
                                 provider_refund_id=rf.get("id"), amount=from_paise(rf.get("amount")), currency=rf.get("currency"),
                                 failure_reason=rf.get("error_description") if event_type == "refund.failed" else None)]
        pay = (entities.get("payment") or {}).get("entity") or {}
        return [WebhookEvent(event_id=event_id, event_type=event_type, provider_order_id=pay.get("order_id"), provider_payment_id=pay.get("id"),
                             amount=from_paise(pay.get("amount")), currency=(pay.get("currency") or "").upper() or None,
                             failure_reason=pay.get("error_description") if event_type == "payment.failed" else None)]

    def refund(self, *, provider_payment_id: str, amount: Decimal, currency: str, reference: str) -> ProviderRefund:
        data = self._request("POST", f"/payments/{provider_payment_id}/refund", json={
            "amount": to_paise(amount), "receipt": reference[:40], "notes": {"reference": reference}})
        if not data.get("id"):
            raise PaymentProviderError()
        return ProviderRefund(provider_refund_id=data["id"], status="processed" if data.get("status") == "processed" else "pending")

    def fetch_payment(self, *, provider_order_id: str) -> ProviderPaymentState:
        items = self._request("GET", f"/orders/{provider_order_id}/payments").get("items") or []
        by_status = {s: next((p for p in reversed(items) if p.get("status") == s), None) for s in ("captured", "authorized", "failed")}
        for rz_status, canonical in (("captured", "succeeded"), ("authorized", "processing"), ("failed", "failed")):
            p = by_status[rz_status]
            if p:
                return ProviderPaymentState(status=canonical, provider_payment_id=p.get("id"), amount=from_paise(p.get("amount")),
                                            currency=(p.get("currency") or "").upper() or None,
                                            failure_reason=p.get("error_description") if canonical == "failed" else None)
        return ProviderPaymentState(status="pending", provider_payment_id=None, amount=None, currency=None)


def build_razorpay(settings: Settings) -> RazorpayProvider:
    return RazorpayProvider(settings.payment_provider_key_id, settings.payment_provider_key_secret, settings.payment_webhook_secret)
