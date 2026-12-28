"""Automated two-session PostgreSQL concurrency & cleanup test for Migration 0010.

Tests:
  1. Simultaneous admin_send_broadcast calls for the same (event_id, tier) never duplicate.
  2. Concurrent admin_revoke_volunteer_link vs admin_send_broadcast serializes via
     private.lock_volunteer_claim and excludes the revoked recipient.

Targets ONLY the isolated Supabase test project (sxmgpbapzmxisbrazxhx).
Requires SUPABASE_TEST_DB_URL and SUPABASE_TEST_SERVICE_ROLE_KEY.
"""

from __future__ import annotations

import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid

EXPECTED_PROJECT_REF = "sxmgpbapzmxisbrazxhx"
FORBIDDEN_PROJECT_REF = "dvvqjmexpxpmpvoijidn"

try:
    import psycopg  # type: ignore

    USING_PSYCOPG3 = True
except ImportError:
    try:
        import psycopg2 as psycopg  # type: ignore

        USING_PSYCOPG3 = False
    except ImportError:
        print(
            'ERROR: Install psycopg (pip install "psycopg[binary]") or psycopg2-binary first.',
            file=sys.stderr,
        )
        sys.exit(2)


def get_env() -> tuple[str, str]:
    url = os.environ.get("SUPABASE_TEST_DB_URL", "").strip()
    key = os.environ.get("SUPABASE_TEST_SERVICE_ROLE_KEY", "").strip()
    if not url:
        raise RuntimeError("SUPABASE_TEST_DB_URL is not set.")
    if not key:
        raise RuntimeError(
            "SUPABASE_TEST_SERVICE_ROLE_KEY is required so storage cleanup can be executed and verified."
        )
    if FORBIDDEN_PROJECT_REF in url:
        raise RuntimeError(f"REFUSED: production project ({FORBIDDEN_PROJECT_REF}) not allowed.")
    if EXPECTED_PROJECT_REF not in url:
        raise RuntimeError(f"REFUSED: must target isolated test project {EXPECTED_PROJECT_REF}.")
    return url, key


def connect(url: str):
    if USING_PSYCOPG3:
        conn = psycopg.connect(url, autocommit=False, connect_timeout=10)
    else:
        conn = psycopg.connect(url, connect_timeout=10)
        conn.autocommit = False
    with conn.cursor() as cur:
        cur.execute("set statement_timeout = '10s'")
    conn.commit()
    return conn


def set_auth_context(cur, user_id: uuid.UUID) -> None:
    cur.execute("set local role authenticated")
    cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (str(user_id),))
    cur.execute("select set_config('request.jwt.claim.role', 'authenticated', true)")


