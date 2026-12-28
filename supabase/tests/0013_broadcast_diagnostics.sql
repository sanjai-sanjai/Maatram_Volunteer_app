-- Maatram Volunteer Quest · Isolated SQL Diagnostics for admin_send_broadcast
-- Run ONLY in the isolated test project (sxmgpbapzmxisbrazxhx) inside a rollback transaction.
-- Measures per-stage execution timings and EXPLAIN ANALYZE plans.

begin;

do $$
declare
  t_start timestamptz;
  t_step  timestamptz;
  eid     text := 'diag-ev-' || substr(md5(random()::text), 1, 6);
  v_ok    boolean;
  cnt     int;
begin
  if (select count(*) from public.registrations) > 100
     or (select count(*) from public.profiles) > 30 then
    raise exception 'REFUSING TO RUN: production-scale data detected.';
  end if;

  insert into public.volunteers (maatram_id, full_name, volunteer_type, native_location, is_available)
  select
    upper('SYNTH-DIAG-' || lpad(g::text, 4, '0')),
    'Diag ' || g::text,
    'Student',
    case when g <= 1139 then 'Coimbatore' else 'Chennai' end,
    g <= 1139
  from generate_series(1, 4500) g
  on conflict do nothing;

  insert into public.events (id, name, category, description, location, target_city, starts_at, ends_at, capacity)
  values (eid, 'Diag Event', 'School Visits', 'Test', 'Coimbatore', 'Coimbatore', now() + interval '1 day', now() + interval '2 days', 50);

  t_start := clock_timestamp();
  v_ok := private.is_valid_volunteer_city('Coimbatore');
  t_step := clock_timestamp();
  raise notice 'Stage 1 is_valid_volunteer_city: % ms (ok=%)', round(extract(epoch from (t_step - t_start)) * 1000.0, 2), v_ok;

  t_start := clock_timestamp();
  select count(*) into cnt from private.volunteer_tiers(eid) where tier = 1;
  t_step := clock_timestamp();
  raise notice 'Stage 2 volunteer_tiers(eid): % ms (tier1=%)', round(extract(epoch from (t_step - t_start)) * 1000.0, 2), cnt;
end $$;

rollback;
