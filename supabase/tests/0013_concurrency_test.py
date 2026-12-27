"""Part 12 (0013) Concurrent Roster Change & Mapping Revocation Test (Isolated Project ONLY).

Tests two genuine concurrent PostgreSQL sessions against sxmgpbapzmxisbrazxhx:
  1. Session A locks candidate v1's volunteer link and revokes it while Session B runs
     admin_send_broadcast; Session B blocks on lock_volunteer_claim, then revalidates
     after Session A commits and excludes revoked v1.
  2. Session A updates candidate v2's volunteer row out of Tier 1 while Session B runs
     admin_send_broadcast; Session B revalidates and excludes v2 from Tier 1.
"""

from __future__ import annotations

import os
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid

ALLOWED_PROJECT_REF = "sxmgpbapzmxisbrazxhx"
FORBIDDEN_PROJECT_REF = "dvvqjmexpxpmpvoijidn"

try:
    import psycopg  # type: ignore

    USING_PSYCOPG3 = True
except ImportError:
    try:
        import psycopg2 as psycopg  # type: ignore

        USING_PSYCOPG3 = False
    except ImportError:
        print("Install psycopg (or psycopg2) to run this test.", file=sys.stderr)
        sys.exit(2)


def get_test_env() -> tuple[str, str]:
    url = os.environ.get("SUPABASE_TEST_DB_URL", "").strip()
    key = os.environ.get("SUPABASE_TEST_SERVICE_ROLE_KEY", "").strip()
    if not url or not key:
        raise RuntimeError("SUPABASE_TEST_DB_URL and SUPABASE_TEST_SERVICE_ROLE_KEY are required.")
    if FORBIDDEN_PROJECT_REF in url:
        raise RuntimeError(f"REFUSED: production project ({FORBIDDEN_PROJECT_REF}) not allowed.")
    if ALLOWED_PROJECT_REF not in url:
        raise RuntimeError(f"REFUSED: must target {ALLOWED_PROJECT_REF}.")
    return url, key


def connect(url: str):
    if USING_PSYCOPG3:
        return psycopg.connect(url, autocommit=False, connect_timeout=10)
    conn = psycopg.connect(url, connect_timeout=10)
    conn.autocommit = False
    return conn


