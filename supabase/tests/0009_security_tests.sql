-- Executable database security test script for migration 0009_secure_volunteer_mapping.sql.
-- Run in an ISOLATED Supabase test project SQL Editor.
-- Wrapped in BEGIN ... ROLLBACK so all test fixtures and mutations are reverted.

begin;

do $$
declare
  adm_id   uuid := gen_random_uuid();
  vol_a    uuid := gen_random_uuid();
  vol_b    uuid := gen_random_uuid();
  mid_1    text := 'TEST-SEC-001';
  mid_2    text := 'TEST-SEC-002';
  ev_id    text := 'test-sec-event-001';
  doc_a    text;
  doc_b    text;
  link_a   bigint;
  link_b   bigint;
  rev_a    int;
  aud_json jsonb;
  r_base   int;
  t1_reach int;
  blocked  boolean;
  long_300 text := repeat('x', 300);
begin
  doc_a := vol_a::text || '/link_test_a.pdf';
  doc_b := vol_b::text || '/link_test_b.pdf';

  -- Seed isolated test users, profiles, storage objects, volunteers, students, and event
  insert into auth.users (id, email, email_confirmed_at) values
    (adm_id, 'test_adm_sec@example.com', now()),
    (vol_a,  'test_vol_a@example.com',   now()),
    (vol_b,  'test_vol_b@example.com',   now());

  update public.profiles set role = 'admin', verification = 'approved', full_name = 'Sec Admin'
   where id = adm_id;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Vol A'
   where id = vol_a;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Vol B'
   where id = vol_b;

  insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available)
  values
    (mid_1, 'Test Volunteer One', 'Student', 'Chennai', true),
    (mid_2, 'Test Volunteer Two', 'Alumni',  'Chennai', true)
  on conflict do nothing;

  insert into public.students (maatram_id, name, member_type, location, email_id)
  values
    (mid_1, 'Test Volunteer One', 'Student', 'Chennai', 'test_vol_a@example.com'),
    (mid_2, 'Test Volunteer Two', 'Alumni Volunteer', 'Chennai', 'test_vol_b@example.com')
  on conflict do nothing;

  insert into storage.objects (bucket_id, name, owner)
  values
    ('verification', doc_a, vol_a),
    ('verification', doc_b, vol_b);

  insert into public.events (
    id, name, category, description, location, target_city, starts_at, ends_at, capacity
  )
  values (
    ev_id, 'Sec Test Event', 'School Visits', 'Test', 'Chennai', 'Chennai',
    now() + interval '1 day', now() + interval '1 day 3 hours', 10
  )
  on conflict do nothing;

  -- 1. Mismatched legacy student_id must NOT increase reachable count in admin_audience
  if exists (
    select 1 from public.profile_volunteer_links
    where profile_id = vol_a and status = 'approved'
  ) then
    raise exception 'TEST FAILED: vol_a unexpectedly has an approved mapping';
  end if;

  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  aud_json := public.admin_audience(ev_id);
  r_base   := ((aud_json -> 'audienceTiers' -> 0) ->> 'reachable')::int;

  update public.profiles set student_id = mid_2 where id = vol_a;
  aud_json := public.admin_audience(ev_id);
  t1_reach := ((aud_json -> 'audienceTiers' -> 0) ->> 'reachable')::int;
  if t1_reach <> r_base then
    raise exception 'TEST FAILED: legacy student_id increased reachable count from % to %', r_base, t1_reach;
  end if;

  -- 2. link_student refuses silent reassignment of mid_2 held by vol_a
  perform set_config('request.jwt.claim.sub', vol_b::text, true);
  blocked := false;
  begin
    perform public.link_student(mid_2);
  exception when others then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: link_student allowed silent reassignment';
  end if;

  -- 3. Unauthorized access: non-admin blocked from admin RPCs
  perform set_config('request.jwt.claim.sub', vol_a::text, true);
  blocked := false;
  begin
    perform public.admin_volunteer_link_requests();
  exception when sqlstate '42501' then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: non-admin accessed admin_volunteer_link_requests';
  end if;

  -- 4. Volunteer A submits request -> pending (revision 1)
  perform public.request_volunteer_link(mid_1, doc_a);
  select id, revision into link_a, rev_a
  from public.profile_volunteer_links where profile_id = vol_a;
  if rev_a <> 1 then
    raise exception 'TEST FAILED: expected initial revision 1, got %', rev_a;
  end if;

  -- 5. NULL approve must be rejected
  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  blocked := false;
  begin
    perform public.admin_review_volunteer_link(link_a, null, rev_a, true, '');
  exception when others then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: NULL approve was accepted';
  end if;

  -- 6. Approval without confirmed_identity = true must be rejected
  blocked := false;
  begin
    perform public.admin_review_volunteer_link(link_a, true, rev_a, false, '');
  exception when others then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: approval succeeded without confirmed_identity';
  end if;

  -- 7. Stale expected_revision must be rejected
  blocked := false;
  begin
    perform public.admin_review_volunteer_link(link_a, true, rev_a + 99, true, '');
  exception when others then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: stale expected_revision was accepted';
  end if;

  -- 8. Approve with confirmed_identity = true and 300-char admin note (tests reason length cap)
  perform public.admin_review_volunteer_link(link_a, true, rev_a, true, long_300);
  select revision into rev_a from public.profile_volunteer_links where id = link_a;
  if rev_a <> 2 then
    raise exception 'TEST FAILED: expected revision 2 after approval, got %', rev_a;
  end if;

  -- 9. Concurrent / conflicting claim by Volunteer B for mid_1 marks B as conflicting
  perform set_config('request.jwt.claim.sub', vol_b::text, true);
  perform public.request_volunteer_link(mid_1, doc_b);
  select id into link_b from public.profile_volunteer_links where profile_id = vol_b;
  if (select status from public.profile_volunteer_links where id = link_b) <> 'conflicting' then
    raise exception 'TEST FAILED: conflicting claim did not get status conflicting';
  end if;

  -- Admin cannot approve conflicting claim while Volunteer A holds approved link
  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  blocked := false;
  begin
    perform public.admin_review_volunteer_link(link_b, true, 1, true, '');
  exception when others then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: duplicate approved link was allowed';
  end if;

  -- 10. Revocation with stale revision fails; valid expected_revision succeeds
  blocked := false;
  begin
    perform public.admin_revoke_volunteer_link(link_a, 'Stale rev test', 1);
  exception when others then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: revoke succeeded with stale expected_revision';
  end if;

  perform public.admin_revoke_volunteer_link(link_a, 'Verified mismatch', rev_a);
  if (select status from public.profile_volunteer_links where id = link_a) <> 'revoked' then
    raise exception 'TEST FAILED: link_a was not revoked';
  end if;

  -- 11. Audit immutability (UPDATE & DELETE blocked with 42501)
  blocked := false;
  begin
    update public.volunteer_link_audit set reason = 'tamper' where link_id = link_a;
  exception when sqlstate '42501' then
    blocked := true;
  end;
  if not blocked then raise exception 'TEST FAILED: audit update allowed'; end if;

  blocked := false;
  begin
    delete from public.volunteer_link_audit where link_id = link_a;
  exception when sqlstate '42501' then
    blocked := true;
  end;
  if not blocked then raise exception 'TEST FAILED: audit delete allowed'; end if;

  raise notice 'ALL 11 DATABASE SECURITY TESTS PASSED';
end $$;

rollback;
