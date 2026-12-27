-- Maatram Volunteer Quest · Part 9 FCM Security, Ownership, Multi-Device & Claim Tests
-- Run ONLY in the isolated test project (sxmgpbapzmxisbrazxhx) inside a rollback transaction.

begin;

do $$
declare
  u_vol1    uuid := gen_random_uuid();
  u_vol2    uuid := gen_random_uuid();
  u_revoked uuid := gen_random_uuid();
  u_admin   uuid := gen_random_uuid();
  mid1      text := upper('SYNTH-FCM-T1-' || substr(md5(random()::text), 1, 6));
  mid_rev   text := upper('SYNTH-FCM-RV-' || substr(md5(random()::text), 1, 6));
  eid       text := 'synth-fcm-ev-' || substr(md5(random()::text), 1, 6);
  tok1_a    text := 'fcm_test_token_vol1_devA_1234567890abcdef';
  tok1_b    text := 'fcm_test_token_vol1_devB_1234567890abcdef';
  tok_rev   text := 'fcm_test_token_revoked_1234567890abcdef';
  link_rev  bigint;
  cnt       int;
  r_claim   record;
  att_a     bigint;
  nonce_a   uuid;
  deliv_a   bigint;
  tok_id_a  bigint;
  att_b     bigint;
  nonce_b   uuid;
  deliv_b   bigint;
  tok_id_b  bigint;
  ok        boolean;
  stale_ok  boolean;
  ready_ok  boolean;
