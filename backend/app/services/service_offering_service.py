"""Vendor-managed services (package/template, price, duration, included checklist activities, availability, capacity).
Vendor id always comes from the approved-vendor session."""
from __future__ import annotations

from uuid import UUID

from app.core.dependencies import ApprovedVendor
from app.core.exceptions import NotFoundError, conflict, unprocessable
from app.repositories.service_repository import ServiceCategoryRepository, VendorServiceRepository
from app.schemas.service import ServiceCreate, ServicePatch, ServiceReplace
from app.services import _catalog
from app.services import _service_views as sv
from app.services._updates import changes
from app.services.service_templates import DEFAULT_CATEGORY_SLUG, TEMPLATES

NULLABLE = {"description", "estimated_duration_minutes", "available_days"}


class ServiceOfferingService:
    def __init__(self, db):
        self.repo = VendorServiceRepository(db)
        self.categories = ServiceCategoryRepository(db)

    def list(self, vendor: ApprovedVendor, *, is_active, category_id, q, page: int, limit: int, template: str | None = None) -> dict:
        rows, total = self.repo.search(vendor_id=vendor.vendor["id"], is_active=is_active, category_id=str(category_id) if category_id else None, q_name=q, page=page, limit=limit,
                                       template=template)
        return _catalog.page(self._views(rows), total, page, limit)

    def templates(self, vendor: ApprovedVendor) -> list[dict]:
        """Manage Services screen: the standard packages with the vendor's own service for each (or null = not offered), and the custom option."""
        mine = {r["service_template"]: r for r in self.repo.templates_of(vendor.vendor["id"])}
        views = {v["id"]: v for v in self._views(list(mine.values()))}
        return [{**t, "service": views[mine[t["key"]]["id"]] if t["key"] in mine else None} for t in TEMPLATES]

    def get(self, vendor: ApprovedVendor, service_id: UUID) -> dict:
        return self._view(self._own(vendor, service_id))

    def create(self, vendor: ApprovedVendor, body: ServiceCreate) -> dict:
        values = {**body.model_dump(mode="json"), "vendor_id": vendor.vendor["id"]}
        values["service_category_id"] = self._category_for(body.service_category_id)
        self._check_activities(body.included_activity_ids)
        self._check_template(vendor, body.service_template, exclude_id=None)
        return self._view(self.repo.create(values))        # unique (vendor, category, name) / (vendor, package) -> 409 via the database

    def replace(self, vendor: ApprovedVendor, service_id: UUID, body: ServiceReplace) -> dict:
        current = self._own(vendor, service_id)
        values = body.model_dump(mode="json")
        values["service_category_id"] = self._category_for(body.service_category_id, keep=current["service_category_id"])
        self._check_activities(body.included_activity_ids)
        self._check_template(vendor, body.service_template, exclude_id=current["id"])
        return self._write(vendor, service_id, values)

    def patch(self, vendor: ApprovedVendor, service_id: UUID, body: ServicePatch) -> dict:
        current = self._own(vendor, service_id)
        values = changes(body, nullable=NULLABLE)
        if "service_category_id" in values:
            self._check_category(UUID(values["service_category_id"]))
        if "included_activity_ids" in values:
            self._check_activities(values["included_activity_ids"])
        if "service_template" in values:
            self._check_template(vendor, values["service_template"], exclude_id=current["id"])
        return self._write(vendor, service_id, values)

    def delete(self, vendor: ApprovedVendor, service_id: UUID) -> dict:
        """Hard-delete only a service that never received a booking; otherwise deactivate so booking history stays linked."""
        s = self._own(vendor, service_id)
        if self.repo.has_bookings(s["id"]):
            self.repo.modify(s["id"], {"is_active": False, "is_available": False}, vendor_id=vendor.vendor["id"])
            return {"result": "deactivated", "detail": "This service has bookings, so it was deactivated instead of deleted. Booking history is unchanged."}
        self.repo.remove(s["id"], vendor_id=vendor.vendor["id"])
        return {"result": "deleted", "detail": "Service deleted."}

    # ---------------- internals
    def _write(self, vendor: ApprovedVendor, service_id: UUID, values: dict) -> dict:
        row = self.repo.modify(str(service_id), values, vendor_id=vendor.vendor["id"])
        if row is None:
            raise NotFoundError("Service not found.")
        return self._view(row)

    def _own(self, vendor: ApprovedVendor, service_id: UUID) -> dict:
        row = self.repo.find(str(service_id), vendor_id=vendor.vendor["id"])
        if row is None:
            raise NotFoundError("Service not found.")          # also the answer for another vendor's service
        return row

    def _check_category(self, category_id: UUID) -> None:
        cat = self.categories.find(str(category_id))
        if cat is None or not cat["is_active"]:
            raise unprocessable("invalid_category", "Choose an existing, active service category (only administrators create categories).")

    def _category_for(self, category_id: UUID | None, *, keep: str | None = None) -> str:
        """The chosen category, else (on edit) the current one, else the existing seeded General Servicing category. Never creates a category."""
        if category_id is not None:
            self._check_category(category_id)
            return str(category_id)
        if keep:
            return keep
        default = self.repo.category_by_slug(DEFAULT_CATEGORY_SLUG)
        if default is None:
            raise unprocessable("invalid_category", "Choose a service category (no default category is available).")
        return default["id"]

    def _check_activities(self, ids: list[int]) -> None:
        if not ids:
            return
        active = {a["id"] for a in self.repo.activities() if a["is_active"]}
        unknown = sorted(set(ids) - active)
        if unknown:
            raise unprocessable("invalid_activity", "Choose activities from the service checklist.", details=[{"activity_ids": unknown}])

    def _check_template(self, vendor: ApprovedVendor, template: str, *, exclude_id: str | None) -> None:
        if template == "custom":
            return
        existing = self.repo.find_template(vendor.vendor["id"], template)
        if existing is not None and existing["id"] != exclude_id:
            raise conflict("template_exists", f"You already offer a {next(t['name'] for t in TEMPLATES if t['key'] == template)}. Edit it instead of adding another.")

    def _views(self, rows: list[dict]) -> list[dict]:
        cats = {c["id"]: c for c in self.repo.categories_by_ids(sorted({r["service_category_id"] for r in rows}))}
        acts = {a["id"]: a for a in self.repo.activities()}
        return [sv.service_owner(r, cats, acts) for r in rows]

    def _view(self, row: dict) -> dict:
        return self._views([row])[0]
