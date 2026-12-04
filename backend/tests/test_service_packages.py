"""Dealer-configurable service packages: templates, the 28-item job-card checklist, vendor-specific price/activities, the customer listing and the
booking snapshot (API layer; the real SQL - trigger, unique index, create_service_booking snapshot - is covered in test_sql_integrity.py)."""
import uuid

S = "/api/v1/services"
VS = "/api/v1/vendor/services"
ACT = "/api/v1/service-activities"
B = "/api/v1/service-bookings"
VB = "/api/v1/vendor/service-bookings"
AB = "/api/v1/admin/service-bookings"


def pkg(**kw):
    return {"service_template": "safety", "name": "Safety Service", "price": 500, "estimated_duration_minutes": 60, **kw}


# ---------------------------------------------------------------- checklist + templates
def test_checklist_is_public_complete_and_ordered(client, swd):
    r = client.get(ACT)
    assert r.status_code == 200 and r.headers["cache-control"] == "public, max-age=60"
    items = r.json()
    assert [a["id"] for a in items] == list(range(1, 29))
    assert items[0]["name"] == "Frame alignment check and visual damage inspection" and items[27]["name"] == "Bicycle Care advice"
    assert set(items[0]) == {"id", "name"}
    swd.db.rows("service_activities")[4]["is_active"] = False        # retired items are no longer offered
    assert 5 not in [a["id"] for a in client.get(ACT).json()]


def test_templates_carry_no_price_and_no_activities(client, swd):
    r = client.get(f"{VS}/templates", headers=swd.hva)
    assert r.status_code == 200
    t = r.json()
    assert [x["key"] for x in t] == ["safety", "general", "overhaul", "custom"]
    assert [x["name"] for x in t] == ["Safety Service", "General Service", "Overhaul Service", "Other / Custom Service"]
    for x in t:
        assert set(x) == {"key", "name", "hint", "service"} and x["service"] is None      # nothing is pre-configured for the dealer: no price, no activities
    # a dealer's existing (pre-feature) service is a custom service, not a package
    assert all(x["service"] is None for x in t)


def test_templates_require_an_approved_vendor(client, swd, auth):
    assert client.get(f"{VS}/templates").status_code == 401
    assert client.get(f"{VS}/templates", headers=swd.h).status_code == 403
    assert client.get(f"{VS}/templates", headers=swd.ha).status_code == 403
    pending = swd.db.add_profile(role="vendor")
    swd.db.add_vendor(pending, "pending")
    assert client.get(f"{VS}/templates", headers=auth(pending)).status_code == 403


# ---------------------------------------------------------------- vendor configuration
def test_vendor_sets_own_price_description_duration_and_activities(client, swd):
    r = client.post(VS, json=pkg(description="Brakes, tyres and a safe ride", included_activity_ids=[5, 1, 11]), headers=swd.hva)
    assert r.status_code == 201, r.text
    s = r.json()
    assert s["service_template"] == "safety" and s["price"] == 500 and s["estimated_duration_minutes"] == 60 and s["description"] == "Brakes, tyres and a safe ride"
    assert s["included_activity_ids"] == [1, 5, 11] and [a["name"] for a in s["included_activities"]][:2] == ["Frame alignment check and visual damage inspection", "Tyre condition and pressure check"]
    assert s["category"]["name"] == "General Servicing"        # reuses the existing category; no new category is created
    assert len(swd.db.rows("service_categories")) == 2
    t = {x["key"]: x["service"] for x in client.get(f"{VS}/templates", headers=swd.hva).json()}
    assert t["safety"]["id"] == s["id"] and t["general"] is None and t["overhaul"] is None


def test_nothing_is_assigned_automatically(client, swd):
    for key, name in (("safety", "Safety Service"), ("general", "General Service"), ("overhaul", "Overhaul Service")):
        s = client.post(VS, json={"service_template": key, "name": name, "price": 100}, headers=swd.hva).json()
        assert s["included_activity_ids"] == [] and s["included_activities"] == [], key     # activities only when the vendor chooses them
    assert swd.svc["included_activity_ids"] == [] and swd.svc["service_template"] == "custom"        # pre-existing service: custom, nothing assigned


