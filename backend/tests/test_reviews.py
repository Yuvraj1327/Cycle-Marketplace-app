import uuid

import pytest

import app.services.review_service as svc

API = "/api/v1"


@pytest.fixture
def shop(db, auth, monkeypatch):
    calls = {"head": [], "deleted": [], "info": (200, "image/jpeg", 1000)}
    monkeypatch.setattr(svc, "head_public_object", lambda b, p: calls["head"].append((b, p)) or calls["info"])
    monkeypatch.setattr(svc, "delete_storage_object", lambda t, b, p: calls["deleted"].append((b, p)))
    _, vendor = db.add_approved_vendor("Alpha")
    cat = db.add_category("new_cycle", "Cycles")
    bike, other = db.add_product(vendor["id"], cat, name="Bike"), db.add_product(vendor["id"], cat, name="Other bike")
    cust = db.add_profile(full_name="Asha Rao Kulkarni")
    rival = db.add_profile(full_name="Ravi Sharma")

    def item(customer, product, order="completed", payment="successful", vendor_status="delivered"):
        oid, vid = str(uuid.uuid4()), str(uuid.uuid4())
        db.rows("orders").append(db.apply_defaults("orders", {"id": oid, "customer_id": customer, "status": order, "payment_status": payment}))
        db.rows("vendor_orders").append(db.apply_defaults("vendor_orders", {"id": vid, "order_id": oid, "vendor_id": vendor["id"], "status": vendor_status}))
        row = db.apply_defaults("order_items", {"order_id": oid, "vendor_order_id": vid, "product_id": product["id"], "product_name": product["name"]})
        db.rows("order_items").append(row)
        return row

    def photo(customer, item_row, name="a.jpg"):
        return f"{customer}/{item_row['id']}/{name}"

    return type("S", (), {"db": db, "calls": calls, "bike": bike, "other": other, "cust": cust, "rival": rival, "h": auth(cust), "hr": auth(rival),
                          "item": staticmethod(item), "photo": staticmethod(photo)})


def post(client, shop, item_row, rating=5, body="Smooth ride, great value.", headers=None, **extra):
    return client.post(f"{API}/reviews", headers=headers or shop.h, json={"order_item_id": item_row["id"], "rating": rating, "body": body, **extra})


# ------------------------------------------------------------------ eligibility
def test_delivered_paid_item_can_be_reviewed(client, shop):
    it = shop.item(shop.cust, shop.bike)
    r = post(client, shop, it)
    assert r.status_code == 201, r.text
    j = r.json()
    assert j["rating"] == 5 and j["product_id"] == shop.bike["id"] and j["order_item_id"] == it["id"] and j["verified_purchase"] is True
    assert j["reviewer_name"] == "Asha K." and j["images"] == [] and j["edited"] is False
    assert shop.db.rows("product_reviews")[0]["customer_id"] == shop.cust          # taken from the session


@pytest.mark.parametrize("kw,fragment", [
    ({"order": "confirmed", "vendor_status": "out_for_delivery"}, "delivered"),
    ({"order": "pending", "payment": "pending", "vendor_status": "pending"}, "delivered"),
    ({"order": "cancelled", "vendor_status": "cancelled"}, "Cancelled"),
    ({"order": "cancelled"}, "Cancelled"),
    ({"payment": "pending"}, "payment"),
    ({"payment": "failed"}, "payment"),
    ({"payment": "refunded"}, "payment"),
])
def test_ineligible_orders_are_refused_on_the_backend(client, shop, kw, fragment):
    it = shop.item(shop.cust, shop.bike, **kw)
    r = post(client, shop, it)
    assert r.status_code == 409 and r.json()["error"]["code"] == "review_not_eligible" and fragment in r.json()["error"]["message"]
    assert shop.db.rows("product_reviews") == []


def test_cannot_review_someone_elses_or_unknown_order_item(client, shop):
    it = shop.item(shop.rival, shop.bike)
    assert post(client, shop, it).status_code == 404
    assert post(client, shop, {"id": str(uuid.uuid4())}).status_code == 404


def test_duplicate_review_for_the_same_order_item_is_refused(client, shop):
    it = shop.item(shop.cust, shop.bike)
    assert post(client, shop, it).status_code == 201
    r = post(client, shop, it, rating=1)
    assert r.status_code == 409 and r.json()["error"]["code"] == "review_exists"
    assert len(shop.db.rows("product_reviews")) == 1
    assert post(client, shop, shop.item(shop.cust, shop.bike)).status_code == 201      # a second purchase can be reviewed on its own


def test_validation_and_unknown_fields(client, shop):
    it = shop.item(shop.cust, shop.bike)
    for bad in ({"rating": 0}, {"rating": 6}, {"rating": 3.5}, {"rating": "x"}, {"body": ""}, {"body": "  "}, {"body": "x" * 2001}, {"image_paths": ["a" * 12] * 3},
                {"product_id": shop.other["id"]}, {"customer_id": shop.rival}, {"is_published": False}):
        r = post(client, shop, it, **bad) if "rating" not in bad and "body" not in bad else client.post(
            f"{API}/reviews", headers=shop.h, json={"order_item_id": it["id"], "rating": bad.get("rating", 5), "body": bad.get("body", "Good bike overall")})
        assert r.status_code == 422, (bad, r.text)
    assert shop.db.rows("product_reviews") == []


