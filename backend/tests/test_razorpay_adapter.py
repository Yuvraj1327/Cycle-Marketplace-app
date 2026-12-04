"""Razorpay adapter: request shape, public client payload, signature verification and event mapping (HTTP is mocked; no network)."""
import hashlib
import hmac
import json
from decimal import Decimal

import httpx
import pytest

from app.integrations.payments.base import InvalidWebhookSignature, PaymentProviderError
from app.integrations.payments.razorpay import RazorpayProvider, to_paise
from app.integrations.payments.registry import get_payment_provider

WH = "whsec_razorpay_test"


def make(handler, *, key_id="rzp_test_abc", key_secret="sekret", webhook=WH):
    return RazorpayProvider(key_id, key_secret, webhook, client=httpx.Client(transport=httpx.MockTransport(handler)))


def signed(body: dict, event_id="evt_1", secret=WH):
    raw = json.dumps(body).encode()
    return raw, {"x-razorpay-signature": hmac.new(secret.encode(), raw, hashlib.sha256).hexdigest(), "x-razorpay-event-id": event_id}


def test_not_configured_without_all_three_secrets():
    assert not RazorpayProvider("", "s", "w").is_configured()
    assert not RazorpayProvider("k", "", "w").is_configured()
    assert not RazorpayProvider("k", "s", "").is_configured()
    assert RazorpayProvider("k", "s", "w").is_configured()


def test_registry_selects_razorpay_only_when_configured(monkeypatch):
    from app.core.config import get_settings
    monkeypatch.setenv("PAYMENT_PROVIDER", "razorpay")
    monkeypatch.setenv("PAYMENT_PROVIDER_KEY_ID", "rzp_test_abc")
    monkeypatch.setenv("PAYMENT_PROVIDER_KEY_SECRET", "sekret")
    monkeypatch.setenv("PAYMENT_WEBHOOK_SECRET", "w")
    get_settings.cache_clear()
    try:
        p = get_payment_provider()
        assert p.name == "razorpay" and p.is_configured()
    finally:
        get_settings.cache_clear()


def test_create_payment_sends_paise_and_returns_only_public_values():
    seen = {}

    def handler(req: httpx.Request):
        seen["url"], seen["auth"], seen["body"] = str(req.url), req.headers["authorization"], json.loads(req.content)
        return httpx.Response(200, json={"id": "order_ABC", "amount": 123450, "currency": "INR"})

    init = make(handler).create_payment(reference="5f0c2a52-1111-2222-3333-444455556666", amount=Decimal("1234.50"), currency="INR",
                                        customer_id="cust-1", description="Order CM-1")
    assert seen["url"] == "https://api.razorpay.com/v1/orders"
    assert seen["body"]["amount"] == 123450 and seen["body"]["currency"] == "INR"
    assert seen["auth"].startswith("Basic ")
    assert init.provider_order_id == "order_ABC"
    assert init.client_payload == {"provider": "razorpay", "key_id": "rzp_test_abc", "order_id": "order_ABC", "amount": 123450, "currency": "INR"}
    assert "sekret" not in json.dumps(init.client_payload) and WH not in json.dumps(init.client_payload)


def test_create_payment_provider_errors_become_payment_provider_error():
    with pytest.raises(PaymentProviderError):
        make(lambda r: httpx.Response(401, json={"error": {"description": "Authentication failed"}})).create_payment(
            reference="r", amount=Decimal("500"), currency="INR", customer_id="c", description="d")

    def boom(_req):
        raise httpx.ConnectError("down")
    with pytest.raises(PaymentProviderError):
        make(boom).create_payment(reference="r", amount=Decimal("500"), currency="INR", customer_id="c", description="d")


def test_rounding_to_paise():
    assert to_paise(Decimal("10.005")) == 1001 and to_paise(Decimal("499")) == 49900


def payment_event(event, status_amount=49900, order_id="order_ABC", **extra):
    return {"event": event, "payload": {"payment": {"entity": {"id": "pay_1", "order_id": order_id, "amount": status_amount, "currency": "INR", **extra}}}}


