-- Maatram Volunteer Quest · Part 10 Live Registration Sync & Queue Security Tests
-- Run ONLY in the isolated test project (sxmgpbapzmxisbrazxhx) inside a rollback transaction.

begin;

do $$
declare
  u_adm      uuid := gen_random_uuid();
  u_v1       uuid := gen_random_uuid();
  u_v2       uuid := gen_random_uuid();
  u_pending  uuid := gen_random_uuid();
  u_nonrecip uuid := gen_random_uuid();
  mid1       text := upper('SYNTH-SYNC-V1-' || substr(md5(random()::text), 1, 6));
  mid2       text := upper('SYNTH-SYNC-V2-' || substr(md5(random()::text), 1, 6));
  eid        text := 'synth-sync-ev-' || substr(md5(random()::text), 1, 6);
  tok1       text := 'sync_test_tok_v1_1234567890abcdef';
  tok_non    text := 'sync_test_tok_nonrecip_1234567890abcdef';
  cnt        int;
  w_cnt      int;
  ver1       bigint;
  ver2       bigint;
  claim_cnt  int;
  nonrec_cnt int;
  att_id     bigint;
  c_nonce    uuid;
  c_ver      bigint;
  c_tok_id   bigint;
  ready_ok   boolean;
  rec_ok     boolean;
  ann_id_before bigint;
