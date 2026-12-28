"""Part 10 Concurrent Registration & Count-Sync Claim Test (Isolated Project ONLY).

Tests:
  1. Two simultaneous register_event calls against capacity=1 allow exactly 1 confirmed
     registration and keep event_registration_counts.confirmed_count == 1.
  2. Two simultaneous claim_fcm_count_updates calls never double-claim the same token.
  3. Complete cleanup via supported Storage API + SQL verification.

Targets ONLY sxmgpbapzmxisbrazxhx. Requires SUPABASE_TEST_DB_URL & SUPABASE_TEST_SERVICE_ROLE_KEY.
"""

from __future__ import annotations

import os
import sys
import threading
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
    mid1 = f"SYNTH-P10A-{suffix}"
    ev_id = f"synth-p10-ev-{suffix.lower()}"
    tok1 = f"p10_conc_tok_{suffix}_{uuid.uuid4().hex}"
    doc = f"{v1_id}/p.pdf"

    setup_conn = connect(db_url)
    try:
        st, body = storage_api("POST", f"/object/verification/{doc}", service_key, b"%PDF-1.4 p10")
        assert st in (200, 201), f"Storage upload failed: {st} {body.decode(errors='ignore')}"

        with setup_conn.cursor() as cur:
            cur.execute(
                "insert into auth.users (id, email, email_confirmed_at) values "
                "(%s, %s, now()), (%s, %s, now()), (%s, %s, now())",
                (
                    adm_id,
                    f"p10_adm_{suffix}@example.com",
                    v1_id,
                    f"p10_v1_{suffix}@example.com",
                    v2_id,
                    f"p10_v2_{suffix}@example.com",
                ),
            )
            cur.execute("update public.profiles set role='admin', verification='approved', full_name='P10 Adm' where id=%s", (adm_id,))
            cur.execute("update public.profiles set role='volunteer', verification='approved', full_name='P10 V1' where id=%s", (v1_id,))
            cur.execute("update public.profiles set role='volunteer', verification='approved', full_name='P10 V2' where id=%s", (v2_id,))
            cur.execute("insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available) values (%s, 'P10 V1', 'Student', 'Chennai', true)", (mid1,))
            cur.execute("insert into public.events (id, name, category, description, location, target_city, starts_at, ends_at, capacity) values (%s, 'P10 Conc', 'School Visits', 'Test', 'Chennai', 'Chennai', now() + interval '1 day', now() + interval '2 days', 1)", (ev_id,))
            cur.execute("select private.sync_event_registration_count(%s, false)", (ev_id,))
            cur.execute("set local role authenticated")
            cur.execute("select set_config('request.jwt.claim.role', 'authenticated', true)")
            cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (v1_id,))
            cur.execute("select public.request_volunteer_link(%s, %s)", (mid1, doc))
            cur.execute("select public.register_push_token(%s, 'android')", (tok1,))
            cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (adm_id,))
            cur.execute("select public.admin_review_volunteer_link((select id from public.profile_volunteer_links where profile_id=%s), true, 1, true, 'ok')", (v1_id,))
            cur.execute("select public.admin_send_broadcast(%s, 1)", (ev_id,))
        setup_conn.commit()

        # 1. Simultaneous register_event at capacity=1
        b1 = threading.Barrier(2)
        reg_outcomes: list[str] = ["", ""]

        def reg_worker(idx: int, uid: str) -> None:
            c = connect(db_url)
            try:
                with c.cursor() as cur:
                    b1.wait(timeout=10)
                    cur.execute("set local role authenticated")
                    cur.execute("select set_config('request.jwt.claim.role', 'authenticated', true)")
                    cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (uid,))
                    cur.execute("select public.register_event(%s)", (ev_id,))
                c.commit()
                reg_outcomes[idx] = "ok"
            except Exception as exc:
                c.rollback()
                reg_outcomes[idx] = f"err:{exc}"
            finally:
                c.close()

        t1 = threading.Thread(target=reg_worker, args=(0, v1_id))
        t2 = threading.Thread(target=reg_worker, args=(1, v2_id))
        t1.start(); t2.start(); t1.join(); t2.join()
        assert reg_outcomes.count("ok") == 1, f"Expected 1 winner, got {reg_outcomes}"

        with setup_conn.cursor() as cur:
            cur.execute("select confirmed_count from public.event_registration_counts where event_id=%s", (ev_id,))
            assert cur.fetchone()[0] == 1

        # 2. Run two simultaneous claim_fcm_count_updates calls
        b2 = threading.Barrier(2)
        claims: list[list[tuple]] = [[], []]

        def claim_worker(idx: int) -> None:
            c = connect(db_url)
            try:
                with c.cursor() as cur:
                    b2.wait(timeout=10)
                    cur.execute(
                        "select attempt_id, event_id, count_version, token_id, profile_id "
                        "from public.claim_fcm_count_updates(100) where event_id=%s",
                        (ev_id,),
                    )
                    claims[idx] = cur.fetchall()
                c.commit()
            finally:
                c.close()

        c1 = threading.Thread(target=claim_worker, args=(0,))
        c2 = threading.Thread(target=claim_worker, args=(1,))
        c1.start(); c2.start(); c1.join(); c2.join()

        all_claims = claims[0] + claims[1]
        unique_keys = {(r[1], r[2], r[3]) for r in all_claims}
        assert len(all_claims) == len(unique_keys), (
            f"Duplicate (event_id, count_version, token_id) claim detected: {all_claims}"
        )
        v1_claims = [r for r in all_claims if str(r[4]) == v1_id]
        assert len(v1_claims) == 1, (
            f"Expected exactly 1 claim for synthetic recipient {v1_id}, got {v1_claims}"
        )

        print(
            f"PART 10 CONCURRENCY PASSED: reg={reg_outcomes}, "
            f"session_claims={[len(claims[0]), len(claims[1])]}, "
            f"v1_claims={len(v1_claims)}, unique_keys={len(unique_keys)}"
        )
        return 0
    finally:
        cleanup_errors: list[str] = []
        del_st, _ = storage_api("DELETE", f"/object/verification/{doc}", service_key)
        if del_st not in (200, 204, 404):
            cleanup_errors.append(f"Storage delete failed: {del_st}")
        head_st, _ = storage_api("HEAD", f"/object/verification/{doc}", service_key)
        if head_st not in (400, 404):
            cleanup_errors.append(f"Storage verify failed: {head_st}")
        try:
            setup_conn.rollback()
            with setup_conn.cursor() as cur:
                cur.execute("delete from public.notifications where event_id=%s or user_id in (%s, %s)", (ev_id, v1_id, v2_id))
                cur.execute("delete from public.broadcasts where event_id=%s", (ev_id,))
                cur.execute("delete from public.events where id=%s", (ev_id,))
                cur.execute("delete from public.profile_volunteer_links where volunteer_maatram_id=%s", (mid1,))
                cur.execute("delete from public.volunteers where maatram_id=%s", (mid1,))
                cur.execute("delete from auth.users where id in (%s, %s, %s)", (adm_id, v1_id, v2_id))
            setup_conn.commit()
        except Exception as exc:
            cleanup_errors.append(f"SQL cleanup failed: {exc}")
        finally:
            setup_conn.close()
        if cleanup_errors:
            raise RuntimeError("; ".join(cleanup_errors))
        print("CLEANUP VERIFIED.")


if __name__ == "__main__":
    raise SystemExit(main())
