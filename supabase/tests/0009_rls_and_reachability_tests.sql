-- RLS, Authorization, and Reachability Tests for Migration 0009
-- Run in an ISOLATED Supabase test project SQL Editor (e.g. sxmgpbapzmxisbrazxhx).
-- Wrapped in BEGIN ... ROLLBACK so all synthetic data reverts cleanly.
-- Uses SET LOCAL ROLE authenticated to enforce actual Row Level Security policies.

begin;

do $$
declare
  adm_id      uuid := gen_random_uuid();
  vol_a       uuid := gen_random_uuid();
  vol_b       uuid := gen_random_uuid();
  mid_1       text := 'SYNTH-RLS-001';
  mid_2       text := 'SYNTH-RLS-002';
  ev_id       text := 'synth-rls-event-001';
  doc_a       text;
  doc_b       text;
  link_a      bigint;
  link_b      bigint;
  cnt         int;
  aud_before  jsonb;
  aud_after   jsonb;
  aud_revoked jsonb;
  t1_total    int;
  r_before    int;
  r_after     int;
  r_revoked   int;
  blocked     boolean;
begin
  doc_a := vol_a::text || '/rls_proof_a.pdf';
  doc_b := vol_b::text || '/rls_proof_b.pdf';

  -- Seed non-empty synthetic test fixtures
  insert into auth.users (id, email, email_confirmed_at) values
    (adm_id, 'synth_rls_adm@example.com', now()),
    (vol_a,  'synth_rls_a@example.com',   now()),
    (vol_b,  'synth_rls_b@example.com',   now());

  update public.profiles set role = 'admin', verification = 'approved', full_name = 'RLS Admin'
   where id = adm_id;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'RLS Vol A'
   where id = vol_a;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'RLS Vol B'
   where id = vol_b;

  insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available)
  values
    (mid_1, 'Synth RLS One', 'Student', 'Chennai', true),
    (mid_2, 'Synth RLS Two', 'Alumni',  'Chennai', true)
  on conflict do nothing;

  insert into storage.objects (bucket_id, name, owner)
  values
    ('verification', doc_a, vol_a),
    ('verification', doc_b, vol_b);

  insert into public.events (
    id, name, category, description, location, target_city, starts_at, ends_at, capacity
  ) values (
    ev_id, 'Synth RLS Event', 'School Visits', 'RLS test', 'Chennai', 'Chennai',
    now() + interval '1 day', now() + interval '1 day 3 hours', 20
  );

  -- Switch to authenticated role so RLS and table privileges are genuinely enforced
  execute 'set local role authenticated';

  -- 1. Baseline reachability as Admin (non-empty eligible roster, 0 reachable)
  perform set_config('request.jwt.claim.sub', adm_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  aud_before := public.admin_audience(ev_id);
  t1_total   := ((aud_before -> 'audienceTiers' -> 0) ->> 'count')::int;
  r_before   := ((aud_before -> 'audienceTiers' -> 0) ->> 'reachable')::int;
  if t1_total < 2 then
    raise exception 'TEST FAILED: expected non-empty Tier 1 eligible count (>= 2), got %', t1_total;
  end if;

  -- 2. Volunteer A and Volunteer B submit claims (creating 2 distinct mappings)
  perform set_config('request.jwt.claim.sub', vol_a::text, true);
  perform public.request_volunteer_link(mid_1, doc_a);
  select id into link_a from public.profile_volunteer_links where profile_id = vol_a;

  perform set_config('request.jwt.claim.sub', vol_b::text, true);
  perform public.request_volunteer_link(mid_2, doc_b);
  select id into link_b from public.profile_volunteer_links where profile_id = vol_b;

  if link_a is null or link_b is null then
    raise exception 'TEST FAILED: expected both synthetic mappings to be created';
  end if;

  -- 3. RLS read isolation: Vol A sees ONLY own mapping (cannot see Vol B's mapping)
  perform set_config('request.jwt.claim.sub', vol_a::text, true);
  select count(*) into cnt from public.profile_volunteer_links where profile_id in (vol_a, vol_b);
  if cnt <> 1 then
    raise exception 'TEST FAILED: Vol A saw % mapping rows instead of 1', cnt;
  end if;
  select count(*) into cnt from public.profile_volunteer_links where profile_id = vol_b;
  if cnt <> 0 then
    raise exception 'TEST FAILED: Vol A could read Vol B mapping';
  end if;

  -- Vol B sees ONLY own mapping (cannot see Vol A's mapping)
  perform set_config('request.jwt.claim.sub', vol_b::text, true);
  select count(*) into cnt from public.profile_volunteer_links where profile_id in (vol_a, vol_b);
  if cnt <> 1 then
    raise exception 'TEST FAILED: Vol B saw % mapping rows instead of 1', cnt;
  end if;
  select count(*) into cnt from public.profile_volunteer_links where profile_id = vol_a;
  if cnt <> 0 then
    raise exception 'TEST FAILED: Vol B could read Vol A mapping';
  end if;

  -- 4. Volunteers cannot directly INSERT, UPDATE, or DELETE mapping records (must raise 42501)
  perform set_config('request.jwt.claim.sub', vol_a::text, true);

  blocked := false;
  begin
    insert into public.profile_volunteer_links (
      profile_id, volunteer_maatram_id, status, link_method
    ) values (vol_a, 'SYNTH-DIRECT', 'approved', 'signup_claim');
  exception when sqlstate '42501' then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: direct INSERT into profile_volunteer_links succeeded';
  end if;

  blocked := false;
  begin
    update public.profile_volunteer_links set status = 'approved' where id = link_a;
  exception when sqlstate '42501' then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: direct UPDATE on profile_volunteer_links succeeded';
  end if;

  blocked := false;
  begin
    delete from public.profile_volunteer_links where id = link_a;
  exception when sqlstate '42501' then
    blocked := true;
  end;
  if not blocked then
    raise exception 'TEST FAILED: direct DELETE on profile_volunteer_links succeeded';
  end if;

  -- 5. Volunteers cannot read audit history (RLS returns 0 rows even though audit rows exist)
  select count(*) into cnt from public.volunteer_link_audit where link_id in (link_a, link_b);
  if cnt <> 0 then
    raise exception 'TEST FAILED: Volunteer read % audit rows (expected 0)', cnt;
  end if;

  -- 6. Admin access works: reads all mappings, reads audit history, and approves link_a
  perform set_config('request.jwt.claim.sub', adm_id::text, true);

  select count(*) into cnt from public.profile_volunteer_links where id in (link_a, link_b);
  if cnt <> 2 then
    raise exception 'TEST FAILED: Admin expected 2 mapping rows, saw %', cnt;
  end if;

  select count(*) into cnt from public.volunteer_link_audit where link_id in (link_a, link_b);
  if cnt < 2 then
    raise exception 'TEST FAILED: Admin expected >= 2 audit rows, saw %', cnt;
  end if;

  if jsonb_array_length(public.admin_volunteer_link_requests()) < 2 then
    raise exception 'TEST FAILED: admin_volunteer_link_requests returned fewer than 2 rows';
  end if;

  -- Approve link_a -> reachable count must increase by 1
  perform public.admin_review_volunteer_link(link_a, true, 1, true, 'Verified in RLS test');
  aud_after := public.admin_audience(ev_id);
  r_after   := ((aud_after -> 'audienceTiers' -> 0) ->> 'reachable')::int;
  if r_after <> r_before + 1 then
    raise exception 'TEST FAILED: expected reachable to increase from % to %, got %', r_before, r_before + 1, r_after;
  end if;

  -- 7. Revoke link_a -> reachable count must decrease back to r_before
  perform public.admin_revoke_volunteer_link(link_a, 'Revoked in RLS reachability test', 2);
  aud_revoked := public.admin_audience(ev_id);
  r_revoked   := ((aud_revoked -> 'audienceTiers' -> 0) ->> 'reachable')::int;
  if r_revoked <> r_before then
    raise exception 'TEST FAILED: expected reachable to decrease back to %, got %', r_before, r_revoked;
  end if;

  execute 'reset role';
  raise notice 'ALL RLS, AUTHORIZATION, AND REACHABILITY TESTS PASSED (Tier1 total=%, reachable: % -> % -> %)',
    t1_total, r_before, r_after, r_revoked;
end $$;

rollback;
