"""Product ratings & reviews.

Rules (enforced here AND by the database trigger in migration 24, so neither layer is trusted alone):
  * a customer can review an order item only when it was DELIVERED, its order is not cancelled and the order's payment is verified (successful);
  * one review per (customer, order item); the product is taken from the order item, never from the request;
  * only the author can edit; product / customer / order item never change;
  * 0-2 optional photos. The app uploads them straight to Storage (bucket `review-images`, path <customer_id>/<order_item_id>/<file>, 5 MB,
    jpeg/png/webp); this service re-validates the path and the stored file before saving the reference.
Reads of published reviews run as the public (anon) client, so RLS applies; writes and the order lookups use the service role, always filtered
by the signed-in customer's id.
"""
from __future__ import annotations

import logging
import re
from datetime import datetime, timezone
from uuid import UUID

from app.core.config import get_settings
from app.core.dependencies import CurrentUser
from app.core.exceptions import NotFoundError, conflict, unprocessable
from app.integrations.supabase import delete_storage_object, head_public_object, public_storage_url
from app.repositories.product_repository import ProductRepository
from app.repositories.review_repository import ReviewRepository
from app.schemas.review import ReviewCreate, ReviewUpdate
from app.services import _catalog

logger = logging.getLogger(__name__)
BUCKET = "review-images"
ALLOWED_TYPES = {"image/jpeg", "image/png", "image/webp"}
_FILE = re.compile(r"^[A-Za-z0-9_\-. ]{1,120}\.(jpg|jpeg|png|webp)$", re.IGNORECASE)
REASONS = {
    "not_delivered": "You can review this item once it has been delivered.",
    "cancelled": "Cancelled orders cannot be reviewed.",
    "unpaid": "You can review this item once the payment is verified.",
    "no_product": "This product is no longer available to review.",
}


def display_name(full_name: str | None) -> str:
    """'Asha Rao Kulkarni' -> 'Asha K.'; never an e-mail, phone or full surname."""
    parts = (full_name or "").split()
    if not parts:
        return "Customer"
    return parts[0] if len(parts) == 1 else f"{parts[0]} {parts[-1][0].upper()}."


def ineligible_reason(order: dict | None, vendor_order: dict | None, item: dict) -> str | None:
    if order is None or vendor_order is None or not item.get("product_id"):
        return "no_product"
    if order["status"] == "cancelled" or vendor_order["status"] == "cancelled":
        return "cancelled"
    if vendor_order["status"] != "delivered":
        return "not_delivered"
    if order["payment_status"] != "successful":
        return "unpaid"
    return None


def review_out(row: dict, names: dict[str, str]) -> dict:
    return {
        "id": row["id"], "product_id": row["product_id"], "order_item_id": row["order_item_id"], "rating": row["rating"], "body": row["body"],
        "images": [{"path": p, "url": public_storage_url(BUCKET, p)} for p in row.get("image_paths") or []],
        "reviewer_name": display_name(names.get(row["customer_id"])), "verified_purchase": True,
        "edited": bool(row.get("edited_at")), "created_at": row["created_at"], "updated_at": row["updated_at"],
    }


