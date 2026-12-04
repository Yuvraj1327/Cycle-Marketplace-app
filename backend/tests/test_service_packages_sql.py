"""Migration 23 (service packages, job-card checklist, booking snapshot) against a REAL PostgreSQL: trigger, unique index, RLS, create_service_booking snapshot."""
import pytest

from tests.test_sql_integrity import SQL_DIR, TOOLS, Cluster

pytestmark = pytest.mark.skipif(not all(TOOLS.values()), reason="PostgreSQL tools (initdb/pg_ctl/psql) not installed")


@pytest.fixture(scope="module")
def cluster():
    c = Cluster()
    c.start()
    yield c
    c.stop()


def test_package_scenarios(cluster):
    db = cluster.fresh_db()
    res = cluster.psql(db, "-f", str(SQL_DIR / "packages_scenarios.sql"), check=False)
    out = res.stdout + res.stderr
    lines = [ln for ln in out.splitlines() if ln.startswith(("PASS ", "FAIL "))]
    failures = [ln for ln in lines if not ln.startswith("PASS ")]
    assert not failures, "\n".join(failures)
    assert sum(ln.startswith("PASS ") for ln in lines) >= 28, out


def test_migration_is_additive_and_keeps_existing_bookings(cluster):
    """Apply migrations 1-22, create a booking the OLD way, then apply 23: the booking survives with an empty snapshot and the old function signature still works."""
    from tests.test_sql_integrity import MIGRATIONS, SEED
    import uuid
    name = "t" + uuid.uuid4().hex[:8]
    cluster.psql("postgres", "-c", f"create database {name}")
    cluster.psql(name, "-v", "ON_ERROR_STOP=1", "-f", str(SQL_DIR / "supabase_stub.sql"))
    old, new = [m for m in MIGRATIONS if not m.name.endswith("_service_templates_activities.sql")], [m for m in MIGRATIONS if m.name.endswith("_service_templates_activities.sql")]
    assert len(new) == 1
    for f in [*old, SEED]:
        cluster.psql(name, "-v", "ON_ERROR_STOP=1", "-f", str(f))
    cluster.psql(name, "-v", "ON_ERROR_STOP=1", stdin="""
insert into auth.users (id,email,raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000a1','v@x.t','{"role":"vendor"}'),('00000000-0000-0000-0000-0000000000c1','c@x.t','{}');
insert into public.vendor_profiles (user_id,business_name,business_types,address_line1,city,state,postal_code,contact_phone,verification_status)
 values ('00000000-0000-0000-0000-0000000000a1','V','{service_provider}','a','b','c','d','+919800000001','approved');
insert into public.vendor_services (id,vendor_id,service_category_id,name,price)
 select '30000000-0000-0000-0000-000000000001', v.id, c.id, 'Tune-up', 400 from public.vendor_profiles v, public.service_categories c where c.slug='general-servicing';
select public.create_service_booking(jsonb_build_object('customer_id','00000000-0000-0000-0000-0000000000c1','service_id','30000000-0000-0000-0000-000000000001','issue_description','Needs a tune-up please','preferred_date',current_date+3,'slot_start','10:00','slot_end','11:00'));
""")
    before = cluster.psql(name, "-c", "select id || '|' || booking_number || '|' || service_name || '|' || estimated_price || '|' || status from public.service_bookings").stdout.strip()
    cluster.psql(name, "-v", "ON_ERROR_STOP=1", "-f", str(new[0]))
    after = cluster.psql(name, "-c", "select id || '|' || booking_number || '|' || service_name || '|' || estimated_price || '|' || status from public.service_bookings").stdout.strip()
    assert before and before == after                                                                  # nothing about the old booking changed
    snap = cluster.psql(name, "-c", "select included_activities::text || '|' || coalesce(service_template, 'NULL') || '|' || coalesce(service_description, 'NULL') from public.service_bookings").stdout.strip()
    assert snap == "[]|NULL|NULL"                                                                      # honest: no snapshot existed, none is invented
    svc = cluster.psql(name, "-c", "select service_template || '|' || included_activity_ids::text from public.vendor_services").stdout.strip()
    assert svc == "custom|{}"
    # and the function keeps working for a payload exactly like the old backend's
    cluster.psql(name, "-v", "ON_ERROR_STOP=1", "-c", "select public.create_service_booking(jsonb_build_object('customer_id','00000000-0000-0000-0000-0000000000c1','service_id','30000000-0000-0000-0000-000000000001','issue_description','Second booking please','preferred_date',current_date+4,'slot_start','10:00','slot_end','11:00'))")
    assert cluster.psql(name, "-c", "select count(*) from public.service_bookings").stdout.strip() == "2"
