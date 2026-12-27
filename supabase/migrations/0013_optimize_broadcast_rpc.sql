-- Maatram Volunteer Quest · Part 12 (0013): Optimize admin_send_broadcast & volunteer_tiers.
-- PREPARED FOR MANUAL REVIEW — do NOT execute on production without approval.
-- Root cause of 14,182 ms timeout:
--   private.is_valid_volunteer_city() called SECURITY DEFINER SET search_path=''
--   function private.city_key() up to 18,000+ times per scan (cannot be inlined by PG),
--   and was invoked redundantly in both admin_send_broadcast and private.volunteer_tiers.
-- Fixes:
--   1. Rewrite private.is_valid_volunteer_city() using a single alias_map CTE without
--      per-row SECURITY DEFINER private.city_key() calls.
--   2. Rewrite private.volunteer_tiers(eid) with a single materialized eligible pass +
--      alias_map CTE (zero per-row SECURITY DEFINER calls).
--   3. Materialize vt_tier once in admin_send_broadcast (avoiding double evaluation) and
--      revalidate only locked candidates via indexed lookups.
--   4. Add functional/partial indexes on volunteers, profile_volunteer_links, broadcast_deliveries.

begin;

-- =====================================================================
-- 1. Performance indexes
-- =====================================================================

create index if not exists volunteers_norm_mid_idx
  on public.volunteers (upper(trim(maatram_id)))
  where nullif(trim(maatram_id), '') is not null;

create index if not exists pvl_approved_mid_idx
  on public.profile_volunteer_links (volunteer_maatram_id, profile_id)
  where status = 'approved';

create index if not exists bd_event_profile_mid_idx
  on public.broadcast_deliveries (event_id, profile_id, volunteer_maatram_id);

-- =====================================================================
-- 2. Set-based private.is_valid_volunteer_city(city) (zero per-row UDF calls)
-- =====================================================================

create or replace function private.is_valid_volunteer_city(city text) returns boolean
language sql stable security definer set search_path = '' as $$
  with target as (
    select private.city_key(city) as k
  ),
  alias_map as (
    select distinct on (k) k, ckey
    from (
      select ca.alias as k, lower(ca.canonical_city) as ckey, 1 as prio
      from public.city_aliases ca
      union all
      select lower(ca.canonical_city) as k, lower(ca.canonical_city) as ckey, 2 as prio
      from public.city_aliases ca
    ) m
    order by k, prio
  ),
  matching_raw as (
    select t.k as target_k
    from target t
    where t.k is not null and t.k <> ''
  ),
  accepted_keys as (
    select m.target_k as raw_k from matching_raw m
    union
    select am.k as raw_k
    from matching_raw m
    join alias_map am on am.ckey = m.target_k
  )
  select exists (
    select 1
    from public.volunteers v
    join accepted_keys ak
      on lower(coalesce(nullif(regexp_replace(regexp_replace(trim(coalesce(v.native_location, '')), '[\s,.;:]+$', ''), '\s+', ' ', 'g'), ''), '')) = ak.raw_k
      or lower(coalesce(nullif(regexp_replace(regexp_replace(trim(coalesce(v.college_location, '')), '[\s,.;:]+$', ''), '\s+', ' ', 'g'), ''), '')) = ak.raw_k
  );
$$;

