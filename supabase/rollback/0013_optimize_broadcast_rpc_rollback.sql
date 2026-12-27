-- Maatram Volunteer Quest · Rollback for 0013_optimize_broadcast_rpc.sql
-- Restores prior private.volunteer_tiers (0008) and public.admin_send_broadcast (0010).

begin;

drop index if exists public.bd_event_profile_mid_idx;
drop index if exists public.pvl_approved_mid_idx;
drop index if exists public.volunteers_norm_mid_idx;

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

create or replace function public.admin_send_broadcast(
  event_id text,
  tier     int
) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare
  adm               uuid := private.require_admin();
  e                 public.events;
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

  perform pg_advisory_xact_lock(
    hashtextextended('broadcast:' || coalesce(event_id, ''), 0)
  );

  select * into e from public.events v where v.id = event_id for update;
  if not found or e.cancelled or e.ends_at <= now() then
    perform private.fail('This event is over or no longer available.');
  end if;

  if e.target_city is null or trim(e.target_city) = '' or not private.is_valid_volunteer_city(e.target_city) then
    perform private.fail('Set a valid targeting city for this event before sending announcements.');
  end if;

  if exists (
    select 1 from public.broadcasts b
    where b.event_id = event_id
      and coalesce(b.test, false) = false
      and b.eligible is null
  ) then
    perform private.fail('A legacy pre-0010 broadcast already exists for this event. Historical recipients cannot be verified for deduplication.');
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'maatram_id', r.maatram_id,
    'profile_id', r.profile_id
  ) order by r.maatram_id, r.profile_id), '[]'::jsonb)
  into frozen_cands
  from private.tier_verified_recipients(event_id, tier) r;

  for cand in
    select x.maatram_id, x.profile_id
    from jsonb_to_recordset(frozen_cands) as x(maatram_id text, profile_id uuid)
    order by x.maatram_id, x.profile_id
  loop
    perform private.lock_volunteer_claim(cand.maatram_id, cand.profile_id);
  end loop;

  select coalesce(jsonb_agg(jsonb_build_object(
    'maatram_id', x.maatram_id,
    'profile_id', x.profile_id
  ) order by x.maatram_id, x.profile_id), '[]'::jsonb)
  into frozen_cands
  from jsonb_to_recordset(frozen_cands) as x(maatram_id text, profile_id uuid)
  where exists (
    select 1
    from private.tier_verified_recipients(event_id, tier) r
    where r.maatram_id = x.maatram_id
      and r.profile_id = x.profile_id
  );

  select count(*) into eligible_count
  from private.volunteer_tiers(event_id) vt
  where vt.tier = tier;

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

revoke all on function private.volunteer_tiers(text) from public, anon, authenticated;
revoke all on function public.admin_send_broadcast(text, int) from public, anon, authenticated;
grant execute on function public.admin_send_broadcast(text, int) to authenticated, service_role;

notify pgrst, 'reload schema';

commit;
