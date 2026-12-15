"""Customer GPS location on saved addresses -> immutable order snapshot -> only the vendor handling the order."""
A = "/api/v1/addresses"
ORD = "/api/v1/orders"
V = "/api/v1/vendor/orders"
BODY = {"recipient_name": "Asha", "phone": "+919800000001", "address_line1": "12 MG Road", "city": "Pune", "state": "Maharashtra", "postal_code": "411001"}
GPS = {"latitude": 18.520430, "longitude": 73.856744}


def vo_id(world, i=0):
    return world.db.tables["vendor_orders"][i]["id"]


def checkout_with_gps(world, **over):
    world.addr.update(over or GPS)
    world.add(world.bike)
    r = world.checkout()
    assert r.status_code == 201, r.text
    return r.json()["order"]


# ---------------- address API
def test_address_can_be_saved_with_coordinates(client, db, auth):
    h = auth(db.add_profile())
    r = client.post(A, headers=h, json={**BODY, **GPS})
    assert r.status_code == 201, r.text
    assert r.json()["latitude"] == 18.52043 and r.json()["longitude"] == 73.856744
    assert client.get(A, headers=h).json()[0]["latitude"] == 18.52043


def test_address_without_coordinates_has_null_coordinates(client, db, auth):
    h = auth(db.add_profile())
    r = client.post(A, headers=h, json=BODY).json()
    assert r["latitude"] is None and r["longitude"] is None


def test_coordinates_must_be_a_valid_pair_in_range(client, db, auth):
    h = auth(db.add_profile())
    for bad in ({"latitude": 18.5}, {"longitude": 73.8}, {"latitude": 91, "longitude": 10}, {"latitude": -91, "longitude": 10},
                {"latitude": 10, "longitude": 181}, {"latitude": 10, "longitude": -181}, {"latitude": "abc", "longitude": 10},
                {"latitude": None, "longitude": 10}):
        assert client.post(A, headers=h, json={**BODY, **bad}).status_code == 422, bad
    assert not db.tables.get("user_addresses")


def test_update_sets_changes_and_clears_coordinates(client, db, auth):
    h = auth(db.add_profile())
    aid = client.post(A, headers=h, json={**BODY, **GPS}).json()["id"]
    r = client.put(f"{A}/{aid}", headers=h, json={"label": "Home"})                       # unrelated edit keeps GPS
    assert r.status_code == 200 and r.json()["latitude"] == 18.52043
    r = client.put(f"{A}/{aid}", headers=h, json={"latitude": 19.0, "longitude": 72.8})
    assert r.json()["latitude"] == 19.0 and r.json()["longitude"] == 72.8
    assert client.put(f"{A}/{aid}", headers=h, json={"latitude": 19.0}).status_code == 422     # half a pair
    assert client.put(f"{A}/{aid}", headers=h, json={"latitude": 95, "longitude": 72.8}).status_code == 422
    r = client.put(f"{A}/{aid}", headers=h, json={"latitude": None, "longitude": None})        # the customer stops sharing
    assert r.status_code == 200 and r.json()["latitude"] is None and r.json()["longitude"] is None


# ---------------- order snapshot
def test_checkout_snapshots_coordinates_when_the_address_has_them(client, world):
    o = checkout_with_gps(world)
    snap = o["delivery_address"]
    assert snap["latitude"] == 18.52043 and snap["longitude"] == 73.856744
    assert snap["recipient_name"] == "Asha" and snap["phone"] == "+919800000001" and snap["postal_code"] == "411001"


def test_checkout_without_coordinates_has_no_coordinate_keys(client, world):
    world.add(world.bike)
    snap = world.checkout().json()["order"]["delivery_address"]
    assert "latitude" not in snap and "longitude" not in snap and snap["city"] == "Pune"


def test_later_address_changes_never_alter_an_existing_order(client, world):
    o = checkout_with_gps(world)
    client.put(f"{A}/{world.addr['id']}", headers=world.h, json={"address_line1": "Somewhere else", "city": "Delhi", "latitude": 28.6, "longitude": 77.2})
    client.delete(f"{A}/{world.addr['id']}", headers=world.h)
    snap = client.get(f"{ORD}/{o['id']}", headers=world.h).json()["delivery_address"]
    assert snap["city"] == "Pune" and snap["address_line1"] == "1 MG Rd" and snap["latitude"] == 18.52043
    vsnap = client.get(f"{V}/{vo_id(world)}", headers=world.hva).json()["delivery_address"]
    assert vsnap["city"] == "Pune" and vsnap["latitude"] == 18.52043 and vsnap["longitude"] == 73.856744


