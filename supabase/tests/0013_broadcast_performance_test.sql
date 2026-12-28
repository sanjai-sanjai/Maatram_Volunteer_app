-- Maatram Volunteer Quest · Part 12 (0013) Broadcast Performance & Correctness Test
-- Run ONLY in the isolated test project (sxmgpbapzmxisbrazxhx) inside a rollback transaction.
-- Verifies admin_send_broadcast against 4,500 synthetic volunteers, city normalization parity,
-- roster/tier/conflict revalidation, mapping revocation, and duplicate prevention.

begin;

do $$
declare
  u_adm       uuid := gen_random_uuid();
  u_v1        uuid := gen_random_uuid();
  u_v2        uuid := gen_random_uuid();
  u_rev       uuid := gen_random_uuid();
  eid         text := 'synth-perf-ev-' || substr(md5(random()::text), 1, 6);
  mid_v1      text := upper('SYNTH-PERF-0001');
  mid_v2      text := upper('SYNTH-PERF-0002');
  mid_rev     text := upper('SYNTH-PERF-0003');
  link_rev    bigint;
  t0          timestamptz;
  t1          timestamptz;
  elapsed_ms  numeric;
  res1        jsonb;
  res2        jsonb;
  res3        jsonb;
  mismatch    int;
begin
  -- Guard against accidental execution on production (dvvqjmexpxpmpvoijidn)
  if (select count(*) from public.registrations) > 100
     or (select count(*) from public.profiles) > 30 then
    raise exception 'REFUSING TO RUN: production-scale data detected. Run ONLY on isolated test project sxmgpbapzmxisbrazxhx.';
  end if;

  -- 1. Seed 4,500 synthetic volunteers + approved linked recipients
  insert into auth.users (id, email, email_confirmed_at) values
    (u_adm, 'perf_adm@example.com', now()),
    (u_v1,  'perf_v1@example.com',  now()),
    (u_v2,  'perf_v2@example.com',  now()),
    (u_rev, 'perf_rev@example.com', now());

  update public.profiles set role = 'admin',     verification = 'approved', full_name = 'Perf Adm' where id = u_adm;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Perf V1'  where id = u_v1;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Perf V2'  where id = u_v2;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Perf Rev' where id = u_rev;

  insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available)
  select
    upper('SYNTH-PERF-' || lpad(g::text, 4, '0')),
    'Synth Perf ' || g::text,
    'Student',
    case
      when g = 1 then 'CBE,' -- alias + trailing punctuation parity test
      when g <= 1139 then 'Coimbatore'
      when g <= 2057 then 'Coimbatore'
      else 'Chennai'
    end,
    case when g <= 1139 then true when g <= 2057 then false else true end
  from generate_series(1, 4500) g
  on conflict do nothing;

  insert into storage.objects (bucket_id, name) values
    ('verification', u_v1::text || '/p.pdf'),
    ('verification', u_v2::text || '/p.pdf'),
    ('verification', u_rev::text || '/p.pdf');

  insert into public.events (
    id, name, category, description, location, target_city, starts_at, ends_at, capacity
  ) values (
    eid, 'Perf Test Drive', 'School Visits', 'Test', 'Coimbatore', 'Coimbatore',
    now() + interval '1 day', now() + interval '1 day 3 hours', 50
  );

  -- Verify optimized volunteer_tiers matches private.city_key / classify_volunteer_tier on alias+punctuation
  if not exists (
    select 1
    from private.volunteer_tiers(eid) vt
    where vt.maatram_id = mid_v1
      and vt.tier = 1
      and vt.matched_location
  ) then
    raise exception 'TEST FAILED: expected % in Tier 1 with matched_location = true for CBE,', mid_v1;
  end if;

  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  perform set_config('request.jwt.claim.sub', u_v1::text, true);
  perform public.request_volunteer_link(mid_v1, u_v1::text || '/p.pdf');

  perform set_config('request.jwt.claim.sub', u_v2::text, true);
  perform public.request_volunteer_link(mid_v2, u_v2::text || '/p.pdf');

  perform set_config('request.jwt.claim.sub', u_rev::text, true);
  select (public.request_volunteer_link(mid_rev, u_rev::text || '/p.pdf') ->> 'id')::bigint into link_rev;

  perform set_config('request.jwt.claim.sub', u_adm::text, true);
  perform public.admin_review_volunteer_link(
    (select id from public.profile_volunteer_links where profile_id = u_v1),
    true, 1, true, 'ok'
  );
  perform public.admin_review_volunteer_link(
    (select id from public.profile_volunteer_links where profile_id = u_v2),
    true, 1, true, 'ok'
  );
  perform public.admin_review_volunteer_link(link_rev, true, 1, true, 'ok');

  -- Revoke u_rev and move u_v2 out of Tier 1 before broadcast to verify exclusion
  perform public.admin_revoke_volunteer_link(link_rev, 'revoked', 2);
  reset role;
  update public.volunteers set is_available = false where upper(trim(maatram_id)) = mid_v2;
  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', u_adm::text, true);

  -- 2. Benchmark Tier 1 broadcast across 4,500+ volunteers
  t0 := clock_timestamp();
  res1 := public.admin_send_broadcast(eid, 1);
  t1 := clock_timestamp();
  elapsed_ms := extract(epoch from (t1 - t0)) * 1000.0;

  if elapsed_ms > 2000 then
    raise exception 'TEST FAILED: admin_send_broadcast took too long (% ms)', round(elapsed_ms, 1);
  end if;

  if coalesce((res1 ->> 'delivered')::int, -1) < 1 then
    raise exception 'TEST FAILED: expected >= 1 delivered in Tier 1, got %', res1;
  end if;

  -- Confirm revoked u_rev and tier-changed u_v2 did NOT receive Tier 1 delivery
  reset role;
  if exists (
    select 1 from public.broadcast_deliveries
    where event_id = eid and profile_id in (u_rev, u_v2)
  ) then
    raise exception 'TEST FAILED: revoked or tier-changed volunteer received Tier 1 delivery';
  end if;

  execute 'set local role authenticated';
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', u_adm::text, true);

  -- 3. Duplicate prevention on immediate repeat broadcast
  res2 := public.admin_send_broadcast(eid, 1);
  if coalesce((res2 ->> 'delivered')::int, -1) <> 0 then
    raise exception 'TEST FAILED: duplicate broadcast delivered % rows (%)', res2 ->> 'delivered', res2;
  end if;

  -- 4. Tier 2 delivers to u_v2 (now unavailable in Coimbatore)
  res3 := public.admin_send_broadcast(eid, 2);
  if coalesce((res3 ->> 'eligible')::int, 0) < 918
     or coalesce((res3 ->> 'delivered')::int, 0) < 1 then
    raise exception 'TEST FAILED: Tier 2 delivery unexpected (%)', res3;
  end if;

  raise notice 'PART 12 PERFORMANCE TEST PASSED in % ms (res1=%, res2=%, res3=%)', round(elapsed_ms, 1), res1, res2, res3;
end $$;

rollback;
