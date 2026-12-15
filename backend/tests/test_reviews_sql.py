"""Migration 24 (product reviews) against a REAL PostgreSQL cluster: eligibility trigger, constraints, stats function, RLS and privileges."""
import pytest

from tests.test_sql_integrity import SQL_DIR, TOOLS, Cluster

pytestmark = pytest.mark.skipif(not all(TOOLS.values()), reason="PostgreSQL tools not installed")


def test_review_scenarios():
    c = Cluster()
    c.start()
    try:
        db = c.fresh_db()
        res = c.psql(db, "-f", str(SQL_DIR / "reviews_scenarios.sql"), check=False)
        lines = [ln for ln in (res.stdout + res.stderr).splitlines() if ln.startswith(("PASS ", "FAIL ")) or "ERROR:" in ln]
        failures = [ln for ln in lines if not ln.startswith("PASS ")]
        assert not failures, "\n".join(failures)
        assert sum(ln.startswith("PASS ") for ln in lines) >= 20
    finally:
        c.stop()