begin
  -- 1. Seed synthetic auth users, profiles (using real columns: role, verification, full_name),
  --    volunteers, verification storage proofs, and synthetic event.
  insert into auth.users (id, email, email_confirmed_at) values
    (u_admin,   'fcm_adm@example.com', now()),
    (u_vol1,    'fcm_v1@example.com',  now()),
    (u_vol2,    'fcm_v2@example.com',  now()),
    (u_revoked, 'fcm_rev@example.com', now());

  update public.profiles set role = 'admin',     verification = 'approved', full_name = 'FCM Adm' where id = u_admin;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'FCM V1'  where id = u_vol1;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'FCM V2'  where id = u_vol2;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'FCM Rev' where id = u_revoked;

  insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available)
  values
    (mid1,    'FCM Test Vol 1',   'Student', 'Chennai', true),
    (mid_rev, 'FCM Test Revoked', 'Student', 'Chennai', true);

  insert into storage.objects (bucket_id, name) values
    ('verification', u_vol1::text || '/p.pdf'),
    ('verification', u_revoked::text || '/p.pdf');

  insert into public.events (
    id, name, category, description, location, target_city, starts_at, ends_at, capacity
  ) values (
    eid, 'FCM Test Drive', 'School Visits', 'Test', 'Chennai', 'Chennai',
    now() + interval '1 day', now() + interval '1 day 3 hours', 50
  );

  -- 2. Submit & approve volunteer links using 0009 RPCs, then revoke u_revoked
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  perform set_config('request.jwt.claim.sub', u_vol1::text, true);
  perform public.request_volunteer_link(mid1, u_vol1::text || '/p.pdf');

  perform set_config('request.jwt.claim.sub', u_revoked::text, true);
  select (public.request_volunteer_link(mid_rev, u_revoked::text || '/p.pdf') ->> 'id')::bigint into link_rev;

  perform set_config('request.jwt.claim.sub', u_admin::text, true);
  perform public.admin_review_volunteer_link(
    (select id from public.profile_volunteer_links where profile_id = u_vol1),
    true, 1, true, 'ok'
  );
  perform public.admin_review_volunteer_link(link_rev, true, 1, true, 'ok');
  perform public.admin_revoke_volunteer_link(link_rev, 'revoked before send', 2);

  -- 3. Register two active devices for vol1 and one for revoked user
  perform set_config('request.jwt.claim.sub', u_vol1::text, true);
  perform public.register_push_token(tok1_a, 'android');
  perform public.register_push_token(tok1_b, 'android');

  perform set_config('request.jwt.claim.sub', u_revoked::text, true);
  perform public.register_push_token(tok_rev, 'android');

  perform set_config('request.jwt.claim.sub', u_vol1::text, true);
  select count(*) into cnt from public.device_push_tokens where token in (tok1_a, tok1_b) and active = true;
  if cnt <> 2 then
    raise exception 'TEST FAILED: vol1 expected 2 active tokens, got %', cnt;
  end if;

  -- 4. RLS isolation: vol2 cannot see vol1's tokens
  perform set_config('request.jwt.claim.sub', u_vol2::text, true);
  select count(*) into cnt from public.device_push_tokens where token in (tok1_a, tok1_b);
  if cnt <> 0 then
    raise exception 'TEST FAILED: vol2 read vol1 tokens via RLS (%)', cnt;
  end if;

  -- 5. Direct table mutations & service_role-only RPCs blocked for authenticated role
  begin
    insert into public.device_push_tokens (user_id, token, platform)
    values (u_vol2, 'direct_insert_blocked_token_1234567890', 'android');
    raise exception 'TEST FAILED: direct INSERT on device_push_tokens succeeded';
  exception when insufficient_privilege then null;
  end;

  begin
    perform * from public.claim_fcm_deliveries(eid, 1, 100);
    raise exception 'TEST FAILED: authenticated role executed claim_fcm_deliveries';
  exception when insufficient_privilege then null;
  end;

  -- 6. Admin sends Tier 1 broadcast
  perform set_config('request.jwt.claim.sub', u_admin::text, true);
  perform public.admin_send_broadcast(eid, 1);

  -- 7. Bounded batch test (p_limit = 1 claims only 1 of vol1's 2 devices, next call claims 2nd)
  reset role;
  select * into r_claim
    from public.claim_fcm_deliveries(eid, 1, 1) c
   where c.profile_id in (u_vol1, u_revoked);
  if r_claim.attempt_id is null or r_claim.profile_id <> u_vol1 then
    raise exception 'TEST FAILED: bounded claim batch 1 failed (%)', r_claim.profile_id;
  end if;
  att_a := r_claim.attempt_id;
  nonce_a := r_claim.claim_nonce;
  deliv_a := r_claim.delivery_id;
  tok_id_a := r_claim.token_id;

  select * into r_claim
    from public.claim_fcm_deliveries(eid, 1, 100) c
   where c.profile_id in (u_vol1, u_revoked);
  if r_claim.attempt_id is null or r_claim.profile_id <> u_vol1 then
    raise exception 'TEST FAILED: second batch failed to claim remaining device';
  end if;
  att_b := r_claim.attempt_id;
  nonce_b := r_claim.claim_nonce;
  deliv_b := r_claim.delivery_id;
  tok_id_b := r_claim.token_id;

  -- 8. Immediate duplicate claim must return 0 rows (prevents concurrent duplicate push)
  select count(*) into cnt
    from public.claim_fcm_deliveries(eid, 1, 100) c
   where c.profile_id in (u_vol1, u_revoked);
  if cnt <> 0 then
    raise exception 'TEST FAILED: concurrent duplicate claim returned % rows', cnt;
  end if;

  -- 9. Stale claim_nonce must be rejected by record_fcm_delivery_result
  select public.record_fcm_delivery_result(
    att_a, gen_random_uuid(), deliv_a, tok_id_a, true, 'msg-stale', null, false
  ) into stale_ok;
  if stale_ok then
    raise exception 'TEST FAILED: stale claim_nonce was accepted';
  end if;

  -- 10. Pre-send revalidation passes for att_a, then devA succeeds & devB fails transiently
  select public.verify_fcm_attempt_ready(att_a, nonce_a) into ready_ok;
  if not ready_ok then
    raise exception 'TEST FAILED: valid attempt failed verify_fcm_attempt_ready';
  end if;

  select public.record_fcm_delivery_result(
    att_a, nonce_a, deliv_a, tok_id_a, true, 'msg-1', null, false
  ) into ok;
  if not ok then
    raise exception 'TEST FAILED: valid record_fcm_delivery_result returned false';
  end if;

  select public.record_fcm_delivery_result(
    att_b, nonce_b, deliv_b, tok_id_b, false, null, 'TEMP_ERR', false
  ) into ok;
  if not ok then
    raise exception 'TEST FAILED: failure record_fcm_delivery_result returned false';
  end if;

  -- 11. Reassign tok1_b to vol2 -> pre-send revalidation must reject vol1's pending retry!
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', u_vol2::text, true);
  perform public.register_push_token(tok1_b, 'android');

  -- vol1 can no longer see reassigned tok1_b via RLS
  perform set_config('request.jwt.claim.sub', u_vol1::text, true);
  select count(*) into cnt from public.device_push_tokens where token = tok1_b;
  if cnt <> 0 then
    raise exception 'TEST FAILED: vol1 still saw reassigned token tok1_b (%)', cnt;
  end if;

  -- Service-role retry claim will not claim devB because token now belongs to vol2
  reset role;
  select count(*) into cnt
    from public.claim_fcm_deliveries(eid, 1, 100) c
   where c.profile_id = u_vol1;
  if cnt <> 0 then
    raise exception 'TEST FAILED: reassigned token was still claimed for vol1 (%)', cnt;
  end if;

  -- 12. Logout cleanup deactivates tok1_a
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', u_vol1::text, true);
  perform public.unregister_push_token(tok1_a);
  reset role;
  select count(*) into cnt from public.device_push_tokens where token = tok1_a and active = false;
  if cnt <> 1 then
    raise exception 'TEST FAILED: unregister_push_token did not deactivate tok1_a';
  end if;

  raise notice 'ALL PART 9 FCM SECURITY TESTS PASSED';
end $$;

rollback;