def test_dealer_can_offer_any_subset_and_edit_activities(client, swd):
    g = client.post(VS, json=pkg(service_template="general", name="General Service", price=900, included_activity_ids=[8, 9, 10]), headers=swd.hva).json()
    t = {x["key"]: x["service"] for x in client.get(f"{VS}/templates", headers=swd.hva).json()}
    assert t["general"]["id"] == g["id"] and t["safety"] is None and t["overhaul"] is None          # only General offered: allowed
    p = client.patch(f"{VS}/{g['id']}", json={"included_activity_ids": [10, 12], "price": 950}, headers=swd.hva)
    assert p.status_code == 200 and p.json()["included_activity_ids"] == [10, 12] and p.json()["price"] == 950
    assert client.patch(f"{VS}/{g['id']}", json={"included_activity_ids": []}, headers=swd.hva).json()["included_activity_ids"] == []
    rep = client.put(f"{VS}/{g['id']}", json={**pkg(service_template="general", name="General Service", price=1000, included_activity_ids=[1]), "is_active": True}, headers=swd.hva)
    assert rep.status_code == 200 and rep.json()["category"]["name"] == "General Servicing"        # category omitted on replace: kept


def test_activity_validation(client, swd):
    for bad in ([0], [501], [1, 1], ["a"], [-1], 5):
        assert client.post(VS, json=pkg(included_activity_ids=bad), headers=swd.hva).status_code == 422, bad
    r = client.post(VS, json=pkg(included_activity_ids=[1, 99]), headers=swd.hva)
    assert r.status_code == 422 and r.json()["error"]["code"] == "invalid_activity"
    swd.db.rows("service_activities")[2]["is_active"] = False
    assert client.post(VS, json=pkg(included_activity_ids=[3]), headers=swd.hva).json()["error"]["code"] == "invalid_activity"     # retired item
    ok = client.post(VS, json=pkg(included_activity_ids=[4]), headers=swd.hva).json()
    assert client.patch(f"{VS}/{ok['id']}", json={"included_activity_ids": [99]}, headers=swd.hva).status_code == 422
    assert client.patch(f"{VS}/{ok['id']}", json={"included_activity_ids": None}, headers=swd.hva).status_code == 400
    assert client.post(VS, json=pkg(service_template="premium"), headers=swd.hva).status_code == 422


def test_one_of_each_standard_package_but_unlimited_custom(client, swd):
    assert client.post(VS, json=pkg(), headers=swd.hva).status_code == 201
    dup = client.post(VS, json=pkg(name="Safety Service 2"), headers=swd.hva)
    assert dup.status_code == 409 and dup.json()["error"]["code"] == "template_exists"
    assert client.post(VS, json=pkg(), headers=swd.hvb).status_code == 201                          # another dealer may have its own Safety Service
    for i in range(3):
        assert client.post(VS, json={"service_template": "custom", "name": f"Custom {i}", "price": 50 + i}, headers=swd.hva).status_code == 201
    other = client.post(VS, json=pkg(service_template="custom", name="Wheel true"), headers=swd.hva).json()
    assert client.patch(f"{VS}/{other['id']}", json={"service_template": "safety"}, headers=swd.hva).json()["error"]["code"] == "template_exists"


def test_price_is_never_defaulted(client, swd):
    body = {"service_template": "safety", "name": "Safety Service"}
    assert client.post(VS, json=body, headers=swd.hva).status_code == 422                          # a price is required: the platform supplies none
    assert client.post(VS, json={**body, "price": -5}, headers=swd.hva).status_code == 422


def test_enable_and_disable(client, swd):
    s = client.post(VS, json=pkg(), headers=swd.hva).json()
    assert client.get(f"{S}/{s['id']}").status_code == 200
    assert client.patch(f"{VS}/{s['id']}", json={"is_available": False}, headers=swd.hva).status_code == 200
    assert s["id"] not in [x["id"] for x in client.get(S).json()["items"]]
    assert client.patch(f"{VS}/{s['id']}", json={"is_available": True}, headers=swd.hva).status_code == 200
    assert s["id"] in [x["id"] for x in client.get(S).json()["items"]]