def test_webhook_rejects_bad_or_missing_signature():
    p = make(lambda r: httpx.Response(200, json={}))
    raw, headers = signed(payment_event("payment.captured"))
    for h in ({}, {"x-razorpay-signature": "00" * 32}, {"x-razorpay-signature": ""}):
        with pytest.raises(InvalidWebhookSignature):
            p.parse_webhook(h, raw)
    raw2, headers2 = signed(payment_event("payment.captured"), secret="someone_else")
    with pytest.raises(InvalidWebhookSignature):
        p.parse_webhook(headers2, raw2)
    # a body altered after signing is rejected
    with pytest.raises(InvalidWebhookSignature):
        p.parse_webhook(headers, raw + b" ")


def test_webhook_captured_maps_to_succeeded_in_rupees():
    p = make(lambda r: httpx.Response(200, json={}))
    raw, headers = signed(payment_event("payment.captured"), event_id="evt_42")
    (ev,) = p.parse_webhook(headers, raw)
    assert (ev.event_id, ev.event_type, ev.provider_order_id, ev.provider_payment_id) == ("evt_42", "payment.succeeded", "order_ABC", "pay_1")
    assert ev.amount == Decimal("499.00") and ev.currency == "INR"


def test_webhook_failed_and_authorized_and_ignored_events():
    p = make(lambda r: httpx.Response(200, json={}))
    raw, h = signed(payment_event("payment.failed", error_description="Card declined"))
    (ev,) = p.parse_webhook(h, raw)
    assert ev.event_type == "payment.failed" and ev.failure_reason == "Card declined"
    raw, h = signed(payment_event("payment.authorized"))
    assert p.parse_webhook(h, raw)[0].event_type == "payment.processing"
    for ignored in ("refund.created", "payment.dispute.created"):
        raw, h = signed(payment_event(ignored))
        assert p.parse_webhook(h, raw) == []


def test_webhook_refund_events():
    p = make(lambda r: httpx.Response(200, json={}))
    body = {"event": "refund.processed", "payload": {"refund": {"entity": {"id": "rfnd_1", "payment_id": "pay_1", "amount": 10000, "currency": "INR"}}}}
    raw, h = signed(body)
    (ev,) = p.parse_webhook(h, raw)
    assert (ev.event_type, ev.provider_refund_id, ev.provider_payment_id, ev.amount) == ("refund.processed", "rfnd_1", "pay_1", Decimal("100.00"))


def test_refund_and_fetch_payment():
    def handler(req: httpx.Request):
        if req.url.path.endswith("/refund"):
            assert json.loads(req.content)["amount"] == 25000
            return httpx.Response(200, json={"id": "rfnd_9", "status": "processed"})
        return httpx.Response(200, json={"items": [{"id": "pay_a", "status": "failed", "amount": 25000, "currency": "INR", "error_description": "bad"},
                                                   {"id": "pay_b", "status": "captured", "amount": 25000, "currency": "INR"}]})
    p = make(handler)
    r = p.refund(provider_payment_id="pay_b", amount=Decimal("250"), currency="INR", reference="ref-1")
    assert (r.provider_refund_id, r.status) == ("rfnd_9", "processed")
    st = p.fetch_payment(provider_order_id="order_ABC")
    assert (st.status, st.provider_payment_id, st.amount) == ("succeeded", "pay_b", Decimal("250.00"))


def test_order_paid_maps_to_succeeded_with_the_payment_entity():
    p = make(lambda r: httpx.Response(200, json={}))
    body = payment_event("order.paid")
    body["payload"]["order"] = {"entity": {"id": "order_ABC", "amount_paid": 49900, "status": "paid"}}
    raw, h = signed(body, event_id="evt_op")
    (ev,) = p.parse_webhook(h, raw)
    assert (ev.event_type, ev.provider_order_id, ev.provider_payment_id, ev.amount) == ("payment.succeeded", "order_ABC", "pay_1", Decimal("499.00"))


def test_both_webhook_urls_are_mounted(client):
    # the canonical path and the Razorpay-dashboard alias reach the same handler (no provider configured here -> 503, never 404)
    for path in ("/api/v1/payments/webhook", "/api/v1/payments/razorpay/webhook"):
        assert client.post(path, content=b"{}").status_code != 404


# ---------------------------------------------------------------------------------------- end to end (real adapter + app + fake database)
ALIAS = "/api/v1/payments/razorpay/webhook"


