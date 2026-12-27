"""Automated two-session PostgreSQL concurrency test for Migration 0009.

Targets ONLY the isolated Supabase test project (sxmgpbapzmxisbrazxhx).
Reads DB credentials exclusively from SUPABASE_TEST_DB_URL.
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
            "ERROR: Install psycopg (pip install \"psycopg[binary]\") or psycopg2-binary first.",
            file=sys.stderr,
        )
        sys.exit(2)


def get_test_db_url() -> str:
    url = os.environ.get("SUPABASE_TEST_DB_URL", "").strip()
    if not url:
        raise RuntimeError(
            "SUPABASE_TEST_DB_URL is not set. Set it to your isolated test DB connection string."
        )
    if FORBIDDEN_PROJECT_REF in url:
        raise RuntimeError(
            f"REFUSED: SUPABASE_TEST_DB_URL references production project ({FORBIDDEN_PROJECT_REF})."
        )
    if EXPECTED_PROJECT_REF not in url:
        raise RuntimeError(
            f"REFUSED: SUPABASE_TEST_DB_URL must reference isolated test project {EXPECTED_PROJECT_REF}."
        )
    return url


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


def main() -> int:
    url = get_test_db_url()
    suffix = uuid.uuid4().hex[:8].upper()
    mid = f"SYNTH-CONC-{suffix}"
    adm_id = uuid.uuid4()
    vol_a = uuid.uuid4()
    vol_b = uuid.uuid4()
    doc_a = f"{vol_a}/conc_a.pdf"
    doc_b = f"{vol_b}/conc_b.pdf"

    setup_conn = connect(url)
    conn1 = connect(url)
    conn2 = connect(url)

    try:
        # Seed isolated synthetic fixtures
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
                    f"conc_adm_{suffix}@example.com",
                    str(vol_a),
                    f"conc_a_{suffix}@example.com",
                    str(vol_b),
                    f"conc_b_{suffix}@example.com",
                ),
            )
            cur.execute(
                "update public.profiles set role = 'admin', verification = 'approved', full_name = 'Conc Adm' where id = %s",
                (str(adm_id),),
            )
            cur.execute(
                "update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Conc Vol A' where id = %s",
                (str(vol_a),),
            )
            cur.execute(
                "update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Conc Vol B' where id = %s",
                (str(vol_b),),
            )
            cur.execute(
                """
                insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available)
                values (%s, 'Synthetic Concurrent Volunteer', 'Student', 'Chennai', true)
                """,
                (mid,),
            )
            cur.execute(
                """
                insert into storage.objects (bucket_id, name) values
                  ('verification', %s),
                  ('verification', %s)
                """,
                (doc_a, doc_b),
            )
        setup_conn.commit()

        # -----------------------------------------------------------------
        # Test 1: Simultaneous claims for the same Maatram ID
        # -----------------------------------------------------------------
        print(f"[1/2] Testing simultaneous claims for {mid}...")
        with conn1.cursor() as cur1:
            set_auth_context(cur1, vol_a)
            cur1.execute("select public.request_volunteer_link(%s, %s)", (mid, doc_a))
            res1 = cur1.fetchone()[0]
            assert res1["status"] == "pending", f"Expected pending for Vol A, got {res1}"

        claim2_result: dict[str, object] = {}

        def run_claim2() -> None:
            try:
                with conn2.cursor() as cur2:
                    set_auth_context(cur2, vol_b)
                    cur2.execute(
                        "select public.request_volunteer_link(%s, %s)", (mid, doc_b)
                    )
                    claim2_result["res"] = cur2.fetchone()[0]
                conn2.commit()
            except Exception as exc:  # noqa: BLE001
                conn2.rollback()
                claim2_result["err"] = exc

        t2 = threading.Thread(target=run_claim2, daemon=True)
        t2.start()
        time.sleep(0.4)
        assert t2.is_alive(), "Session 2 did not block on advisory lock while Session 1 was open."

        conn1.commit()
        t2.join(timeout=10)
        assert not t2.is_alive(), "Session 2 timed out or deadlocked after Session 1 committed."
        if "err" in claim2_result:
            raise RuntimeError(f"Session 2 claim failed unexpectedly: {claim2_result['err']}")
        res2 = claim2_result["res"]
        assert isinstance(res2, dict) and res2["status"] == "conflicting", (
            f"Expected conflicting status for Vol B, got {res2}"
        )
        print("      PASS: Session 2 waited cleanly and received status='conflicting'.")

        # Fetch both link IDs
        with setup_conn.cursor() as cur:
            cur.execute(
                "select id from public.profile_volunteer_links where profile_id = %s",
                (str(vol_a),),
            )
            link_a = cur.fetchone()[0]
            cur.execute(
                "select id from public.profile_volunteer_links where profile_id = %s",
                (str(vol_b),),
            )
            link_b = cur.fetchone()[0]

        # -----------------------------------------------------------------
        # Test 2: Simultaneous admin approvals for conflicting claims
        # -----------------------------------------------------------------
        print(f"[2/2] Testing simultaneous admin approvals for {mid}...")
        with conn1.cursor() as cur1:
            set_auth_context(cur1, adm_id)
            cur1.execute(
                "select public.admin_review_volunteer_link(%s, true, 1, true, 'Concurrent approval 1')",
                (link_a,),
            )

        approve2_result: dict[str, object] = {}

        def run_approve2() -> None:
            try:
                with conn2.cursor() as cur2:
                    set_auth_context(cur2, adm_id)
                    cur2.execute(
                        "select public.admin_review_volunteer_link(%s, true, 1, true, 'Concurrent approval 2')",
                        (link_b,),
                    )
                conn2.commit()
            except Exception as exc:  # noqa: BLE001
                conn2.rollback()
                approve2_result["err"] = exc

        t2 = threading.Thread(target=run_approve2, daemon=True)
        t2.start()
        time.sleep(0.4)
        assert t2.is_alive(), "Session 2 approval did not block on advisory lock."

        conn1.commit()
        t2.join(timeout=10)
        assert not t2.is_alive(), "Session 2 approval timed out or deadlocked."
        err = approve2_result.get("err")
        assert err is not None, "Expected Session 2 duplicate approval to fail, but it succeeded."
        err_msg = str(err)
        assert "already holds an approved link" in err_msg, (
            f"Unexpected error from Session 2 (possible deadlock/timeout?): {err_msg}"
        )

        with setup_conn.cursor() as cur:
            cur.execute(
                "select count(*) from public.profile_volunteer_links where volunteer_maatram_id = %s and status = 'approved'",
                (mid,),
            )
            approved_count = cur.fetchone()[0]
            assert approved_count == 1, f"Expected exactly 1 approved row, found {approved_count}"

        print("      PASS: Duplicate approval rejected; exactly 1 approved mapping exists.")
        print("ALL CONCURRENCY TESTS PASSED")
        return 0
    finally:
        for c in (conn1, conn2):
            try:
                c.rollback()
                c.close()
            except Exception as exc:
                print(f"WARN: closing worker connection failed: {exc}", file=sys.stderr)

        cleanup_errors: list[str] = []
        try:
            setup_conn.rollback()
            with setup_conn.cursor() as cur:
                cur.execute(
                    "delete from public.profile_volunteer_links where volunteer_maatram_id = %s",
                    (mid,),
                )
                cur.execute("delete from public.volunteers where maatram_id = %s", (mid,))
                cur.execute(
                    "delete from auth.users where id in (%s, %s, %s)",
                    (str(adm_id), str(vol_a), str(vol_b)),
                )
            setup_conn.commit()

            with setup_conn.cursor() as cur:
                cur.execute(
                    "select count(*) from public.profile_volunteer_links where volunteer_maatram_id = %s",
                    (mid,),
                )
                rem_links = cur.fetchone()[0]
                cur.execute(
                    "select count(*) from public.volunteers where maatram_id = %s",
                    (mid,),
                )
                rem_vols = cur.fetchone()[0]
                if rem_links != 0 or rem_vols != 0:
                    cleanup_errors.append(
                        f"Cleanup verification failed: links={rem_links}, volunteers={rem_vols} for {mid}"
                    )
            setup_conn.close()
        except Exception as exc:
            cleanup_errors.append(f"SQL cleanup failed: {exc}")

        service_key = os.environ.get("SUPABASE_TEST_SERVICE_ROLE_KEY", "").strip()
        if service_key:
            req = urllib.request.Request(
                f"https://{EXPECTED_PROJECT_REF}.supabase.co/storage/v1/object/verification",
                data=json.dumps({"prefixes": [doc_a, doc_b]}).encode("utf-8"),
                method="DELETE",
                headers={
                    "Authorization": f"Bearer {service_key}",
                    "apikey": service_key,
                    "Content-Type": "application/json",
                },
            )
            try:
                with urllib.request.urlopen(req, timeout=10) as resp:
                    if resp.status not in (200, 204):
                        cleanup_errors.append(
                            f"Storage API cleanup returned HTTP {resp.status}"
                        )
            except urllib.error.URLError as exc:
                cleanup_errors.append(f"Storage API cleanup failed: {exc}")
        else:
            print(
                f"INFO: Set SUPABASE_TEST_SERVICE_ROLE_KEY to delete test storage objects ({doc_a}, {doc_b}) via Storage API.",
                file=sys.stderr,
            )

        if cleanup_errors:
            raise RuntimeError("; ".join(cleanup_errors))


if __name__ == "__main__":
    raise SystemExit(main())
