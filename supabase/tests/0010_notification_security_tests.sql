-- Automated SQL security tests for migration 0010_secure_tier_notifications.sql.
-- Run in an ISOLATED Supabase test project SQL Editor (sxmgpbapzmxisbrazxhx).
-- Wrapped in BEGIN ... ROLLBACK so all synthetic data reverts cleanly.

begin;

do $$
declare
  adm_id     uuid := gen_random_uuid();
  vol_t1     uuid := gen_random_uuid();
  vol_t2     uuid := gen_random_uuid();
  vol_t3     uuid := gen_random_uuid();
  vol_legacy uuid := gen_random_uuid();
  vol_rev    uuid := gen_random_uuid();
  mid_t1     text := upper('SYNTH-NTF-T1-' || substr(md5(random()::text), 1, 6));
  mid_t2     text := upper('SYNTH-NTF-T2-' || substr(md5(random()::text), 1, 6));
  mid_t3     text := upper('SYNTH-NTF-T3-' || substr(md5(random()::text), 1, 6));
  mid_legacy text := upper('SYNTH-NTF-LG-' || substr(md5(random()::text), 1, 6));
  mid_rev    text := upper('SYNTH-NTF-RV-' || substr(md5(random()::text), 1, 6));
  ev_id      text := 'synth-ntf-ev-' || substr(md5(random()::text), 1, 6);
  link_rev   bigint;
  aud_before jsonb;
  t1_base_r  int;
  t2_base_r  int;
  t3_base_r  int;
  res1       jsonb;
  res2       jsonb;
  res3       jsonb;
  res_dup    jsonb;
  cnt        int;
  bad_tier   int;
  blocked    boolean;