@pytest.fixture
def rz_world(world, client):
    """The `world` fixture, but with the REAL Razorpay adapter (HTTP mocked) instead of the test double."""
    from app.core.dependencies import get_provider

    def handler(req: httpx.Request):
        body = json.loads(req.content)
        return httpx.Response(200, json={"id": "order_RZ1", "amount": body["amount"], "currency": body["currency"]})
    rz = make(handler)
    client.app.dependency_overrides[get_provider] = lambda: rz        # the app object the test client really serves
    return world


def rz_post(client, body: dict, *, event_id, sig=None, path=ALIAS):
    raw = json.dumps(body).encode()
    good = hmac.new(WH.encode(), raw, hashlib.sha256).hexdigest()
    return client.post(path, content=raw, headers={"x-razorpay-signature": good if sig is None else sig, "x-razorpay-event-id": event_id, "content-type": "application/json"})


def test_razorpay_webhook_end_to_end_marks_paid_once(client, rz_world):
    w = rz_world
    w.add(w.bike, 1)
    r = w.checkout({"payment_method": "online"})
    assert r.status_code == 201, r.text
    assert r.json()["client_payload"]["order_id"] == "order_RZ1" and r.json()["client_payload"]["amount"] == 100000
    pay = w.db.tables["payments"][0]
    assert pay["provider"] == "razorpay" and pay["provider_order_id"] == "order_RZ1" and pay["status"] == "processing"

    captured = payment_event("payment.captured", status_amount=100000, order_id="order_RZ1")

    # 1. bad / missing signature on BOTH paths: rejected, nothing changes, nothing recorded
    for path in (ALIAS, "/api/v1/payments/webhook"):
        for sig in ("", "deadbeef", "0" * 64):
            res = rz_post(client, captured, event_id="evt_bad", sig=sig, path=path)
            assert res.status_code == 400 and res.json()["error"]["code"] == "invalid_signature"
    assert pay["status"] == "processing" and w.db.tables["orders"][0]["status"] == "pending"
    assert not w.db.tables.get("payment_events")

    # 2. a correctly signed payment.captured marks it paid and confirms the order
    res = rz_post(client, captured, event_id="evt_cap")
    assert res.status_code == 200 and res.json()["results"][0]["outcome"] == "applied"
    assert w.db.tables["payments"][0]["status"] == "successful" and w.db.tables["orders"][0]["status"] == "confirmed"
    assert w.db.tables["payments"][0]["provider_payment_id"] == "pay_1"

    # 3. Razorpay's retry of the same event, and the accompanying order.paid, are 200s that change nothing
    assert rz_post(client, captured, event_id="evt_cap").json()["results"][0]["outcome"] == "duplicate"
    paid = payment_event("order.paid", status_amount=100000, order_id="order_RZ1")
    assert rz_post(client, paid, event_id="evt_op").json()["results"][0]["outcome"] == "already_applied"
    assert len(w.db.tables["payments"]) == 1

    # 4. events we do not act on are acknowledged with 2xx so Razorpay stops retrying
    res = rz_post(client, {"event": "refund.created", "payload": {}}, event_id="evt_ignored")
    assert res.status_code == 200 and res.json() == {"received": 0, "results": []}


def test_razorpay_webhook_wrong_amount_is_not_marked_paid(client, rz_world):
    w = rz_world
    w.add(w.bike, 1)
    assert w.checkout({"payment_method": "online"}).status_code == 201
    res = rz_post(client, payment_event("payment.captured", status_amount=100, order_id="order_RZ1"), event_id="evt_short")
    assert res.status_code == 200 and res.json()["results"][0]["outcome"] == "amount_mismatch"
    assert w.db.tables["payments"][0]["status"] == "processing" and w.db.tables["orders"][0]["status"] == "pending"


def test_razorpay_failed_payment_event(client, rz_world):
    w = rz_world
    w.add(w.bike, 1)
    assert w.checkout({"payment_method": "online"}).status_code == 201
    res = rz_post(client, payment_event("payment.failed", status_amount=100000, order_id="order_RZ1", error_description="Card declined"), event_id="evt_fail")
    assert res.json()["results"][0]["outcome"] == "applied"
    assert w.db.tables["payments"][0]["status"] == "failed"