-- =====================================================================
-- 3. Single-pass city-alias-joined private.volunteer_tiers(eid)
-- =====================================================================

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
  with alias_map as (
    select distinct on (k) k, ckey
    from (
      select ca.alias as k, lower(ca.canonical_city) as ckey, 1 as prio
      from public.city_aliases ca
      union all
      select lower(ca.canonical_city) as k, lower(ca.canonical_city) as ckey, 2 as prio
      from public.city_aliases ca
    ) m
    order by k, prio
  ),
  raw_vols as (
    select
      upper(trim(v.maatram_id)) as mid,
      trim(v.volunteer_type) as vtype,
      coalesce(v.is_available, false) as avail,
      lower(coalesce(nullif(regexp_replace(regexp_replace(trim(coalesce(v.native_location, '')), '[\s,.;:]+$', ''), '\s+', ' ', 'g'), ''), '')) as raw_nkey,
      lower(coalesce(nullif(regexp_replace(regexp_replace(trim(coalesce(v.college_location, '')), '[\s,.;:]+$', ''), '\s+', ' ', 'g'), ''), '')) as raw_ckey
    from public.volunteers v
    where nullif(trim(v.maatram_id), '') is not null
      and lower(trim(coalesce(v.volunteer_type, ''))) in ('student', 'alumni', 'other volunteer')
  ),
  eligible as materialized (
    select
      rv.mid,
      rv.vtype,
      rv.avail,
      nullif(coalesce(an.ckey, rv.raw_nkey), '') as nkey,
      nullif(coalesce(ac.ckey, rv.raw_ckey), '') as ckey,
      (
        coalesce(nullif(coalesce(an.ckey, rv.raw_nkey), '') = target_key, false)
        or coalesce(nullif(coalesce(ac.ckey, rv.raw_ckey), '') = target_key, false)
      ) as matched,
      case
        when coalesce(nullif(coalesce(an.ckey, rv.raw_nkey), '') = target_key, false)
          or coalesce(nullif(coalesce(ac.ckey, rv.raw_ckey), '') = target_key, false)
        then case when rv.avail then 1 else 2 end
        else 3
      end as computed_tier
    from raw_vols rv
    left join alias_map an on an.k = rv.raw_nkey and rv.raw_nkey <> ''
    left join alias_map ac on ac.k = rv.raw_ckey and rv.raw_ckey <> ''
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
-- 4. Single-pass public.admin_send_broadcast(event_id, tier)
-- =====================================================================

create or replace function public.admin_send_broadcast(
  event_id text,
  tier     int
) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare
  adm               uuid := private.require_admin();
  e                 public.events;
  target_key        text;
  bid               bigint;
  eligible_count    int := 0;
  reachable_count   int := 0;
  delivered_count   int := 0;
  notif_count       int := 0;
  already_delivered int := 0;
  undelivered_count int := 0;
  msg_text          text;
  msg_link          text;
  frozen_cands      jsonb := '[]'::jsonb;
  sent_notifs       jsonb := '[]'::jsonb;
  cand              record;
begin
  if tier is null or tier not between 1 and 3 then
    perform private.fail('Select Tier 1, Tier 2, or Tier 3.');
  end if;

  -- Serialize concurrent broadcasts for the same event (across all tiers).
  perform pg_advisory_xact_lock(
    hashtextextended('broadcast:' || coalesce(event_id, ''), 0)
  );

  select * into e from public.events v where v.id = event_id for update;
  if not found or e.cancelled or e.ends_at <= now() then
    perform private.fail('This event is over or no longer available.');
  end if;

  target_key := private.city_key(e.target_city);
  if e.target_city is null or trim(e.target_city) = ''
     or target_key is null or target_key = ''
     or not private.is_valid_volunteer_city(e.target_city) then
    perform private.fail('Set a valid targeting city for this event before sending announcements.');
  end if;

  -- Block ambiguous resends across the ENTIRE event when a pre-0010 production broadcast exists.
  if exists (
    select 1 from public.broadcasts b
    where b.event_id = event_id
      and coalesce(b.test, false) = false
      and b.eligible is null
  ) then
    perform private.fail('A legacy pre-0010 broadcast already exists for this event. Historical recipients cannot be verified for deduplication.');
  end if;

  -- 1. Single materialized pass over private.volunteer_tiers: compute eligible_count
  --    AND freeze verified candidate recipients for the selected tier.
  with vt_tier as materialized (
    select vt.maatram_id, vt.has_conflict
    from private.volunteer_tiers(event_id) vt
    where vt.tier = tier
  )
  select
    (select count(*)::int from vt_tier),
    coalesce((
      select jsonb_agg(jsonb_build_object(
        'maatram_id', vt_tier.maatram_id,
        'profile_id', pvl.profile_id
      ) order by vt_tier.maatram_id, pvl.profile_id)
      from vt_tier
      join public.profile_volunteer_links pvl
        on pvl.volunteer_maatram_id = vt_tier.maatram_id
       and pvl.status = 'approved'
      join public.profiles p
        on p.id = pvl.profile_id
       and p.role = 'volunteer'
       and p.verification = 'approved'
      where not vt_tier.has_conflict
    ), '[]'::jsonb)
  into eligible_count, frozen_cands;

  -- 2. Lock only frozen candidates in deterministic order (matching 0009 lock_volunteer_claim).
  for cand in
    select x.maatram_id, x.profile_id
    from jsonb_to_recordset(frozen_cands) as x(maatram_id text, profile_id uuid)
    order by x.maatram_id, x.profile_id
  loop
    perform private.lock_volunteer_claim(cand.maatram_id, cand.profile_id);
  end loop;

  -- 3. Revalidate ONLY locked candidates via indexed lookups on:
  --    - approved profile_volunteer_links + approved volunteer profile
  --    - current roster existence + eligible volunteer_type (via volunteers_norm_mid_idx)
  --    - zero normalized Maatram ID conflicts
  --    - current location/availability still matching the selected tier
  with locked_cands as (
    select x.maatram_id, x.profile_id
    from jsonb_to_recordset(frozen_cands) as x(maatram_id text, profile_id uuid)
  ),
  cand_roster as (
    select
      lc.maatram_id,
      lc.profile_id,
      trim(v.volunteer_type) as vtype,
      coalesce(v.is_available, false) as avail,
      private.city_key(v.native_location) as nkey,
      private.city_key(v.college_location) as ckey,
      private.classify_volunteer_tier(
        v.native_location,
        v.college_location,
        v.is_available,
        target_key
      ) as computed_tier
    from locked_cands lc
    join public.profile_volunteer_links pvl
      on pvl.volunteer_maatram_id = lc.maatram_id
     and pvl.profile_id = lc.profile_id
     and pvl.status = 'approved'
    join public.profiles p
      on p.id = pvl.profile_id
     and p.role = 'volunteer'
     and p.verification = 'approved'
    join public.volunteers v
      on upper(trim(v.maatram_id)) = lc.maatram_id
    where lower(trim(coalesce(v.volunteer_type, ''))) in ('student', 'alumni', 'other volunteer')
  ),
  valid_cands as (
    select cr.maatram_id, cr.profile_id
    from cand_roster cr
    group by cr.maatram_id, cr.profile_id
    having count(*) >= 1
       and count(distinct coalesce(cr.nkey, '')) <= 1
       and count(distinct coalesce(cr.ckey, '')) <= 1
       and count(distinct cr.avail) <= 1
       and count(distinct lower(cr.vtype)) <= 1
       and max(cr.computed_tier) = tier
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'maatram_id', vc.maatram_id,
    'profile_id', vc.profile_id
  ) order by vc.maatram_id, vc.profile_id), '[]'::jsonb)
  into frozen_cands
  from valid_cands vc;

  select jsonb_array_length(frozen_cands) into reachable_count;

  select count(*) into already_delivered
  from jsonb_to_recordset(frozen_cands) as fc(maatram_id text, profile_id uuid)
  where exists (
    select 1 from public.broadcast_deliveries bd
    where bd.event_id = event_id
      and (bd.profile_id = fc.profile_id or bd.volunteer_maatram_id = fc.maatram_id)
  );

  insert into public.broadcasts (
    event_id, tier, matched, delivered, test, eligible, reachable, undelivered, sent_by
  )
  values (event_id, tier, eligible_count, 0, false, eligible_count, reachable_count, eligible_count, adm)
  returning id into bid;

  msg_text := 'New opportunity: ' || e.name || ' in ' || split_part(e.location, ',', 1) ||
              ' on ' || private.ist(e.starts_at, 'Mon DD');
  msg_link := '/opportunities/' || e.id;

  -- 4. Sequential atomic writes within this transaction:
  insert into public.broadcast_deliveries (
    broadcast_id, event_id, tier, profile_id, volunteer_maatram_id
  )
  select bid, event_id, tier, fc.profile_id, fc.maatram_id
  from jsonb_to_recordset(frozen_cands) as fc(maatram_id text, profile_id uuid)
  where not exists (
    select 1 from public.broadcast_deliveries bd
    where bd.event_id = event_id
      and (bd.profile_id = fc.profile_id or bd.volunteer_maatram_id = fc.maatram_id)
  )
  on conflict do nothing;

  with ins as (
    insert into public.notifications (user_id, text, link, event_id, tier)
    select bd.profile_id, msg_text, msg_link, event_id, tier
    from public.broadcast_deliveries bd
    where bd.broadcast_id = bid
      and bd.notification_id is null
    returning id, user_id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'notification_id', ins.id,
    'user_id', ins.user_id
  )), '[]'::jsonb)
  into sent_notifs
  from ins;

  select jsonb_array_length(sent_notifs) into notif_count;

  update public.broadcast_deliveries bd
     set notification_id = sn.notification_id
  from jsonb_to_recordset(sent_notifs) as sn(notification_id bigint, user_id uuid)
  where bd.broadcast_id = bid
    and bd.profile_id = sn.user_id
    and bd.notification_id is null;

  select count(*) into delivered_count
  from public.broadcast_deliveries bd
  where bd.broadcast_id = bid
    and bd.notification_id is not null;

  if delivered_count <> notif_count
     or exists (
       select 1 from public.broadcast_deliveries bd
       where bd.broadcast_id = bid and bd.notification_id is null
     ) then
    perform private.fail('Notification ledger synchronization failed.');
  end if;

  undelivered_count := greatest(eligible_count - (delivered_count + already_delivered), 0);

  update public.broadcasts b
     set delivered = delivered_count,
         undelivered = undelivered_count
   where b.id = bid;

  return jsonb_build_object(
    'matched', eligible_count,
    'eligible', eligible_count,
    'reachable', reachable_count,
    'delivered', delivered_count,
    'alreadyDelivered', already_delivered,
    'undelivered', undelivered_count,
    'tier', tier,
    'eventId', event_id
  );
end $$;

-- =====================================================================
-- 5. Preserve exact permissions
-- =====================================================================

revoke all on function private.is_valid_volunteer_city(text), private.volunteer_tiers(text)
  from public, anon, authenticated;
revoke all on function public.admin_send_broadcast(text, int) from public, anon, authenticated;
grant execute on function public.admin_send_broadcast(text, int) to authenticated, service_role;

notify pgrst, 'reload schema';

commit;