def test_authentication_and_role_are_required(client, shop, db, auth):
    it = shop.item(shop.cust, shop.bike)
    body = {"order_item_id": it["id"], "rating": 5, "body": "Nice bike"}
    assert client.post(f"{API}/reviews", json=body).status_code == 401
    vendor_user, _ = db.add_approved_vendor("Vend")
    assert client.post(f"{API}/reviews", json=body, headers=auth(vendor_user)).status_code == 403
    assert client.get(f"{API}/products/{shop.bike['id']}/reviews/mine").status_code == 401
    assert client.get(f"{API}/orders/{it['order_id']}/review-status").status_code == 401


# ------------------------------------------------------------------ photos
def test_photos_are_validated_and_stored(client, shop):
    it = shop.item(shop.cust, shop.bike)
    p1, p2 = shop.photo(shop.cust, it, "a.jpg"), shop.photo(shop.cust, it, "b.png")
    r = post(client, shop, it, image_paths=[p1, p2])
    assert r.status_code == 201 and [i["path"] for i in r.json()["images"]] == [p1, p2]
    assert r.json()["images"][0]["url"].endswith(f"/review-images/{p1}")
    assert shop.calls["head"] == [("review-images", p1), ("review-images", p2)]       # existence + type + size were checked in the right bucket


@pytest.mark.parametrize("make", [
    lambda s, it: f"{s.rival}/{it['id']}/a.jpg",            # someone else's folder
    lambda s, it: f"{s.cust}/{uuid.uuid4()}/a.jpg",         # another order item
    lambda s, it: f"{s.cust}/{it['id']}/../a.jpg",
    lambda s, it: f"{s.cust}/{it['id']}/a.gif",
    lambda s, it: f"{s.cust}/{it['id']}/a.jpg.exe",
    lambda s, it: f"{s.cust}/{it['id']}/sub/a.jpg",
])
def test_bad_photo_paths_are_refused(client, shop, make):
    it = shop.item(shop.cust, shop.bike)
    r = post(client, shop, it, image_paths=[make(shop, it)])
    assert r.status_code == 422 and r.json()["error"]["code"] == "invalid_image_path"
    assert shop.db.rows("product_reviews") == [] and shop.calls["head"] == []


def test_missing_wrong_type_and_oversized_files_are_refused(client, shop):
    it = shop.item(shop.cust, shop.bike)
    path = shop.photo(shop.cust, it)
    for info, code in ((None, "image_not_uploaded"), ((200, "application/pdf", 10), "unsupported_image_type"), ((200, "image/jpeg", 6 * 1024 * 1024), "image_too_large")):
        shop.calls["info"] = info
        r = post(client, shop, it, image_paths=[path])
        assert r.status_code == 422 and r.json()["error"]["code"] == code
    assert shop.db.rows("product_reviews") == []


# ------------------------------------------------------------------ editing
def test_author_can_edit_and_replace_photos(client, shop):
    it = shop.item(shop.cust, shop.bike)
    old = shop.photo(shop.cust, it, "old.jpg")
    rid = post(client, shop, it, image_paths=[old]).json()["id"]
    new = shop.photo(shop.cust, it, "new.jpg")
    r = client.patch(f"{API}/reviews/{rid}", headers=shop.h, json={"rating": 3, "body": "Changed my mind a bit", "image_paths": [new]})
    assert r.status_code == 200 and r.json()["rating"] == 3 and r.json()["body"] == "Changed my mind a bit" and r.json()["edited"] is True
    assert [i["path"] for i in r.json()["images"]] == [new]
    assert shop.calls["deleted"] == [("review-images", old)]                  # the removed photo is cleaned up
    assert len(shop.db.rows("product_reviews")) == 1 and shop.db.rows("product_reviews")[0]["product_id"] == shop.bike["id"]
    kept = client.patch(f"{API}/reviews/{rid}", headers=shop.h, json={"rating": 4}).json()
    assert kept["rating"] == 4 and [i["path"] for i in kept["images"]] == [new]      # omitted fields stay
    assert client.patch(f"{API}/reviews/{rid}", headers=shop.h, json={"image_paths": []}).json()["images"] == []


def test_only_the_author_can_edit_and_nothing_immutable_changes(client, shop):
    it = shop.item(shop.cust, shop.bike)
    rid = post(client, shop, it).json()["id"]
    assert client.patch(f"{API}/reviews/{rid}", headers=shop.hr, json={"rating": 1}).status_code == 404
    assert shop.db.rows("product_reviews")[0]["rating"] == 5
    for bad in ({"product_id": shop.other["id"]}, {"customer_id": shop.rival}, {"order_item_id": str(uuid.uuid4())}, {"rating": 9}, {"body": ""}):
        assert client.patch(f"{API}/reviews/{rid}", headers=shop.h, json=bad).status_code == 422
    assert client.patch(f"{API}/reviews/{rid}", headers=shop.h, json={}).status_code == 422
    assert client.patch(f"{API}/reviews/{uuid.uuid4()}", headers=shop.h, json={"rating": 1}).status_code == 404