def test_each_order_keeps_the_address_it_was_placed_with(client, world):
    first = checkout_with_gps(world)
    world.addr.update({"city": "Mumbai", "latitude": 19.07, "longitude": 72.87})
    world.add(world.bike)
    second = world.checkout().json()["order"]
    assert first["delivery_address"]["city"] == "Pune" and second["delivery_address"]["city"] == "Mumbai"
    assert second["delivery_address"]["latitude"] == 19.07


# ---------------- vendor visibility
def test_vendor_gets_full_delivery_details_with_coordinates(client, world):
    checkout_with_gps(world)
    d = client.get(f"{V}/{vo_id(world)}", headers=world.hva).json()["delivery_address"]
    assert d["recipient_name"] == "Asha" and d["phone"] == "+919800000001" and d["address_line1"] == "1 MG Rd"
    assert (d["city"], d["state"], d["postal_code"]) == ("Pune", "MH", "411001")
    assert d["latitude"] == 18.52043 and d["longitude"] == 73.856744 and "redacted" not in d


def test_vendor_without_gps_still_gets_the_address(client, world):
    world.add(world.bike)
    world.checkout()
    d = client.get(f"{V}/{vo_id(world)}", headers=world.hva).json()["delivery_address"]
    assert d["address_line1"] == "1 MG Rd" and "latitude" not in d


def test_other_vendors_and_customers_cannot_see_the_delivery_details(client, world):
    o = checkout_with_gps(world)
    vid = vo_id(world)
    assert client.get(f"{V}/{vid}", headers=world.hvb).status_code == 404
    assert client.get(f"{V}/{vid}", headers=world.hother).status_code == 403
    assert client.get(f"{ORD}/{o['id']}", headers=world.hother).status_code == 404
    listing = client.get(V, headers=world.hva).json()
    assert "latitude" not in str(listing) and "address_line1" not in str(listing)           # the list never carries the address


def test_each_seller_only_sees_its_own_order_of_a_multi_seller_cart(client, world):
    world.addr.update(GPS)
    world.add(world.bike)
    world.add(world.pads)
    for v in (world.va, world.vb):                                  # sellers are checked out one at a time with the same saved address
        r = world.checkout({"vendor_id": v["id"]})
        assert r.status_code == 201, r.text
    by_vendor = {vo["vendor_id"]: vo["id"] for vo in world.db.tables["vendor_orders"]}
    a, b = by_vendor[world.va["id"]], by_vendor[world.vb["id"]]
    assert client.get(f"{V}/{a}", headers=world.hva).json()["delivery_address"]["latitude"] == 18.52043
    assert client.get(f"{V}/{b}", headers=world.hvb).json()["delivery_address"]["latitude"] == 18.52043
    assert client.get(f"{V}/{a}", headers=world.hvb).status_code == 404 and client.get(f"{V}/{b}", headers=world.hva).status_code == 404


def test_rejected_order_no_longer_exposes_the_customer_location(client, world):
    checkout_with_gps(world)
    vid = vo_id(world)
    assert client.post(f"{V}/{vid}/reject", json={"reason": "Out of stock at the shop"}, headers=world.hva).status_code == 200
    d = client.get(f"{V}/{vid}", headers=world.hva).json()["delivery_address"]
    assert d == {"redacted": True, "city": "Pune", "state": "MH"}
    assert "Asha" not in str(d) and "+91" not in str(d)


def test_cancelled_order_no_longer_exposes_the_customer_location(client, world):
    o = checkout_with_gps(world)
    assert client.post(f"{ORD}/{o['id']}/cancel", headers=world.h, json={"reason": "changed my mind"}).status_code == 200
    d = client.get(f"{V}/{vo_id(world)}", headers=world.hva).json()
    assert d["status"] == "cancelled" and d["delivery_address"].get("redacted") is True and "latitude" not in d["delivery_address"]