def storage_api(
    method: str, path: str, service_key: str, data: bytes | None = None
) -> tuple[int, bytes]:
    headers = {"Authorization": f"Bearer {service_key}", "apikey": service_key}
    if data is not None:
        headers["Content-Type"] = "application/pdf"
    req = urllib.request.Request(
        f"https://{ALLOWED_PROJECT_REF}.supabase.co/storage/v1{path}",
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
    db_url, service_key = get_test_env()
    suffix = uuid.uuid4().hex[:6].upper()
    adm_id = str(uuid.uuid4())
    v1_id = str(uuid.uuid4())
    v2_id = str(uuid.uuid4())
    mid1 = f"SYNTH-P12R-{suffix}"
    mid2 = f"SYNTH-P12M-{suffix}"
    ev_id = f"synth-p12-ev-{suffix.lower()}"
    doc1 = f"{v1_id}/p.pdf"
    doc2 = f"{v2_id}/p.pdf"

    setup_conn = connect(db_url)
    try:
        for uid, doc in ((v1_id, doc1), (v2_id, doc2)):
            st, body = storage_api("POST", f"/object/verification/{doc}", service_key, b"%PDF-1.4 p12")
            assert st in (200, 201), f"Storage upload failed: {st} {body.decode(errors='ignore')}"

        with setup_conn.cursor() as cur:
            cur.execute(
                "insert into auth.users (id, email, email_confirmed_at) values "
                "(%s, %s, now()), (%s, %s, now()), (%s, %s, now())",
                (
                    adm_id,
                    f"p12_adm_{suffix}@example.com",
                    v1_id,
                    f"p12_v1_{suffix}@example.com",
                    v2_id,
                    f"p12_v2_{suffix}@example.com",
                ),
            )
            cur.execute("update public.profiles set role='admin', verification='approved', full_name='P12 Adm' where id=%s", (adm_id,))
            cur.execute("update public.profiles set role='volunteer', verification='approved', full_name='P12 V1' where id=%s", (v1_id,))
            cur.execute("update public.profiles set role='volunteer', verification='approved', full_name='P12 V2' where id=%s", (v2_id,))
            cur.execute(
                "insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available) values "
                "(%s, 'P12 V1', 'Student', 'Coimbatore', true), (%s, 'P12 V2', 'Student', 'Coimbatore', true)",
                (mid1, mid2),
            )
            cur.execute(
                "insert into public.events (id, name, category, description, location, target_city, starts_at, ends_at, capacity) "
                "values (%s, 'P12 Conc', 'School Visits', 'Test', 'Coimbatore', 'Coimbatore', now() + interval '1 day', now() + interval '2 days', 50)",
                (ev_id,),
            )
            cur.execute("set local role authenticated")
            cur.execute("select set_config('request.jwt.claim.role', 'authenticated', true)")
            cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (v1_id,))
            cur.execute("select public.request_volunteer_link(%s, %s)", (mid1, doc1))
            cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (v2_id,))
            cur.execute("select public.request_volunteer_link(%s, %s)", (mid2, doc2))
            cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (adm_id,))
            cur.execute("select public.admin_review_volunteer_link((select id from public.profile_volunteer_links where profile_id=%s), true, 1, true, 'ok')", (v1_id,))
            cur.execute("select public.admin_review_volunteer_link((select id from public.profile_volunteer_links where profile_id=%s), true, 1, true, 'ok')", (v2_id,))
        setup_conn.commit()

        # Session A acquires lock_volunteer_claim for mid1 & mid2, revokes mid1, and moves mid2 to Tier 2,
        # committing AFTER Session B has started admin_send_broadcast (which blocks on lock_volunteer_claim).
        conn_a = connect(db_url)
        conn_b = connect(db_url)
        b_err: list[Exception] = []
        a_locked = threading.Event()

        def session_a() -> None:
            try:
                with conn_a.cursor() as cur:
                    cur.execute("set local role authenticated")
                    cur.execute("select set_config('request.jwt.claim.role', 'authenticated', true)")
                    cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (adm_id,))
                    cur.execute(
                        "select public.admin_revoke_volunteer_link((select id from public.profile_volunteer_links where profile_id=%s), 'conc revoke', 2)",
                        (v1_id,),
                    )
                    cur.execute("reset role")
                    cur.execute("update public.volunteers set is_available=false where upper(trim(maatram_id))=%s", (mid2,))
                a_locked.set()
                time.sleep(0.8)
                conn_a.commit()
            finally:
                conn_a.close()

        def session_b() -> None:
            try:
                a_locked.wait(timeout=10)
                with conn_b.cursor() as cur:
                    cur.execute("set local role authenticated")
                    cur.execute("select set_config('request.jwt.claim.role', 'authenticated', true)")
                    cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (adm_id,))
                    cur.execute("select public.admin_send_broadcast(%s, 1)", (ev_id,))
                conn_b.commit()
            except Exception as exc:
                conn_b.rollback()
                b_err.append(exc)
            finally:
                conn_b.close()

        ta = threading.Thread(target=session_a)
        tb = threading.Thread(target=session_b)
        ta.start(); tb.start(); ta.join(); tb.join()
        assert not b_err, f"Session B failed: {b_err}"

        with setup_conn.cursor() as cur:
            cur.execute(
                "select count(*) from public.broadcast_deliveries where event_id=%s and profile_id in (%s, %s)",
                (ev_id, v1_id, v2_id),
            )
            leaked = cur.fetchone()[0]
            assert leaked == 0, f"Concurrent revoked/tier-changed candidate received delivery: {leaked}"

        print("PART 12 CONCURRENCY PASSED: 0 deliveries to concurrently revoked/moved candidates.")
        return 0
    finally:
        for doc in (doc1, doc2):
            storage_api("DELETE", f"/object/verification/{doc}", service_key)
        try:
            setup_conn.rollback()
            with setup_conn.cursor() as cur:
                cur.execute("delete from public.notifications where event_id=%s or user_id in (%s, %s)", (ev_id, v1_id, v2_id))
                cur.execute("delete from public.broadcasts where event_id=%s", (ev_id,))
                cur.execute("delete from public.events where id=%s", (ev_id,))
                cur.execute("delete from public.profile_volunteer_links where volunteer_maatram_id in (%s, %s)", (mid1, mid2))
                cur.execute("delete from public.volunteers where maatram_id in (%s, %s)", (mid1, mid2))
                cur.execute("delete from auth.users where id in (%s, %s, %s)", (adm_id, v1_id, v2_id))
            setup_conn.commit()
        finally:
            setup_conn.close()


if __name__ == "__main__":
    raise SystemExit(main())