class ReviewService:
    def __init__(self, public_db, admin_db):
        self.public_products = ProductRepository(public_db)
        self.public_reviews = ReviewRepository(public_db)
        self.reviews = ReviewRepository(admin_db)       # service role: writes, stats, order lookups

    # ---------------------------------------------------------------- public reads
    def list_for_product(self, product_id: UUID, page: int, limit: int) -> dict:
        self._visible_product(product_id)
        rows, total = self.public_reviews.for_product(str(product_id), page=page, limit=limit)
        names = self.reviews.names(sorted({r["customer_id"] for r in rows}))
        return {**_catalog.page([review_out(r, names) for r in rows], total, page, limit), "summary": self._summary(str(product_id))}

    # ---------------------------------------------------------------- customer
    def mine_for_product(self, user: CurrentUser, product_id: UUID) -> dict:
        self._visible_product(product_id)
        pid = str(product_id)
        mine = self.reviews.for_customer(user.id, product_id=pid)
        reviewed_items = {r["order_item_id"] for r in mine}
        orders = {o["id"]: o for o in self.reviews.paid_orders_of(user.id)}
        items = self.reviews.items_of_orders(list(orders), pid)
        vos = {v["id"]: v for v in self.reviews.vendor_orders(sorted({i["vendor_order_id"] for i in items}))}
        eligible = next((i["id"] for i in items if i["id"] not in reviewed_items
                         and ineligible_reason(orders.get(i["order_id"]), vos.get(i["vendor_order_id"]), i) is None), None)
        return {"review": review_out(mine[0], {user.id: user.profile.get("full_name")}) if mine else None, "eligible_order_item_id": eligible}

    def order_status(self, user: CurrentUser, order_id: UUID) -> list[dict]:
        orders = self.reviews.paid_orders_of(user.id, str(order_id))
        if not orders:
            raise NotFoundError("Order not found.")      # also the answer for somebody else's order
        items = self.reviews.items_of_orders([orders[0]["id"]])
        vos = {v["id"]: v for v in self.reviews.vendor_orders(sorted({i["vendor_order_id"] for i in items}))}
        mine = {r["order_item_id"]: r for r in self.reviews.for_customer(user.id, order_item_ids=[i["id"] for i in items])}
        names = {user.id: user.profile.get("full_name")}
        out = []
        for i in items:
            review = mine.get(i["id"])
            reason = None if review else ineligible_reason(orders[0], vos.get(i["vendor_order_id"]), i)
            out.append({"order_item_id": i["id"], "product_id": i.get("product_id"), "product_name": i["product_name"],
                        "can_review": review is None and reason is None, "reason": REASONS.get(reason) if reason else None,
                        "review": review_out(review, names) if review else None})
        return out

    def create(self, user: CurrentUser, data: ReviewCreate) -> dict:
        item_id = str(data.order_item_id)
        item = self.reviews.order_item(item_id)
        orders = self.reviews.paid_orders_of(user.id, item["order_id"]) if item else []
        if item is None or not orders:
            raise NotFoundError("Order item not found.")  # not yours looks the same as not existing
        vo = next(iter(self.reviews.vendor_orders([item["vendor_order_id"]])), None)
        reason = ineligible_reason(orders[0], vo, item)
        if reason:
            raise conflict("review_not_eligible", REASONS[reason])
        if self.reviews.for_customer(user.id, order_item_ids=[item_id]):
            raise conflict("review_exists", "You have already reviewed this item. Edit your review instead.")
        self._check_images(user, item_id, data.image_paths)
        row = self.reviews.add({"product_id": item["product_id"], "customer_id": user.id, "order_item_id": item_id, "rating": data.rating,
                                "body": data.body.strip(), "image_paths": data.image_paths})
        return review_out(row, {user.id: user.profile.get("full_name")})

    def update(self, user: CurrentUser, review_id: UUID, data: ReviewUpdate) -> dict:
        row = self.reviews.find(str(review_id), customer_id=user.id)
        if row is None:
            raise NotFoundError("Review not found.")      # somebody else's review looks the same as a missing one
        values: dict = {}
        if data.rating is not None:
            values["rating"] = data.rating
        if data.body is not None:
            values["body"] = data.body.strip()
        if data.image_paths is not None:
            self._check_images(user, row["order_item_id"], data.image_paths, keep=row.get("image_paths") or [])
            values["image_paths"] = data.image_paths
        if not values:
            raise unprocessable("nothing_to_update", "Send at least one of rating, body or image_paths.")
        values["edited_at"] = datetime.now(timezone.utc).isoformat()
        updated = self.reviews.modify(row["id"], values)
        for gone in set(row.get("image_paths") or []) - set(updated.get("image_paths") or []):
            try:
                delete_storage_object(user.access_token, BUCKET, gone)      # as the user: storage RLS applies; best effort
            except Exception:  # noqa: BLE001 - a leftover file must never fail the edit
                logger.warning("could not delete review photo %s", gone)
        return review_out(updated, {user.id: user.profile.get("full_name")})

    # ---------------------------------------------------------------- helpers
    def _visible_product(self, product_id: UUID) -> dict:
        row = self.public_products.find(str(product_id))
        if row is None or not row["is_active"] or row["approval_status"] != "approved":
            raise NotFoundError("Product not found.")
        return row

    def _summary(self, product_id: str) -> dict:
        s = self.reviews.stats(product_id)
        dist = {str(n): int(s.get(f"rating_{n}") or 0) for n in range(1, 6)}
        return {"average_rating": float(s.get("average_rating") or 0), "review_count": int(s.get("review_count") or 0), "distribution": dist}

    @staticmethod
    def _check_images(user: CurrentUser, item_id: str, paths: list[str], keep: list[str] | None = None) -> None:
        for path in paths:
            parts = path.split("/")
            if not (len(parts) == 3 and parts[0] == user.id and parts[1] == item_id and _FILE.match(parts[2]) and ".." not in path):
                raise unprocessable("invalid_image_path", f"Photo paths must look like '{user.id}/{item_id}/<file>.jpg|png|webp'.")
        for path in paths:
            if keep and path in keep:
                continue            # already validated when it was first saved
            info = head_public_object(BUCKET, path)
            if info is None:
                raise unprocessable("image_not_uploaded", "No file was found at that path. Upload the photo first.")
            _, content_type, size = info
            if content_type not in ALLOWED_TYPES:
                raise unprocessable("unsupported_image_type", "Only JPEG, PNG or WebP photos are allowed.")
            if size > get_settings().max_image_bytes:
                raise unprocessable("image_too_large", f"Photos must be at most {get_settings().max_image_bytes // (1024 * 1024)} MB.")
