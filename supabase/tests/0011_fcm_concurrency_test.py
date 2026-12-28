"""Part 9 Concurrent FCM Claim Test (Isolated Test Project ONLY).

Verifies with two independent PostgreSQL connections that simultaneous
`claim_fcm_deliveries` calls cannot double-claim the same `(delivery_id, token_id)`,
and verifies complete synthetic fixture cleanup via the supported Storage API + SQL.

Targets ONLY the isolated Supabase test project (sxmgpbapzmxisbrazxhx).
Requires SUPABASE_TEST_DB_URL (session pooler) and SUPABASE_TEST_SERVICE_ROLE_KEY.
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
    if not url:
        raise RuntimeError("SUPABASE_TEST_DB_URL is not set.")
    if not key:
        raise RuntimeError(
            "SUPABASE_TEST_SERVICE_ROLE_KEY is required so storage cleanup can be executed and verified."
        )
    if FORBIDDEN_PROJECT_REF in url:
        raise RuntimeError(f"REFUSED: production project ({FORBIDDEN_PROJECT_REF}) not allowed.")
    if ALLOWED_PROJECT_REF not in url:
        raise RuntimeError(f"REFUSED: must target isolated test project {ALLOWED_PROJECT_REF}.")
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
    headers = {
        "Authorization": f"Bearer {service_key}",
        "apikey": service_key,
    }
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
    vol_id = str(uuid.uuid4())
    mid = f"SYNTH-FCMC-{suffix}"
    ev_id = f"synth-fcmc-ev-{suffix.lower()}"
    tok = f"fcm_conc_token_{suffix}_{uuid.uuid4().hex}"
    doc = f"{vol_id}/p.pdf"

    setup_conn = connect(db_url)
    try:
        # 1. Upload proof via supported Storage API and seed isolated SQL fixture
        up_status, up_body = storage_api(
            "POST",
            f"/object/verification/{doc}",
            service_key,
            b"%PDF-1.4 synthetic test proof",
        )
        assert up_status in (200, 201), (
            f"Storage upload failed: HTTP {up_status} {up_body.decode(errors='ignore')}"
        )

        with setup_conn.cursor() as cur:
            cur.execute(
                "insert into auth.users (id, email, email_confirmed_at) values (%s, %s, now()), (%s, %s, now())",
                (
                    adm_id,
                    f"fcmc_adm_{suffix}@example.com",
                    vol_id,
                    f"fcmc_vol_{suffix}@example.com",
                ),
            )
            cur.execute(
                "update public.profiles set role = 'admin', verification = 'approved', full_name = 'FCMC Adm' where id = %s",
                (adm_id,),
            )
            cur.execute(
                "update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'FCMC Vol' where id = %s",
                (vol_id,),
            )
            cur.execute(
                "insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available) "
                "values (%s, 'FCMC Vol', 'Student', 'Chennai', true)",
                (mid,),
            )
            cur.execute(
                "insert into public.events (id, name, category, description, location, target_city, starts_at, ends_at, capacity) "
                "values (%s, 'FCMC Event', 'School Visits', 'Test', 'Chennai', 'Chennai', now() + interval '1 day', now() + interval '2 days', 20)",
                (ev_id,),
            )
            cur.execute("set local role authenticated")
            cur.execute("select set_config('request.jwt.claim.role', 'authenticated', true)")
            cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (vol_id,))
            cur.execute("select public.request_volunteer_link(%s, %s)", (mid, doc))
            cur.execute("select public.register_push_token(%s, 'android')", (tok,))
            cur.execute("select set_config('request.jwt.claim.sub', %s, true)", (adm_id,))
            cur.execute(
                "select public.admin_review_volunteer_link((select id from public.profile_volunteer_links where profile_id = %s), true, 1, true, 'ok')",
                (vol_id,),
            )
            cur.execute("select public.admin_send_broadcast(%s, 1)", (ev_id,))
        setup_conn.commit()

        # 2. Run two simultaneous claim_fcm_deliveries calls across independent connections
        barrier = threading.Barrier(2)
        results: list[list[tuple]] = [[], []]
        errors: list[Exception] = []

        def worker(idx: int) -> None:
            conn = connect(db_url)
            try:
                with conn.cursor() as cur:
                    barrier.wait(timeout=10)
                    cur.execute(
                        "select attempt_id, profile_id from public.claim_fcm_deliveries(%s, 1, 100) where profile_id = %s",
                        (ev_id, vol_id),
                    )
                    results[idx] = cur.fetchall()
                conn.commit()
            except Exception as exc:
                conn.rollback()
                errors.append(exc)
            finally:
                conn.close()

        t1 = threading.Thread(target=worker, args=(0,))
        t2 = threading.Thread(target=worker, args=(1,))
        t1.start()
        t2.start()
        t1.join()
        t2.join()

        if errors:
            raise RuntimeError(f"Worker error: {errors}")

        total_claimed = len(results[0]) + len(results[1])
        assert total_claimed == 1, (
            f"Expected exactly 1 total claim across both sessions, got {results}"
        )
        print(
            f"CONCURRENCY TEST PASSED: claims across 2 sessions = {[len(r) for r in results]}"
        )
        return 0
    finally:
        cleanup_errors: list[str] = []

        # 3a. Clean up Storage object via supported Storage API (never direct DELETE on storage.objects)
        del_status, del_body = storage_api("DELETE", f"/object/verification/{doc}", service_key)
        if del_status not in (200, 204, 404):
            cleanup_errors.append(
                f"Storage delete failed for {doc}: HTTP {del_status} {del_body.decode(errors='ignore')}"
            )
        head_status, _ = storage_api("HEAD", f"/object/verification/{doc}", service_key)
        if head_status not in (400, 404):
            cleanup_errors.append(
                f"Storage verification failed: {doc} still exists (HTTP {head_status})"
            )

        # 3b. Clean up synthetic SQL rows (preserving immutable volunteer_link_audit)
        try:
            setup_conn.rollback()
            with setup_conn.cursor() as cur:
                cur.execute(
                    "delete from public.notifications where user_id = %s or event_id = %s",
                    (vol_id, ev_id),
                )
                cur.execute("delete from public.broadcasts where event_id = %s", (ev_id,))
                cur.execute("delete from public.events where id = %s", (ev_id,))
                cur.execute(
                    "delete from public.profile_volunteer_links where volunteer_maatram_id = %s",
                    (mid,),
                )
                cur.execute("delete from public.volunteers where maatram_id = %s", (mid,))
                cur.execute(
                    "delete from auth.users where id in (%s, %s)",
                    (adm_id, vol_id),
                )
            setup_conn.commit()

            with setup_conn.cursor() as cur:
                checks = {
                    "notifications": ("select count(*) from public.notifications where event_id = %s", (ev_id,)),
                    "broadcasts": ("select count(*) from public.broadcasts where event_id = %s", (ev_id,)),
                    "deliveries": ("select count(*) from public.broadcast_deliveries where event_id = %s", (ev_id,)),
                    "events": ("select count(*) from public.events where id = %s", (ev_id,)),
                    "links": ("select count(*) from public.profile_volunteer_links where volunteer_maatram_id = %s", (mid,)),
                    "volunteers": ("select count(*) from public.volunteers where maatram_id = %s", (mid,)),
                    "tokens": ("select count(*) from public.device_push_tokens where token = %s", (tok,)),
                    "users": ("select count(*) from auth.users where id in (%s, %s)", (adm_id, vol_id)),
                }
                for label, (sql, params) in checks.items():
                    cur.execute(sql, params)
                    rem = cur.fetchone()[0]
                    if rem != 0:
                        cleanup_errors.append(
                            f"Cleanup verification failed for {label}: remaining={rem}"
                        )
        except Exception as exc:
            cleanup_errors.append(f"SQL cleanup failed: {exc}")
        finally:
            setup_conn.close()

        if cleanup_errors:
            raise RuntimeError("; ".join(cleanup_errors))
        print("CLEANUP VERIFIED: 0 leftover synthetic rows and storage proof removed.")


if __name__ == "__main__":
    raise SystemExit(main())
