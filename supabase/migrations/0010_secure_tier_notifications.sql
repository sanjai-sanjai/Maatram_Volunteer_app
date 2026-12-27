-- Maatram Volunteer Quest · Part 7: Secure Tier-Based Notification Delivery.
-- PREPARED FOR MANUAL REVIEW — do NOT execute on live Supabase without approval.
-- Run after 0009_secure_volunteer_mapping.sql.
--
-- What this adds:
--   1. Production schema alignment: ensures notifications.(event_id, tier) and
--      broadcasts.(test, eligible, reachable, undelivered) exist while preserving history.
--   2. public.broadcast_deliveries — unique per-(event_id, profile_id) and (event_id, maatram_id)
--      delivery ledger reserved atomically BEFORE inserting notifications (prevents duplicates
--      across repeated clicks, cross-tier sends, and concurrent requests).
--   3. Historical announcement transition strategy:
--      Historical pre-0010 broadcasts (public.broadcasts rows where eligible IS NULL and test = false)
--      did not record per-recipient ledger entries and are NOT backfilled into broadcast_deliveries.
--      Existing history is preserved untouched; ambiguous resends to an (event_id, tier) with a
--      pre-0010 production broadcast are blocked safely rather than risking duplicate notifications.
--   3. private.tier_verified_recipients(eid, tier) & updated private.audience(eid) — uses ONLY
--      private.volunteer_tiers + approved profile_volunteer_links (never profiles.student_id).
--   4. Coordinated locking with 0009 (private.lock_volunteer_claim) + post-lock re-verification
--      so concurrent mapping revocations cannot race with broadcast delivery.
--   5. public.admin_broadcast_capabilities() & secure public.admin_send_broadcast(event_id, tier).

begin;

-- =====================================================================
-- 1. Production-compatible columns & atomic delivery ledger
-- =====================================================================

alter table public.notifications
  add column if not exists event_id text,
  add column if not exists tier     int;

alter table public.broadcasts
  add column if not exists test        boolean not null default false,
  add column if not exists eligible    int,
  add column if not exists reachable   int,
  add column if not exists undelivered int;

create table if not exists public.broadcast_deliveries (
  id                   bigint generated always as identity primary key,
  broadcast_id         bigint references public.broadcasts (id) on delete cascade,
  event_id             text not null references public.events (id) on delete cascade,
  tier                 int not null check (tier between 1 and 3),
  profile_id           uuid not null references public.profiles (id) on delete cascade,
  volunteer_maatram_id text not null,
  notification_id      bigint references public.notifications (id) on delete set null,
  delivered_at         timestamptz not null default now(),
  unique (event_id, profile_id),
  unique (event_id, volunteer_maatram_id)
);

create index if not exists bd_broadcast_idx on public.broadcast_deliveries (broadcast_id);
create index if not exists bd_event_tier_idx on public.broadcast_deliveries (event_id, tier);

alter table public.broadcast_deliveries enable row level security;
revoke all on public.broadcast_deliveries from public, anon, authenticated;
grant select on public.broadcast_deliveries to authenticated;

drop policy if exists "admins read broadcast deliveries" on public.broadcast_deliveries;
create policy "admins read broadcast deliveries" on public.broadcast_deliveries
  for select to authenticated
  using ((select private.is_admin()));

-- =====================================================================
-- 2. Secure tier recipient helper & replacement of legacy private.audience
-- =====================================================================

create or replace function private.tier_verified_recipients(
  eid         text,
  target_tier int
) returns table (
  maatram_id text,
  profile_id uuid,
  tier       int
)
language sql stable security definer set search_path = '' as $$
  select
    vt.maatram_id,
    pvl.profile_id,
    vt.tier
  from private.volunteer_tiers(eid) vt
  join public.profile_volunteer_links pvl
    on pvl.volunteer_maatram_id = vt.maatram_id
   and pvl.status = 'approved'
  join public.profiles p
    on p.id = pvl.profile_id
   and p.role = 'volunteer'
   and p.verification = 'approved'
  where vt.tier = target_tier
    and not vt.has_conflict;
$$;

create or replace function private.audience(eid text) returns table (
  maatram_id text,
  profile_id uuid,
  tier       int
)
language sql stable security definer set search_path = '' as $$
  select
    vt.maatram_id,
    pvl.profile_id,
    vt.tier
  from private.volunteer_tiers(eid) vt
  left join public.profile_volunteer_links pvl
    on pvl.volunteer_maatram_id = vt.maatram_id
   and pvl.status = 'approved'
   and not vt.has_conflict
  left join public.profiles p
    on p.id = pvl.profile_id
   and p.role = 'volunteer'
   and p.verification = 'approved'
  where pvl.profile_id is null or p.id is not null;
$$;

-- =====================================================================
-- 3. Capability check & atomic, lock-coordinated admin_send_broadcast
-- =====================================================================

create or replace function public.admin_broadcast_capabilities() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return jsonb_build_object(
    'secureTierBroadcast', true,
    'requiresApprovedLink', true
  );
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

  -- Serialize concurrent broadcasts for the same event (across all tiers).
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

  -- Block ambiguous resends across the ENTIRE event when a pre-0010 production broadcast exists.
  if exists (
    select 1 from public.broadcasts b
    where b.event_id = event_id
      and coalesce(b.test, false) = false
      and b.eligible is null
  ) then
    perform private.fail('A legacy pre-0010 broadcast already exists for this event. Historical recipients cannot be verified for deduplication.');
  end if;

  -- 1. Freeze candidate recipient set into a function-local JSONB variable (no pg_temp tables).
  select coalesce(jsonb_agg(jsonb_build_object(
    'maatram_id', r.maatram_id,
    'profile_id', r.profile_id
  ) order by r.maatram_id, r.profile_id), '[]'::jsonb)
  into frozen_cands
  from private.tier_verified_recipients(event_id, tier) r;

  -- 2. Lock only frozen candidates in deterministic order (matching 0009 lock_volunteer_claim).
  for cand in
    select x.maatram_id, x.profile_id
    from jsonb_to_recordset(frozen_cands) as x(maatram_id text, profile_id uuid)
    order by x.maatram_id, x.profile_id
  loop
    perform private.lock_volunteer_claim(cand.maatram_id, cand.profile_id);
  end loop;

  -- 3. Revalidate ONLY those locked frozen candidates (exclude any revoked/changed during lock wait;
  --    never admit newly approved unlocked recipients).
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

  -- 4. Consistent post-lock snapshot for all delivery metrics.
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

  -- 5. Sequential atomic writes within this transaction (no temp tables):
  --    (a) Reserve unique ledger rows for locked frozen candidates.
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

  --    (b) Insert notifications ONLY for rows reserved by this broadcast.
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

  --    (c) Link each reserved ledger row to its inserted notification_id.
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
-- 4. Explicit grants
-- =====================================================================

revoke all on function
  private.tier_verified_recipients(text, int),
  private.audience(text)
  from public, anon, authenticated;

revoke all on function
  public.admin_broadcast_capabilities(),
  public.admin_send_broadcast(text, int)
  from public, anon, authenticated;

grant execute on function
  public.admin_broadcast_capabilities(),
  public.admin_send_broadcast(text, int)
  to authenticated;

notify pgrst, 'reload schema';

commit;
