-- Maatram Volunteer Quest · dynamic tier calculation from public.volunteers.
-- PREPARED FOR REVIEW — do NOT execute on the live database without owner approval.
-- Safe to run multiple times (idempotent). Run after 0007_event_targeting_city.sql.
--
-- Tier rules (using events.target_city + normalized volunteers.native_location / college_location):
--   Tier 1: (native_location OR college_location matches target_city) AND is_available = true
--   Tier 2: (native_location OR college_location matches target_city) AND is_available = false
--   Tier 3: neither native_location nor college_location matches target_city (any availability)
--
-- Guarantees:
--   - Preserves existing private.audience and public.admin_send_broadcast unchanged until Part 7.
--   - Calculates tier counts directly from deduplicated public.volunteers without join inflation.
--   - Includes only Student, Alumni, and Other Volunteer (excludes Admin and all other types).
--   - Handles NULL native_location / college_location safely.
--   - Deterministically deduplicates duplicate Maatram IDs and reports conflicting duplicates.
--   - Separates total eligible volunteers (count) from verified reachable accounts (reachable).
--   - Does NOT require profiles.available for Tier 2 (or Tier 1/3) reachability.
--   - Rejects missing, cancelled, or invalid targeting cities safely.

begin;

-- =====================================================================
-- 1. Reusable server-side tier classification helpers
-- =====================================================================

create or replace function private.classify_volunteer_tier(
  native_loc  text,
  college_loc text,
  available   boolean,
  target_key  text
) returns int
language sql stable set search_path = '' as $$
  select case
    when target_key is null or target_key = '' then null
    when coalesce(private.city_key(native_loc) = target_key, false)
      or coalesce(private.city_key(college_loc) = target_key, false) then
      case when coalesce(available, false) then 1 else 2 end
    else 3
  end;
$$;

create or replace function private.volunteer_tiers(eid text)
returns table (
  maatram_id       text,
  volunteer_type   text,
  is_available     boolean,
  matched_location boolean,
  tier             int,
  has_conflict     boolean
)
language plpgsql stable security definer set search_path = '' as $$
declare
  tc         text;
  target_key text;
begin
  select e.target_city into tc
  from public.events e
  where e.id = eid and not e.cancelled;

  if not found then
    perform private.fail('This event is no longer available.');
  end if;

  target_key := private.city_key(tc);
  if target_key is null or target_key = '' or not private.is_valid_volunteer_city(tc) then
    perform private.fail('Set a valid targeting city for this event before calculating tiers.');
  end if;

  return query
  with eligible as (
    select
      upper(trim(v.maatram_id)) as mid,
      trim(v.volunteer_type) as vtype,
      coalesce(v.is_available, false) as avail,
      private.city_key(v.native_location) as nkey,
      private.city_key(v.college_location) as ckey,
      (
        coalesce(private.city_key(v.native_location) = target_key, false)
        or coalesce(private.city_key(v.college_location) = target_key, false)
      ) as matched,
      private.classify_volunteer_tier(
        v.native_location,
        v.college_location,
        v.is_available,
        target_key
      ) as computed_tier
    from public.volunteers v
    where nullif(trim(v.maatram_id), '') is not null
      and lower(trim(coalesce(v.volunteer_type, ''))) in ('student', 'alumni', 'other volunteer')
  ),
  conflicts as (
    select
      e.mid,
      (
        count(*) > 1 and (
          count(distinct coalesce(e.nkey, '')) > 1
          or count(distinct coalesce(e.ckey, '')) > 1
          or count(distinct e.avail) > 1
          or count(distinct lower(e.vtype)) > 1
        )
      ) as conflicted
    from eligible e
    group by e.mid
  ),
  dedup as (
    select distinct on (e.mid)
      e.mid,
      e.vtype,
      e.avail,
      e.matched,
      e.computed_tier
    from eligible e
    order by
      e.mid,
      e.avail desc,
      e.matched desc,
      e.nkey nulls last,
      e.ckey nulls last,
      lower(e.vtype)
  )
  select
    d.mid,
    d.vtype,
    d.avail,
    d.matched,
    d.computed_tier,
    coalesce(c.conflicted, false) as has_conflict
  from dedup d
  join conflicts c on c.mid = d.mid;
