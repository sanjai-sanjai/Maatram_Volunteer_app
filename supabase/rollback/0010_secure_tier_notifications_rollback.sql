-- Maatram Volunteer Quest · Rollback for 0010_secure_tier_notifications.sql
-- Preserves public.broadcasts, public.notifications, and public.broadcast_deliveries history.
--
-- SAFETY GUARD: Restoring legacy private.audience / public.admin_send_broadcast does NOT
-- automatically re-enable insecure legacy broadcast delivery for authenticated users.
-- Execute privilege on public.admin_send_broadcast is intentionally REVOKED on rollback
-- so legacy profiles.student_id delivery cannot resume without explicit admin approval.

begin;

drop function if exists public.admin_broadcast_capabilities();
drop function if exists private.tier_verified_recipients(text, int);

create or replace function private.audience(eid text) returns table (maatram_id text, profile_id uuid, tier int)
language sql stable set search_path = '' as $$
  with e as (select *, split_part(location, ',', 1) as city from public.events where id = eid),
  pool as (
    select s.maatram_id, p.id as profile_id, s.location, s.hours, s.activities
      from public.students s left join public.profiles p on p.student_id = s.maatram_id
    union all
    select null, p.id, p.location, 0, '{}' from public.profiles p
      where p.student_id is null and p.role = 'volunteer' and p.verification = 'approved' and p.available)
  select pool.maatram_id, pool.profile_id, case
      when position(lower(pool.location) in lower(e.location)) > 0 and pool.location <> '' and pool.hours > 0 then 1
      when (position(lower(pool.location) in lower(e.location)) > 0 and pool.location <> '')
        or (e.category = 'Environment' and pool.activities && array['Tree Plantation', 'Beach Clean-up'])
        or (e.category in ('School Visits', 'Mock Interviews') and pool.activities && array['Tutoring', 'Mentoring Juniors', 'Career Guidance Session'])
        or (e.category in ('Community Service', 'Event Support', 'Physical Verification') and pool.activities && array['Food Distribution', 'Health Camp Support', 'Blood Donation Drive']) then 2
      else 3 end
  from pool, e;
$$;

create or replace function public.admin_send_broadcast(event_id text, tier int) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_admin(); e public.events; m int; d int;
begin
  select * into e from public.events v where v.id = event_id;
  if not found or e.cancelled or e.ends_at <= now() then perform private.fail('This event is over or no longer available.'); end if;
  select count(*) into m from private.audience(event_id) a where a.tier = tier;
  insert into public.notifications (user_id, text, link)
    select a.profile_id, 'New opportunity: ' || e.name || ' in ' || split_part(e.location, ',', 1) || ' on ' || private.ist(e.starts_at, 'Mon DD'),
      '/opportunities/' || e.id
    from private.audience(event_id) a join public.profiles p on p.id = a.profile_id and p.available
    where a.tier = tier;
  get diagnostics d = row_count;
  insert into public.broadcasts (event_id, tier, matched, delivered, sent_by) values (event_id, tier, m, d, uid);
  return jsonb_build_object('matched', m, 'delivered', d);
end $$;

revoke all on function private.audience(text) from public, anon, authenticated;
-- Keep legacy admin_send_broadcast disabled after rollback until explicitly approved:
revoke all on function public.admin_send_broadcast(text, int) from public, anon, authenticated;

notify pgrst, 'reload schema';

commit;