# ---------------------------------------------------------------- authorization
def test_vendor_service_authorization(client, swd, auth):
    mine = client.post(VS, json=pkg(), headers=swd.hva).json()
    assert client.post(VS, json=pkg(service_template="general", name="G"), headers=swd.h).status_code == 403          # customer
    assert client.post(VS, json=pkg(service_template="general", name="G")).status_code == 401
    assert client.patch(f"{VS}/{mine['id']}", json={"price": 1}, headers=swd.hvb).status_code == 404                  # another vendor
    assert client.put(f"{VS}/{mine['id']}", json={**pkg(), "is_active": True}, headers=swd.hvb).status_code == 404
    assert client.delete(f"{VS}/{mine['id']}", headers=swd.hvb).status_code == 404
    assert client.get(f"{VS}/{mine['id']}", headers=swd.hvb).status_code == 404
    assert client.patch(f"{VS}/{mine['id']}", json={"price": 1}, headers=swd.h).status_code == 403
    assert client.patch(f"{VS}/{mine['id']}", json={"vendor_id": swd.vb["id"]}, headers=swd.hva).status_code == 422        # cannot move a service to another vendor
    pending_user = swd.db.add_profile(role="vendor")
    swd.db.add_vendor(pending_user, "pending")
    h = auth(pending_user)
    assert client.post(VS, json=pkg(service_template="overhaul", name="O"), headers=h).status_code == 403
    assert client.get(f"{VS}/templates", headers=h).status_code == 403
    assert client.get(f"{VS}/templates", headers=swd.hvb).json()[0]["service"] is None                                  # vendor B does not see vendor A's package


# ---------------------------------------------------------------- customer listing
def test_listing_shows_vendor_specific_price_dealer_and_activities(client, swd):
    a = client.post(VS, json=pkg(price=500, description="A basic check", included_activity_ids=[1, 2]), headers=swd.hva).json()
    b = client.post(VS, json=pkg(price=650, description="Our safety check", included_activity_ids=[5, 6, 7]), headers=swd.hvb).json()
    items = {x["id"]: x for x in client.get(S).json()["items"]}
    assert items[a["id"]]["price"] == 500 and items[b["id"]]["price"] == 650                       # each dealer's own price
    assert items[a["id"]]["provider"]["business_name"] == "Alpha Cycles" and items[b["id"]]["provider"]["business_name"] == "Beta Bikes"
    assert items[a["id"]]["provider"]["pickup_available"] is True and items[b["id"]]["provider"]["pickup_available"] is False      # pickup/drop-off availability
    assert [x["id"] for x in items[a["id"]]["included_activities"]] == [1, 2] and [x["id"] for x in items[b["id"]]["included_activities"]] == [5, 6, 7]
    assert items[a["id"]]["service_template"] == "safety" and items[a["id"]]["description"] == "A basic check"
    assert [x["id"] for x in client.get(f"{S}/{b['id']}").json()["included_activities"]] == [5, 6, 7]
    assert {x["id"] for x in client.get(f"/api/v1/vendors/{swd.va['id']}/services").json()["items"]} == {a["id"], swd.svc["id"]}
    assert "included_activity_ids" not in items[a["id"]]                                             # public view: names only


def test_custom_services_appear_when_enabled_only(client, swd):
    c = client.post(VS, json={"service_template": "custom", "name": "Disc brake bleed", "price": 300, "included_activity_ids": [25]}, headers=swd.hva).json()
    listed = client.get(S).json()["items"]
    mine = next(x for x in listed if x["id"] == c["id"])
    assert mine["service_template"] == "custom" and mine["included_activities"] == [{"id": 25, "name": "Hydraulic Brake Fluid changed (where applicable)"}]
    client.patch(f"{VS}/{c['id']}", json={"is_available": False}, headers=swd.hva)
    assert c["id"] not in [x["id"] for x in client.get(S).json()["items"]]
    client.patch(f"{VS}/{c['id']}", json={"is_available": True, "is_active": False}, headers=swd.hva)
    assert c["id"] not in [x["id"] for x in client.get(S).json()["items"]]


def test_only_active_vendors_services_are_listed(client, swd):
    b = client.post(VS, json=pkg(price=650), headers=swd.hvb).json()
    assert b["id"] in [x["id"] for x in client.get(S).json()["items"]]
    for status in ("suspended", "pending", "rejected"):
        swd.vb["verification_status"] = status
        assert b["id"] not in [x["id"] for x in client.get(S).json()["items"]], status
        assert client.get(f"{S}/{b['id']}").status_code == 404, status
    swd.vb["verification_status"] = "approved"
    swd.db.profile(swd.ub)["status"] = "suspended"                                                      # blocked account
    assert b["id"] not in [x["id"] for x in client.get(S).json()["items"]]