begin
  -- Seed isolated synthetic students (required by profiles.student_id FK), accounts, volunteers, proofs, and event
  insert into public.students (maatram_id, name, member_type, location)
  values (mid_legacy, 'Legacy Student', 'Student', 'Chennai');

  insert into auth.users (id, email, email_confirmed_at) values
    (adm_id,     'ntf_adm@example.com', now()),
    (vol_t1,     'ntf_t1@example.com',  now()),
    (vol_t2,     'ntf_t2@example.com',  now()),
    (vol_t3,     'ntf_t3@example.com',  now()),
    (vol_legacy, 'ntf_leg@example.com', now()),
    (vol_rev,    'ntf_rev@example.com', now());

  update public.profiles set role = 'admin', verification = 'approved', full_name = 'Ntf Adm' where id = adm_id;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Ntf T1' where id = vol_t1;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Ntf T2' where id = vol_t2;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Ntf T3' where id = vol_t3;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Ntf Leg', student_id = mid_legacy where id = vol_legacy;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Ntf Rev' where id = vol_rev;

  insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available)
  values
    (mid_t1,     'T1 Verified',     'Student', 'Chennai',    true),
    (mid_t2,     'T2 Unavailable',  'Student', 'Chennai',    false),
    (mid_t3,     'T3 Other City',   'Student', 'Coimbatore', true),
    (mid_legacy, 'Legacy Unlinked', 'Student', 'Chennai',    true),
    (mid_rev,    'Revoked T1',      'Student', 'Chennai',    true);

  insert into storage.objects (bucket_id, name) values
    ('verification', vol_t1::text || '/p.pdf'),
    ('verification', vol_t2::text || '/p.pdf'),
    ('verification', vol_t3::text || '/p.pdf'),
    ('verification', vol_rev::text || '/p.pdf');

  insert into public.events (
    id, name, category, description, location, target_city, starts_at, ends_at, capacity
  ) values (
    ev_id, 'Ntf Test Event', 'School Visits', 'Test', 'Chennai', 'Chennai',
    now() + interval '1 day', now() + interval '1 day 3 hours', 20
  );

  -- Capture dynamic baseline reachable counts BEFORE approving our synthetic links
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  aud_before := public.admin_audience(ev_id);
  t1_base_r  := coalesce(((aud_before -> 'audienceTiers' -> 0) ->> 'reachable')::int, -1);
  t2_base_r  := coalesce(((aud_before -> 'audienceTiers' -> 1) ->> 'reachable')::int, -1);
  t3_base_r  := coalesce(((aud_before -> 'audienceTiers' -> 2) ->> 'reachable')::int, -1);
  if t1_base_r < 0 or t2_base_r < 0 or t3_base_r < 0 then
    raise exception 'TEST FAILED: missing reachable baseline in admin_audience (%)', aud_before;
  end if;

  -- Submit link claims for T1, T2, T3, and Revoked
  perform set_config('request.jwt.claim.sub', vol_t1::text, true);
  perform public.request_volunteer_link(mid_t1, vol_t1::text || '/p.pdf');

  perform set_config('request.jwt.claim.sub', vol_t2::text, true);
  perform public.request_volunteer_link(mid_t2, vol_t2::text || '/p.pdf');

  perform set_config('request.jwt.claim.sub', vol_t3::text, true);
  perform public.request_volunteer_link(mid_t3, vol_t3::text || '/p.pdf');

  perform set_config('request.jwt.claim.sub', vol_rev::text, true);
  perform public.request_volunteer_link(mid_rev, vol_rev::text || '/p.pdf');

  -- 1. Unauthorized access: volunteer blocked from admin RPCs
  blocked := false;
  begin
    perform public.admin_send_broadcast(ev_id, 1);
  exception when sqlstate '42501' then
    blocked := true;
  end;
  if not blocked then raise exception 'TEST FAILED: non-admin called admin_send_broadcast'; end if;

  blocked := false;
  begin
    perform public.admin_broadcast_capabilities();
  exception when sqlstate '42501' then
    blocked := true;
  end;
  if not blocked then raise exception 'TEST FAILED: non-admin called admin_broadcast_capabilities'; end if;

  -- Admin approves T1, T2, T3, and approves-then-revokes Rev (verify 0009 arg order)
  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  perform public.admin_review_volunteer_link(
    (select id from public.profile_volunteer_links where profile_id = vol_t1), true, 1, true, 'ok'
  );
  perform public.admin_review_volunteer_link(
    (select id from public.profile_volunteer_links where profile_id = vol_t2), true, 1, true, 'ok'
  );
  perform public.admin_review_volunteer_link(
    (select id from public.profile_volunteer_links where profile_id = vol_t3), true, 1, true, 'ok'
  );
  select id into link_rev from public.profile_volunteer_links where profile_id = vol_rev;
  perform public.admin_review_volunteer_link(link_rev, true, 1, true, 'ok');
  perform public.admin_revoke_volunteer_link(link_rev, 'Revoked before broadcast', 2);

  -- 2. Invalid tiers rejected (0, 4, null)
  for bad_tier in select unnest(array[0, 4, null::int]) loop
    blocked := false;
    begin
      perform public.admin_send_broadcast(ev_id, bad_tier);
    exception when others then
      blocked := true;
    end;
    if not blocked then raise exception 'TEST FAILED: invalid tier % was accepted', bad_tier; end if;
  end loop;

  -- 3. Tier 1 broadcast: delivers to vol_t1 (and any pre-existing baseline reachable), excludes T2/T3/legacy/revoked
  res1 := public.admin_send_broadcast(ev_id, 1);
  if coalesce((res1 ->> 'reachable')::int, -1) <> t1_base_r + 1 then
    raise exception 'TEST FAILED: Tier 1 reachable expected %, got %', t1_base_r + 1, res1;
  end if;
  if coalesce((res1 ->> 'delivered')::int, -1) <> t1_base_r + 1 then
    raise exception 'TEST FAILED: Tier 1 delivered expected %, got %', t1_base_r + 1, res1;
  end if;

  -- Recipient-level RLS check under authenticated role:
  -- vol_t1 can read own notification; vol_t2 cannot read vol_t1's notification
  perform set_config('request.jwt.claim.sub', vol_t1::text, true);
  select count(*) into cnt
  from public.notifications
  where event_id = ev_id and tier = 1;
  if cnt <> 1 then raise exception 'TEST FAILED: vol_t1 could not read own Tier 1 notification under RLS (%)', cnt; end if;

  perform set_config('request.jwt.claim.sub', vol_t2::text, true);
  select count(*) into cnt
  from public.notifications
  where event_id = ev_id;
  if cnt <> 0 then raise exception 'TEST FAILED: vol_t2 read another volunteer notification under RLS (%)', cnt; end if;

  -- Privileged DB-level check (notifications RLS hides other users' rows from authenticated adm_id)
  execute 'reset role';
  select count(*) into cnt
  from public.notifications
  where user_id = vol_t1 and event_id = ev_id and tier = 1;
  if cnt <> 1 then raise exception 'TEST FAILED: vol_t1 notification event_id/tier mismatch (%)', cnt; end if;

  select count(*) into cnt
  from public.notifications
  where user_id in (vol_t2, vol_t3, vol_legacy, vol_rev) and event_id = ev_id;
  if cnt <> 0 then raise exception 'TEST FAILED: non-T1/legacy/revoked received Tier 1 notification (%)', cnt; end if;

  -- Restore authenticated admin context before next RPC
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  -- 4. Repeated Tier 1 broadcast: 0 new deliveries, alreadyDelivered = t1_base_r + 1
  res_dup := public.admin_send_broadcast(ev_id, 1);
  if coalesce((res_dup ->> 'delivered')::int, -1) <> 0
     or coalesce((res_dup ->> 'alreadyDelivered')::int, -1) <> t1_base_r + 1 then
    raise exception 'TEST FAILED: repeated Tier 1 broadcast not deduplicated (%)', res_dup;
  end if;

  -- 5. Tier 2 and Tier 3 broadcasts: deliver strictly to vol_t2 and vol_t3 respectively
  res2 := public.admin_send_broadcast(ev_id, 2);
  if coalesce((res2 ->> 'reachable')::int, -1) <> t2_base_r + 1 then
    raise exception 'TEST FAILED: Tier 2 reachable expected %, got %', t2_base_r + 1, res2;
  end if;
  perform set_config('request.jwt.claim.sub', vol_t2::text, true);
  select count(*) into cnt from public.notifications where event_id = ev_id and tier = 2;
  if cnt <> 1 then raise exception 'TEST FAILED: vol_t2 could not read own Tier 2 notification under RLS (%)', cnt; end if;

  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  res3 := public.admin_send_broadcast(ev_id, 3);
  if coalesce((res3 ->> 'reachable')::int, -1) <> t3_base_r + 1 then
    raise exception 'TEST FAILED: Tier 3 reachable expected %, got %', t3_base_r + 1, res3;
  end if;
  perform set_config('request.jwt.claim.sub', vol_t3::text, true);
  select count(*) into cnt from public.notifications where event_id = ev_id and tier = 3;
  if cnt <> 1 then raise exception 'TEST FAILED: vol_t3 could not read own Tier 3 notification under RLS (%)', cnt; end if;

  -- 6. Cross-tier deduplication: move vol_t1 to unavailable (Tier 2) and re-send Tier 2 -> vol_t1 must NOT get a 2nd notification
  execute 'reset role';
  update public.volunteers set is_available = false where maatram_id = mid_t1;
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  res_dup := public.admin_send_broadcast(ev_id, 2);
  if coalesce((res_dup ->> 'delivered')::int, -1) <> 0 then
    raise exception 'TEST FAILED: cross-tier duplicate was delivered to vol_t1 (%)', res_dup;
  end if;

  -- 7. Privileged DB-level check: notification count, non-null notification_id, and ledger consistency
  execute 'reset role';
  select count(*) into cnt from public.notifications where user_id = vol_t1 and event_id = ev_id;
  if cnt <> 1 then raise exception 'TEST FAILED: vol_t1 has % notifications for ev_id (expected 1)', cnt; end if;

  select count(*) into cnt
  from public.broadcast_deliveries bd
  where bd.event_id = ev_id and bd.notification_id is null;
  if cnt <> 0 then
    raise exception 'TEST FAILED: found % broadcast_deliveries rows with NULL notification_id', cnt;
  end if;

  select count(*) into cnt
  from public.broadcast_deliveries bd
  join public.notifications n
    on n.id = bd.notification_id
   and n.user_id = bd.profile_id
   and n.event_id = bd.event_id
   and n.tier = bd.tier
  where bd.event_id = ev_id;
  if cnt <> coalesce((select sum(b.delivered) from public.broadcasts b where b.event_id = ev_id), -1) then
    raise exception 'TEST FAILED: ledger/notification count (%) does not match broadcasts.delivered sum', cnt;
  end if;

  -- 8. Historical pre-0010 broadcast guard: blocks resends across ALL tiers of the event
  insert into public.broadcasts (event_id, tier, matched, delivered, test, eligible)
  values (ev_id, 3, 1, 1, false, null);
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  blocked := false;
  begin
    perform public.admin_send_broadcast(ev_id, 1);
  exception when others then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: ambiguous pre-0010 broadcast resend across tiers was not blocked';
  end if;

  execute 'reset role';
  raise notice 'ALL MIGRATION 0010 NOTIFICATION SECURITY TESTS PASSED';
end $$;

rollback;