def storage_api(method: str, path: str, service_key: str, payload: object | None = None) -> tuple[int, bytes]:
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    headers = {"Authorization": f"Bearer {service_key}", "apikey": service_key}
    if data is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(
        f"https://{EXPECTED_PROJECT_REF}.supabase.co/storage/v1{path}",
        data=data,
        method=method,
        headers=headers,
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as err:
        return err.code, err.read()


def main() -> int:
    url, service_key = get_env()
    suffix = uuid.uuid4().hex[:8].upper()
    mid1 = f"SYNTH-BC1-{suffix}".strip().upper()
    mid2 = f"SYNTH-BC2-{suffix}".strip().upper()
    ev1 = f"synth-bc1-{suffix.lower()}"
    ev2 = f"synth-bc2-{suffix.lower()}"
    adm_id = uuid.uuid4()
    vol1_id = uuid.uuid4()
    vol2_id = uuid.uuid4()
    doc1 = f"{vol1_id}/bc1_proof.pdf"
    doc2 = f"{vol2_id}/bc2_proof.pdf"

    setup_conn = connect(url)
    conn1 = connect(url)
    conn2 = connect(url)

    try:
        # Upload synthetic proof objects via supported Storage API
        for doc in (doc1, doc2):
            req = urllib.request.Request(
                f"https://{EXPECTED_PROJECT_REF}.supabase.co/storage/v1/object/verification/{doc}",
                data=b"%PDF-1.4 synthetic test proof",
                method="POST",
                headers={
                    "Authorization": f"Bearer {service_key}",
                    "apikey": service_key,
                    "Content-Type": "application/pdf",
                },
            )
            with urllib.request.urlopen(req, timeout=10) as resp:
                assert resp.status in (200, 201), f"Storage upload failed: {resp.status}"

        with setup_conn.cursor() as cur:
            cur.execute(
                """
                insert into auth.users (id, email, email_confirmed_at) values
                  (%s, %s, now()),
                  (%s, %s, now()),
                  (%s, %s, now())
                """,
                (
                    str(adm_id),
                    f"bc_adm_{suffix}@example.com",
                    str(vol1_id),
                    f"bc_vol1_{suffix}@example.com",
                    str(vol2_id),
                    f"bc_vol2_{suffix}@example.com",
                ),
            )
            cur.execute(
                "update public.profiles set role = 'admin', verification = 'approved', full_name = 'BC Adm' where id = %s",
                (str(adm_id),),
            )
            cur.execute(
                "update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'BC Vol 1' where id = %s",
                (str(vol1_id),),
            )
            cur.execute(
                "update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'BC Vol 2' where id = %s",
                (str(vol2_id),),
            )
            cur.execute(
                """
                insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available) values
                  (%s, 'Synth BC Vol 1', 'Student', 'Chennai', true),
                  (%s, 'Synth BC Vol 2', 'Student', 'Chennai', true)
                """,
                (mid1, mid2),
            )
            cur.execute(
                """
                insert into public.events (
                  id, name, category, description, location, target_city, starts_at, ends_at, capacity
                ) values
                  (%s, 'Concurrent BC 1', 'School Visits', 'Test', 'Chennai', 'Chennai',
                   now() + interval '1 day', now() + interval '1 day 3 hours', 20),
                  (%s, 'Concurrent BC 2', 'School Visits', 'Test', 'Chennai', 'Chennai',
                   now() + interval '1 day', now() + interval '1 day 3 hours', 20)
                """,
                (ev1, ev2),
            )

            set_auth_context(cur, vol1_id)
            cur.execute("select public.request_volunteer_link(%s, %s)", (mid1, doc1))
            set_auth_context(cur, vol2_id)
            cur.execute("select public.request_volunteer_link(%s, %s)", (mid2, doc2))
            cur.execute("reset role")

            cur.execute("select id from public.profile_volunteer_links where profile_id = %s", (str(vol1_id),))
            link1 = cur.fetchone()[0]
            cur.execute("select id from public.profile_volunteer_links where profile_id = %s", (str(vol2_id),))
            link2 = cur.fetchone()[0]

            set_auth_context(cur, adm_id)
            cur.execute("select public.admin_review_volunteer_link(%s, true, 1, true, 'Seed 1')", (link1,))
            cur.execute("select public.admin_review_volunteer_link(%s, true, 1, true, 'Seed 2')", (link2,))
            cur.execute("reset role")
        setup_conn.commit()

        # -----------------------------------------------------------------
        # Test 1: Simultaneous admin_send_broadcast calls for ev1
        # -----------------------------------------------------------------
        print(f"[1/2] Testing simultaneous admin_send_broadcast for {ev1}...")
        with conn1.cursor() as cur1:
            set_auth_context(cur1, adm_id)
            cur1.execute("select public.admin_send_broadcast(%s, 1)", (ev1,))
            res1 = cur1.fetchone()[0]
            assert res1["delivered"] >= 1, f"Expected >= 1 delivered in Session 1, got {res1}"

        res2_holder: dict[str, object] = {}

        def run_send2() -> None:
            try:
                with conn2.cursor() as cur2:
                    set_auth_context(cur2, adm_id)
                    cur2.execute("select public.admin_send_broadcast(%s, 1)", (ev1,))
                    res2_holder["res"] = cur2.fetchone()[0]
                conn2.commit()
            except Exception as exc:  # noqa: BLE001
                conn2.rollback()
                res2_holder["err"] = exc

        t2 = threading.Thread(target=run_send2, daemon=True)
        t2.start()
        time.sleep(0.4)
        assert t2.is_alive(), "Session 2 broadcast did not block on event advisory lock."
        conn1.commit()
        t2.join(timeout=10)
        assert not t2.is_alive(), "Session 2 broadcast timed out or deadlocked."
        if "err" in res2_holder:
            raise RuntimeError(f"Session 2 broadcast failed: {res2_holder['err']}")
        res2 = res2_holder["res"]
        assert isinstance(res2, dict) and res2["delivered"] == 0, f"Expected 0 new deliveries in Session 2, got {res2}"

        with setup_conn.cursor() as cur:
            cur.execute(
                "select count(*) from public.notifications where user_id in (%s, %s) and event_id = %s",
                (str(vol1_id), str(vol2_id), ev1),
            )
            assert cur.fetchone()[0] == 2, "Expected exactly 1 notification per verified synthetic volunteer."
        print("      PASS: Simultaneous broadcasts serialized with 0 duplicates.")

        # -----------------------------------------------------------------
        # Test 2: Concurrent admin_revoke_volunteer_link vs admin_send_broadcast
        # -----------------------------------------------------------------
        print(f"[2/2] Testing concurrent revocation vs broadcast for {ev2}...")
        with conn1.cursor() as cur1:
            set_auth_context(cur1, adm_id)
            cur1.execute("select public.admin_revoke_volunteer_link(%s, 'Concurrent revoke', 2)", (link2,))

        bc_holder: dict[str, object] = {}

        def run_bc_after_revoke() -> None:
            try:
                with conn2.cursor() as cur2:
                    set_auth_context(cur2, adm_id)
                    cur2.execute("select public.admin_send_broadcast(%s, 1)", (ev2,))
                    bc_holder["res"] = cur2.fetchone()[0]
                conn2.commit()
            except Exception as exc:  # noqa: BLE001
                conn2.rollback()
                bc_holder["err"] = exc

        t2 = threading.Thread(target=run_bc_after_revoke, daemon=True)
        t2.start()
        time.sleep(0.4)
        assert t2.is_alive(), "Broadcast did not block on lock_volunteer_claim held by revocation."
        conn1.commit()
        t2.join(timeout=10)
        assert not t2.is_alive(), "Broadcast timed out or deadlocked against revocation."
        if "err" in bc_holder:
            raise RuntimeError(f"Broadcast failed after revocation: {bc_holder['err']}")

        with setup_conn.cursor() as cur:
            cur.execute(
                "select count(*) from public.notifications where user_id = %s and event_id = %s",
                (str(vol2_id), ev2),
            )
            assert cur.fetchone()[0] == 0, "Revoked volunteer vol2 unexpectedly received ev2 notification!"
        print("      PASS: Concurrent revocation blocked broadcast and excluded revoked volunteer.")
        print("ALL MIGRATION 0010 CONCURRENCY TESTS PASSED")
        return 0
    finally:
        for c in (conn1, conn2):
            try:
                c.rollback()
                c.close()
            except Exception as exc:
                print(f"WARN: closing worker connection failed: {exc}", file=sys.stderr)

        cleanup_errors: list[str] = []
        # 1. Delete storage objects via Storage API FIRST (so auth.users FK is free)
        status, body = storage_api(
            "DELETE", "/object/verification", service_key, {"prefixes": [doc1, doc2]}
        )
        if status not in (200, 204):
            cleanup_errors.append(f"Storage DELETE failed ({status}): {body.decode('utf-8', 'replace')}")

        for doc in (doc1, doc2):
            head_status, _ = storage_api("HEAD", f"/object/verification/{doc}", service_key)
            if head_status not in (400, 404):
                cleanup_errors.append(f"Storage verification failed: {doc} still exists (HTTP {head_status})")

        # 2. Delete synthetic SQL rows (preserving immutable volunteer_link_audit)
        try:
            setup_conn.rollback()
            with setup_conn.cursor() as cur:
                cur.execute(
                    "delete from public.notifications where user_id in (%s, %s) or event_id in (%s, %s)",
                    (str(vol1_id), str(vol2_id), ev1, ev2),
                )
                cur.execute("delete from public.broadcasts where event_id in (%s, %s)", (ev1, ev2))
                cur.execute("delete from public.events where id in (%s, %s)", (ev1, ev2))
                cur.execute(
                    "delete from public.profile_volunteer_links where volunteer_maatram_id in (%s, %s)",
                    (mid1, mid2),
                )
                cur.execute("delete from public.volunteers where maatram_id in (%s, %s)", (mid1, mid2))
                cur.execute(
                    "delete from auth.users where id in (%s, %s, %s)",
                    (str(adm_id), str(vol1_id), str(vol2_id)),
                )
            setup_conn.commit()

            with setup_conn.cursor() as cur:
                checks = {
                    "notifications": ("select count(*) from public.notifications where event_id in (%s, %s)", (ev1, ev2)),
                    "broadcasts": ("select count(*) from public.broadcasts where event_id in (%s, %s)", (ev1, ev2)),
                    "deliveries": ("select count(*) from public.broadcast_deliveries where event_id in (%s, %s)", (ev1, ev2)),
                    "events": ("select count(*) from public.events where id in (%s, %s)", (ev1, ev2)),
                    "links": ("select count(*) from public.profile_volunteer_links where volunteer_maatram_id in (%s, %s)", (mid1, mid2)),
                    "volunteers": ("select count(*) from public.volunteers where maatram_id in (%s, %s)", (mid1, mid2)),
                    "users": ("select count(*) from auth.users where id in (%s, %s, %s)", (str(adm_id), str(vol1_id), str(vol2_id))),
                }
                for label, (sql, params) in checks.items():
                    cur.execute(sql, params)
                    rem = cur.fetchone()[0]
                    if rem != 0:
                        cleanup_errors.append(f"Cleanup verification failed for {label}: remaining={rem}")
            setup_conn.close()
        except Exception as exc:
            cleanup_errors.append(f"SQL cleanup failed: {exc}")

        if cleanup_errors:
            raise RuntimeError("; ".join(cleanup_errors))


if __name__ == "__main__":
    raise SystemExit(main())
