from postgrest.types import CountMethod

from app.repositories.base import BaseRepository, Row


class ReviewRepository(BaseRepository):
    table = "product_reviews"

    def __init__(self, client):
        super().__init__(client)

    def for_product(self, product_id: str, *, page: int, limit: int) -> tuple[list[Row], int]:
        q = (self.client.table(self.table).select("*", count=CountMethod.exact).eq("product_id", product_id).eq("is_published", True)
             .order("created_at", desc=True).order("id"))
        offset = (page - 1) * limit
        res = self._run(q.range(offset, offset + limit - 1))
        return res.data, res.count or 0

    def find(self, review_id: str, *, customer_id: str | None = None) -> Row | None:
        q = self.client.table(self.table).select("*").eq("id", review_id)
        if customer_id:
            q = q.eq("customer_id", customer_id)
        res = self._run(q.limit(1))
        return res.data[0] if res.data else None

    def for_customer(self, customer_id: str, *, product_id: str | None = None, order_item_ids: list[str] | None = None) -> list[Row]:
        q = self.client.table(self.table).select("*").eq("customer_id", customer_id)
        if product_id:
            q = q.eq("product_id", product_id)
        if order_item_ids is not None:
            if not order_item_ids:
                return []
            q = q.in_("order_item_id", order_item_ids)
        return self._run(q.order("created_at", desc=True)).data

    def stats(self, product_id: str) -> Row:
        """Average / count / distribution computed by the database from the real rows (service-role only)."""
        data = self._run(self.client.rpc("product_review_stats", {"p_product_id": product_id})).data
        row = data[0] if isinstance(data, list) and data else data
        return row if isinstance(row, dict) else {}

    def add(self, values: Row) -> Row:
        return self.create(values)

    def modify(self, review_id: str, values: Row) -> Row:
        return self.update(review_id, values)

    # ---- order data the eligibility rules need (read with the service role; always filtered by the caller's id)
    def order_item(self, item_id: str) -> Row | None:
        res = self._run(self.client.table("order_items").select("*").eq("id", item_id).limit(1))
        return res.data[0] if res.data else None

    def paid_orders_of(self, customer_id: str, order_id: str | None = None) -> list[Row]:
        q = self.client.table("orders").select("id,status,payment_status").eq("customer_id", customer_id)
        if order_id:
            q = q.eq("id", order_id)
        return self._run(q).data

    def items_of_orders(self, order_ids: list[str], product_id: str | None = None) -> list[Row]:
        if not order_ids:
            return []
        q = self.client.table("order_items").select("*").in_("order_id", order_ids)
        if product_id:
            q = q.eq("product_id", product_id)
        return self._run(q.order("created_at").order("id")).data

    def vendor_orders(self, ids: list[str]) -> list[Row]:
        if not ids:
            return []
        return self._run(self.client.table("vendor_orders").select("id,status").in_("id", ids)).data

    def names(self, user_ids: list[str]) -> dict[str, str]:
        if not user_ids:
            return {}
        rows = self._run(self.client.table("profiles").select("id,full_name").in_("id", user_ids)).data
        return {r["id"]: r.get("full_name") or "" for r in rows}
