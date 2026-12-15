"""Public marketplace browsing: listing, search, filters, sorting, detail, featured."""

from __future__ import annotations

from decimal import Decimal
from uuid import UUID

from app.core.exceptions import BadRequestError, NotFoundError
from app.core.search import contains_pattern, sanitize_term
from app.repositories.category_repository import CategoryRepository
from app.repositories.product_repository import ProductFilters, ProductRepository
from app.services import _catalog
from app.services.category_service import descendants

POOL = 60            # candidates fetched per section before ranking (the newest in-stock public listings)
BAND = Decimal("0.3")  # "similar" price band: +/-30% of the viewed product


class CatalogService:
    def __init__(self, db):
        self.db = db
        self.products = ProductRepository(db)
        self.categories = CategoryRepository(db)

    def list(self, *, q: str | None, category_id: UUID | None, product_type: str | None, min_price: Decimal | None,
             max_price: Decimal | None, brand: str | None, condition: str | None, in_stock: bool | None,
             sort_by: str, page: int, limit: int) -> dict:
        if min_price is not None and max_price is not None and min_price > max_price:
            raise BadRequestError("min_price cannot be greater than max_price.")
        term = sanitize_term(q) if q else None
        brand_term = sanitize_term(brand, 100) if brand else None
        if (q and q.strip() and not term) or (brand and brand.strip() and not brand_term):
            return _catalog.page([], 0, page, limit)   # a search that reduces to nothing matches nothing (not everything)
        f = ProductFilters(
            q=term or None, product_type=product_type, min_price=min_price, max_price=max_price,
            brand=brand_term or None, condition=condition, in_stock=in_stock, public_only=True,
        )
        if term:
            f.q_category_ids = self.categories.search_ids(contains_pattern(term))   # "product category" search
        if category_id:
            f.category_ids = descendants(self.categories.list_all(active_only=True), str(category_id))
        rows, total = self.products.search(f, sort=sort_by, page=page, limit=limit)
        ctx = _catalog.load_context(self.db, rows)
        return _catalog.page([_catalog.summary(r, ctx) for r in rows], total, page, limit)

    def featured(self, limit: int) -> list[dict]:
        rows, _ = self.products.search(ProductFilters(is_featured=True, public_only=True), sort="newest", page=1, limit=limit)
        ctx = _catalog.load_context(self.db, rows)
        return [_catalog.summary(r, ctx) for r in rows]

    def detail(self, product_id: UUID) -> dict:
        row = self.products.find(str(product_id))
        # anon RLS already hides unapproved/inactive/suspended-vendor listings; checked again explicitly
        if row is None or not row["is_active"] or row["approval_status"] != "approved":
            raise NotFoundError("Product not found.")
        ctx = _catalog.load_context(self.db, [row], with_categories=True)
        return _catalog.detail(row, ctx)

    # ---- recommendations ----------------------------------------------------------------
    def recommendations(self, product_id: UUID, limit: int) -> dict:
        """Related (same category) / More from this category (whole category tree) / Similar (same type, same brand or price band).
        Always public + in stock, never the viewed product, and no product appears in two sections. A fixed number of queries."""
        cur = self.products.find(str(product_id))
        if cur is None or not cur["is_active"] or cur["approval_status"] != "approved":
            raise NotFoundError("Product not found.")
        seen = {cur["id"]}

        def fetch(f: ProductFilters, sort: str = "newest") -> list[dict]:
            f.public_only, f.in_stock = True, True
            return self.products.search(f, sort=sort, page=1, limit=POOL)[0]

        def pick(rows: list[dict], key=None) -> list[dict]:
            fresh = [r for r in rows if r["id"] not in seen]
            if key:
                fresh.sort(key=key)   # stable: ties keep the newest-first order of the query
            out = fresh[:limit]
            seen.update(r["id"] for r in out)
            return out

        brand = (cur.get("brand") or "").strip().lower()
        price = Decimal(str(cur["price"]))

        def closeness(r: dict):
            return ((r.get("brand") or "").strip().lower() != brand or not brand, abs(Decimal(str(r["price"])) - price))

        cats = self.categories.list_all(active_only=True)
        by_id = {c["id"]: c for c in cats}
        own = by_id.get(cur["category_id"])
        root = own
        while root is not None and root.get("parent_id") in by_id:
            root = by_id[root["parent_id"]]

        related = pick(fetch(ProductFilters(category_ids=[cur["category_id"]])), closeness)
        tree = descendants(cats, root["id"]) if root else [cur["category_id"]]
        more = pick(fetch(ProductFilters(category_ids=tree)))
        pool = fetch(ProductFilters(product_type=cur["product_type"], min_price=price * (1 - BAND), max_price=price * (1 + BAND)))
        brand_term = sanitize_term(cur["brand"], 100) if brand else ""
        if brand_term:   # same-brand listings of this type even outside the price band
            in_pool = {r["id"] for r in pool}
            pool += [r for r in fetch(ProductFilters(product_type=cur["product_type"], brand=brand_term)) if r["id"] not in in_pool]
        similar = pick(pool, closeness)

        ctx = _catalog.load_context(self.db, related + more + similar)
        brief = lambda c: {"id": c["id"], "name": c["name"]} if c else None  # noqa: E731
        return {
            "category": brief(own), "root_category": brief(root), "product_type": cur["product_type"],
            "related": [_catalog.summary(r, ctx) for r in related],
            "more_from_category": [_catalog.summary(r, ctx) for r in more],
            "similar": [_catalog.summary(r, ctx) for r in similar],
        }