end $$;

-- =====================================================================
-- 2. Admin audience preview RPC (isolated from profile/student joins)
-- =====================================================================

create or replace function public.admin_audience(event_id text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_variable
begin
  perform private.require_admin();

  return (
    with roster as (
      select
        vt.maatram_id,
        vt.is_available,
        vt.matched_location,
        vt.tier,
        vt.has_conflict
      from private.volunteer_tiers(event_id) vt
    ),
    verified_accounts as (
      select distinct upper(trim(p.student_id)) as maatram_id
      from public.profiles p
      where p.student_id is not null
        and p.role = 'volunteer'
        and p.verification = 'approved'
    ),
    experienced as (
      select distinct upper(trim(s.maatram_id)) as maatram_id
      from public.students s
      where coalesce(s.hours, 0) > 0
    ),
    summary as (
      select
        r.tier,
        count(*) as total_count,
        count(*) filter (where va.maatram_id is not null) as reachable_count
      from roster r
      left join verified_accounts va on va.maatram_id = r.maatram_id
      group by r.tier
    ),
    insights as (
      select
        count(*) as total,
        count(*) filter (where r.matched_location) as loc_matches,
        count(*) filter (where ex.maatram_id is not null) as exp_matches,
        count(*) filter (where r.is_available) as avail_matches,
        count(*) filter (where r.tier < 3) as rel_matches,
        count(*) filter (where r.has_conflict) as conflict_count
      from roster r
      left join experienced ex on ex.maatram_id = r.maatram_id
    )
    select jsonb_build_object(
      'audienceTiers', jsonb_build_array(
        jsonb_build_object(
          'tier', 1,
          'count', coalesce((select s.total_count from summary s where s.tier = 1), 0),
          'reachable', coalesce((select s.reachable_count from summary s where s.tier = 1), 0),
          'label', 'Best match – in targeting city and available.'
        ),
        jsonb_build_object(
          'tier', 2,
          'count', coalesce((select s.total_count from summary s where s.tier = 2), 0),
          'reachable', coalesce((select s.reachable_count from summary s where s.tier = 2), 0),
          'label', 'Good match – in targeting city (currently unavailable).'
        ),
        jsonb_build_object(
          'tier', 3,
          'count', coalesce((select s.total_count from summary s where s.tier = 3), 0),
          'reachable', coalesce((select s.reachable_count from summary s where s.tier = 3), 0),
          'label', 'Wider reach – other locations.'
        )
      ),
      'conflicts', i.conflict_count,
      'matchingInsights', jsonb_build_object(
        'location', coalesce(round(100.0 * i.loc_matches / nullif(i.total, 0)), 0),
        'experience', coalesce(round(100.0 * i.exp_matches / nullif(i.total, 0)), 0),
        'availability', coalesce(round(100.0 * i.avail_matches / nullif(i.total, 0)), 0),
        'relevance', coalesce(round(100.0 * i.rel_matches / nullif(i.total, 0)), 0)
      )
    )
    from insights i
  );
end $$;

-- =====================================================================
-- 3. Permissions (preserve existing privileges; private.audience &
--    public.admin_send_broadcast remain untouched until Part 7)
-- =====================================================================

revoke all on function private.classify_volunteer_tier(text, text, boolean, text),
  private.volunteer_tiers(text)
  from public, anon, authenticated;

revoke all on function public.admin_audience(text)
  from public, anon, authenticated;
grant execute on function public.admin_audience(text)
  to authenticated;

notify pgrst, 'reload schema';

commit;