# ------------------------------------------------------------------ public list + stats
def test_public_list_is_product_specific_with_real_stats_and_pagination(client, shop, db):
    for n, rating in enumerate((5, 4, 4, 2, 5)):
        post(client, shop, shop.item(shop.cust, shop.bike), rating=rating, body=f"Review number {n}")
    post(client, shop, shop.item(shop.cust, shop.other), rating=1, body="About the other bike")
    url = f"{API}/products/{shop.bike['id']}/reviews"
    j = client.get(url + "?limit=2").json()
    assert j["total"] == 5 and j["pages"] == 3 and [r["body"] for r in j["items"]] == ["Review number 4", "Review number 3"]      # newest first
    assert j["summary"] == {"average_rating": 4.0, "review_count": 5, "distribution": {"1": 0, "2": 1, "3": 0, "4": 2, "5": 2}}
    assert all(r["product_id"] == shop.bike["id"] for r in j["items"])
    seen = [r["id"] for p in (1, 2, 3) for r in client.get(f"{url}?limit=2&page={p}").json()["items"]]
    assert len(seen) == len(set(seen)) == 5
    other = client.get(f"{API}/products/{shop.other['id']}/reviews").json()
    assert other["summary"]["review_count"] == 1 and other["summary"]["average_rating"] == 1.0 and other["items"][0]["body"] == "About the other bike"
    assert client.get(url + "?limit=51").status_code == 422 and client.get(url + "?page=0").status_code == 422


def test_public_list_hides_private_data_and_unpublished_reviews(client, shop):
    rid = post(client, shop, shop.item(shop.cust, shop.bike)).json()["id"]
    post(client, shop, shop.item(shop.rival, shop.bike), headers=shop.hr)
    shop.db.rows("product_reviews")[0]["is_published"] = False
    j = client.get(f"{API}/products/{shop.bike['id']}/reviews").json()
    assert [r["reviewer_name"] for r in j["items"]] == ["Ravi S."] and j["summary"]["review_count"] == 1
    flat = str(j)
    assert "customer_id" not in flat and "@example.com" not in flat and rid not in flat


def test_product_without_reviews_and_invisible_products(client, shop):
    j = client.get(f"{API}/products/{shop.bike['id']}/reviews").json()
    assert j["items"] == [] and j["total"] == 0 and j["summary"] == {"average_rating": 0.0, "review_count": 0, "distribution": {"1": 0, "2": 0, "3": 0, "4": 0, "5": 0}}
    shop.bike["is_active"] = False
    assert client.get(f"{API}/products/{shop.bike['id']}/reviews").status_code == 404
    assert client.get(f"{API}/products/{uuid.uuid4()}/reviews").status_code == 404


# ------------------------------------------------------------------ "can I review?" endpoints
def test_my_review_state_for_a_product(client, shop):
    url = f"{API}/products/{shop.bike['id']}/reviews/mine"
    assert client.get(url, headers=shop.h).json() == {"review": None, "eligible_order_item_id": None}      # never bought
    shop.item(shop.cust, shop.bike, order="confirmed", vendor_status="out_for_delivery")
    shop.item(shop.cust, shop.bike, payment="pending")
    shop.item(shop.rival, shop.bike)
    assert client.get(url, headers=shop.h).json()["eligible_order_item_id"] is None
    ok = shop.item(shop.cust, shop.bike)
    assert client.get(url, headers=shop.h).json()["eligible_order_item_id"] == ok["id"]
    assert client.get(url, headers=shop.hr).json()["eligible_order_item_id"] is not None
    rid = post(client, shop, ok).json()["id"]
    j = client.get(url, headers=shop.h).json()
    assert j["eligible_order_item_id"] is None and j["review"]["id"] == rid


def test_order_review_status_per_item(client, shop):
    delivered = shop.item(shop.cust, shop.bike)
    pending = shop.item(shop.cust, shop.other, order="confirmed", vendor_status="accepted")
    rows = {r["order_item_id"]: r for r in client.get(f"{API}/orders/{delivered['order_id']}/review-status", headers=shop.h).json()}
    assert rows[delivered["id"]]["can_review"] is True and rows[delivered["id"]]["review"] is None and rows[delivered["id"]]["reason"] is None
    r2 = client.get(f"{API}/orders/{pending['order_id']}/review-status", headers=shop.h).json()[0]
    assert r2["can_review"] is False and "delivered" in r2["reason"]
    post(client, shop, delivered)
    again = client.get(f"{API}/orders/{delivered['order_id']}/review-status", headers=shop.h).json()[0]
    assert again["can_review"] is False and again["review"]["rating"] == 5 and again["reason"] is None
    assert client.get(f"{API}/orders/{delivered['order_id']}/review-status", headers=shop.hr).status_code == 404      # not their order
    assert client.get(f"{API}/orders/{uuid.uuid4()}/review-status", headers=shop.h).status_code == 404