begin
  -- 1. Seed isolated users, profiles, volunteers, proofs & capacity-1 event
  insert into auth.users (id, email, email_confirmed_at) values
    (u_adm,      'sync_adm@example.com', now()),
    (u_v1,       'sync_v1@example.com',  now()),
    (u_v2,       'sync_v2@example.com',  now()),
    (u_pending,  'sync_pnd@example.com', now()),
    (u_nonrecip, 'sync_nr@example.com',  now());

  update public.profiles set role = 'admin',     verification = 'approved', full_name = 'Sync Adm' where id = u_adm;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Sync V1'  where id = u_v1;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Sync V2'  where id = u_v2;
  update public.profiles set role = 'volunteer', verification = 'pending',  full_name = 'Sync Pnd' where id = u_pending;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Sync NR'  where id = u_nonrecip;

  insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available)
  values
    (mid1, 'Sync V1', 'Student', 'Chennai', true),
    (mid2, 'Sync V2', 'Student', 'Chennai', true);

  insert into storage.objects (bucket_id, name) values
    ('verification', u_v1::text || '/p.pdf'),
    ('verification', u_v2::text || '/p.pdf');

  insert into public.events (
    id, name, category, description, location, target_city, starts_at, ends_at, capacity
  ) values (
    eid, 'Sync Test Drive', 'School Visits', 'Test', 'Chennai', 'Chennai',
    now() + interval '1 day', now() + interval '1 day 3 hours', 1
  );
  perform private.sync_event_registration_count(eid, false);

  -- 2. Approve v1 link (v2 stays unlinked to broadcast; v1 gets tier 1 broadcast)
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  perform set_config('request.jwt.claim.sub', u_v1::text, true);
  perform public.request_volunteer_link(mid1, u_v1::text || '/p.pdf');
  perform public.register_push_token(tok1, 'android');

  perform set_config('request.jwt.claim.sub', u_nonrecip::text, true);
  perform public.register_push_token(tok_non, 'android');

  perform set_config('request.jwt.claim.sub', u_adm::text, true);
  perform public.admin_review_volunteer_link(
    (select id from public.profile_volunteer_links where profile_id = u_v1),
    true, 1, true, 'ok'
  );
  perform public.admin_send_broadcast(eid, 1);

  -- Capture original announcement notification id
  reset role;
  select bd.notification_id into ann_id_before
    from public.broadcast_deliveries bd
   where bd.event_id = eid and bd.profile_id = u_v1;
  if ann_id_before is null then
    raise exception 'TEST FAILED: missing broadcast delivery notification_id';
  end if;

  -- 3. RLS checks: pending user cannot read event_registration_counts; authenticated cannot write
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', u_pending::text, true);
  select count(*) into cnt from public.event_registration_counts where event_id = eid;
  if cnt <> 0 then
    raise exception 'TEST FAILED: pending user read event_registration_counts (%)', cnt;
  end if;

  begin
    insert into public.event_registration_counts (event_id) values ('blocked');
    raise exception 'TEST FAILED: direct INSERT on event_registration_counts succeeded';
  exception when insufficient_privilege then null;
  end;

  begin
    perform * from public.claim_fcm_count_updates(10);
    raise exception 'TEST FAILED: authenticated role executed claim_fcm_count_updates';
  exception when insufficient_privilege then null;
  end;

  -- 4. Register v1 (fills capacity=1), waitlist v2, verify announcement untouched & coalesced registration created
  perform set_config('request.jwt.claim.sub', u_v1::text, true);
  perform public.register_event(eid);

  perform set_config('request.jwt.claim.sub', u_v2::text, true);
  perform public.join_waitlist(eid);

  reset role;
  select confirmed_count, waitlisted_count, count_version
    into cnt, w_cnt, ver1
    from public.event_registration_counts
   where event_id = eid;
  if coalesce(cnt, -1) <> 1 or coalesce(w_cnt, -1) <> 1 or coalesce(ver1, 0) < 1 then
    raise exception 'TEST FAILED: expected confirmed=1, waitlisted=1, got %, % (ver=%)', cnt, w_cnt, ver1;
  end if;

  if not exists (
    select 1 from public.notifications
     where id = ann_id_before and kind = 'announcement'
  ) then
    raise exception 'TEST FAILED: original announcement notification was overwritten';
  end if;

  -- 5. Cancel v1 -> promotes v2 automatically; confirmed stays 1, waitlisted becomes 0, count_version advances
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', u_v1::text, true);
  perform public.cancel_registration(eid);

  reset role;
  select confirmed_count, waitlisted_count, count_version
    into cnt, w_cnt, ver2
    from public.event_registration_counts
   where event_id = eid;
  if coalesce(cnt, -1) <> 1 or coalesce(w_cnt, -1) <> 0 or coalesce(ver2, 0) <= coalesce(ver1, 0) then
    raise exception 'TEST FAILED: waitlist promotion count sync failed (confirmed=%, waitlisted=%, ver2=%, ver1=%)', cnt, w_cnt, ver2, ver1;
  end if;

  if not exists (
    select 1 from public.registrations
     where event_id = eid and user_id = u_v2 and status = 'confirmed' and promoted = true
  ) then
    raise exception 'TEST FAILED: u_v2 was not promoted to confirmed';
  end if;

  -- 6. Claim FCM count updates in a single first batch: ONLY u_v1 (original broadcast recipient)
  --    is claimed, NOT u_nonrecip.
  with first_batch as (
    select *
      from public.claim_fcm_count_updates(100) c
     where c.event_id = eid
  )
  select
    count(*) filter (where fb.profile_id = u_v1),
    count(*) filter (where fb.profile_id = u_nonrecip),
    max(fb.attempt_id) filter (where fb.profile_id = u_v1),
    (array_agg(fb.claim_nonce) filter (where fb.profile_id = u_v1))[1],
    max(fb.count_version) filter (where fb.profile_id = u_v1),
    max(fb.token_id) filter (where fb.profile_id = u_v1)
    into claim_cnt, nonrec_cnt, att_id, c_nonce, c_ver, c_tok_id
    from first_batch fb;

  if coalesce(claim_cnt, -1) <> 1 or coalesce(nonrec_cnt, -1) <> 0 or att_id is null or c_nonce is null then
    raise exception 'TEST FAILED: first claim batch expected 1 for u_v1 and 0 for u_nonrecip (got %, %, att=%)', claim_cnt, nonrec_cnt, att_id;
  end if;

  -- 7. Stale claim_nonce & stale version protection (NULL-safe assertions)
  select public.verify_fcm_count_attempt_ready(att_id, c_nonce) into ready_ok;
  if ready_ok is not true then
    raise exception 'TEST FAILED: valid count attempt failed pre-send check (%)', ready_ok;
  end if;

  select public.record_fcm_count_update_result(
    att_id, gen_random_uuid(), eid, c_ver, c_tok_id, true, 'm1', null, false
  ) into rec_ok;
  if rec_ok is not false then
    raise exception 'TEST FAILED: stale claim_nonce was accepted (%)', rec_ok;
  end if;

  select public.record_fcm_count_update_result(
    att_id, c_nonce, eid, c_ver, c_tok_id, true, 'm1', null, false
  ) into rec_ok;
  if rec_ok is not true then
    raise exception 'TEST FAILED: valid record_fcm_count_update_result failed (%)', rec_ok;
  end if;

  -- 8. Cancel event -> cancelled=true hidden from approved volunteer RLS, visible to admin
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.sub', u_adm::text, true);
  perform public.admin_cancel_event(eid);

  perform set_config('request.jwt.claim.sub', u_v1::text, true);
  select count(*) into cnt from public.event_registration_counts where event_id = eid;
  if cnt <> 0 then
    raise exception 'TEST FAILED: volunteer still saw cancelled event in event_registration_counts (%)', cnt;
  end if;

  perform set_config('request.jwt.claim.sub', u_adm::text, true);
  select count(*) into cnt from public.event_registration_counts where event_id = eid and cancelled = true;
  if cnt <> 1 then
    raise exception 'TEST FAILED: admin could not see cancelled event count row (%)', cnt;
  end if;

  raise notice 'ALL PART 10 LIVE REGISTRATION SYNC TESTS PASSED';
end $$;

rollback;