# ---------------------------------------------------------------- booking snapshot
def test_booking_stores_snapshot_and_survives_vendor_edits(client, swd):
    svc = client.post(VS, json=pkg(price=500, description="Safety check", included_activity_ids=[1, 5, 11]), headers=swd.hva).json()
    r = swd.book(service=svc)
    assert r.status_code == 201, r.text
    b = r.json()
    snap = {"name": "Safety Service", "description": "Safety check", "template": "safety",
            "included_activities": [{"id": 1, "name": "Frame alignment check and visual damage inspection"}, {"id": 5, "name": "Tyre condition and pressure check"}, {"id": 11, "name": "Bolt Torque check"}]}
    assert b["service_snapshot"] == snap and b["pricing"]["estimated_price"] == 500
    # the dealer edits the live service afterwards: name, description, price, activities, package
    client.patch(f"{VS}/{svc['id']}", json={"name": "Safety Plus", "description": "Changed", "price": 999, "included_activity_ids": [28], "service_template": "custom"}, headers=swd.hva)
    after = client.get(f"{B}/{b['id']}", headers=swd.h).json()
    assert after["service_snapshot"] == snap and after["pricing"]["estimated_price"] == 500 and after["service_name"] == "Safety Service"
    # every party sees the same snapshot
    assert client.get(f"{VB}/{b['id']}", headers=swd.hva).json()["service_snapshot"] == snap
    assert client.get(f"{AB}/{b['id']}", headers=swd.ha).json()["service_snapshot"] == snap
    # a new booking of the edited service gets the new snapshot
    nb = swd.book(service=svc, slot_start="12:00").json()
    assert nb["service_snapshot"]["name"] == "Safety Plus" and nb["service_snapshot"]["template"] == "custom" and nb["pricing"]["estimated_price"] == 999
    assert nb["service_snapshot"]["included_activities"] == [{"id": 28, "name": "Bicycle Care advice"}]


def test_snapshot_is_not_supplied_by_the_client_and_is_database_owned(client, swd):
    svc = client.post(VS, json=pkg(included_activity_ids=[2]), headers=swd.hva).json()
    for extra in ({"included_activities": [{"id": 1, "name": "x"}]}, {"service_snapshot": {}}, {"service_name": "Free"}, {"included_activity_ids": [1]}):
        assert swd.book(service=svc, **extra).status_code == 422, extra
    swd.book(service=svc)
    call = [prm for fn, prm in swd.db.sql.calls if fn == "create_service_booking"][0]["p"]
    assert not {"included_activities", "service_description", "service_template", "estimated_price"} & set(call)


def test_snapshot_access_control(client, swd):
    svc = client.post(VS, json=pkg(included_activity_ids=[2]), headers=swd.hva).json()
    b = swd.book(service=svc).json()
    assert client.get(f"{B}/{b['id']}", headers=swd.hother).status_code == 404            # another customer
    assert client.get(f"{VB}/{b['id']}", headers=swd.hvb).status_code == 404             # another vendor
    assert client.get(f"{B}/{b['id']}").status_code == 401


def test_existing_bookings_without_a_snapshot_still_load(client, swd):
    b = swd.book().json()
    row = swd.db.tables["service_bookings"][0]
    for k in ("service_description", "service_template", "included_activities"):            # a booking made before the migration (columns just added, empty)
        row.pop(k, None)
    r = client.get(f"{B}/{b['id']}", headers=swd.h)
    assert r.status_code == 200
    assert r.json()["service_snapshot"] == {"name": "Full service", "description": None, "template": None, "included_activities": []}
    assert client.get(B, headers=swd.h).status_code == 200 and client.get(f"{VB}/{b['id']}", headers=swd.hva).status_code == 200


def test_existing_service_booking_flow_is_unchanged(client, swd):
    b = swd.book(needs_pickup_dropoff=True, pickup_address_id=swd.addr["id"]).json()
    assert b["pickup"] is not None and b["status"] == "pending"
    assert client.post(f"{VB}/{b['id']}/accept", json={}, headers=swd.hva).status_code == 200
    assert client.get(f"{B}/{b['id']}", headers=swd.h).json()["status"] == "accepted"
    assert client.post(f"{B}/{b['id']}/cancel", json={"reason": "Changed my mind"}, headers=swd.h).json()["status"] == "cancelled"


def test_vendor_list_can_filter_by_package(client, swd):
    client.post(VS, json=pkg(), headers=swd.hva)
    custom = client.get(f"{VS}?service_template=custom", headers=swd.hva).json()
    assert [x["name"] for x in custom["items"]] == ["Full service"] and custom["total"] == 1
    assert client.get(f"{VS}?service_template=safety", headers=swd.hva).json()["total"] == 1
    assert client.get(f"{VS}", headers=swd.hva).json()["total"] == 2
    assert client.get(f"{VS}?service_template=bogus", headers=swd.hva).status_code == 422
