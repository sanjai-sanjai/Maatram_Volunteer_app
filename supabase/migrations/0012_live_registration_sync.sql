-- Maatram Volunteer Quest · Part 10: Live Registration Count & Notification Synchronization.
-- PREPARED FOR MANUAL REVIEW — do NOT execute on production without approval.
-- Run after 0011_fcm_push_notifications.sql.

begin;

-- =====================================================================
-- 1. Aggregate-only Realtime count table (zero volunteer PII)
-- =====================================================================

create table if not exists public.event_registration_counts (
  event_id        text primary key references public.events (id) on delete cascade,
  confirmed_count int not null default 0 check (confirmed_count >= 0),
  waitlisted_count int not null default 0 check (waitlisted_count >= 0),
  capacity        int not null default 0 check (capacity >= 0),
  cancelled       boolean not null default false,
  count_version   bigint not null default 1 check (count_version >= 1),
  updated_at      timestamptz not null default now()
);

alter table public.event_registration_counts enable row level security;
revoke all on public.event_registration_counts from public, anon, authenticated;
grant select on public.event_registration_counts to authenticated;

-- Respect existing event visibility & account approval rules:
-- Only active admins or approved volunteers can read aggregate counts;
-- cancelled events are hidden from non-admin volunteers.
drop policy if exists "approved members read active event counts" on public.event_registration_counts;
create policy "approved members read active event counts" on public.event_registration_counts
  for select to authenticated
  using (
    exists (
      select 1
        from public.profiles p
       where p.id = (select auth.uid())
         and (
           p.role = 'admin'
           or (p.role = 'volunteer' and p.verification = 'approved')
         )
    )
    and (
      not cancelled
      or (select private.is_admin())
    )
  );

do $$
begin
  alter publication supabase_realtime add table public.event_registration_counts;
exception
  when duplicate_object then null;
end $$;

-- =====================================================================
-- 2. Lifecycle notification coalescing without touching announcements
-- =====================================================================

alter table public.notifications
  add column if not exists kind       text not null default 'announcement'
    check (kind in ('announcement', 'registration', 'promotion', 'cancellation')),
  add column if not exists updated_at timestamptz not null default now();

-- Ensure lifecycle notifications without a broadcast tier never fail a NOT NULL
-- tier constraint, while keeping any CHECK (tier between 1 and 3) valid for NULL.
alter table public.notifications
  alter column tier drop not null;

create index if not exists notifications_user_event_kind_idx
  on public.notifications (user_id, event_id, kind);

create or replace function private.upsert_event_notification(
  uid    uuid,
  eid    text,
  n_kind text,
  msg    text,
  go     text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  existing_id bigint;
begin
  if n_kind not in ('registration', 'promotion', 'cancellation') then
    perform private.fail('Invalid lifecycle notification kind.');
  end if;

  -- Never overwrite original tier 'announcement' notifications or their
  -- broadcast_deliveries references; coalesce only matching lifecycle rows.
  select n.id
    into existing_id
    from public.notifications n
   where n.user_id = uid
     and n.event_id = eid
     and n.kind = n_kind
   order by n.id desc
   limit 1;

  if existing_id is not null then
    update public.notifications
       set text       = msg,
           link       = go,
           read       = false,
           updated_at = now()
     where id = existing_id;
  else
    insert into public.notifications (user_id, event_id, tier, kind, text, link)
    values (uid, eid, null, n_kind, msg, go);
  end if;
end $$;

-- =====================================================================
-- 3. Durable coalesced background FCM count-update queue & attempts
-- =====================================================================

create table if not exists public.fcm_count_update_queue (
  event_id        text primary key references public.events (id) on delete cascade,
  confirmed_count int not null,
  capacity        int not null,
  cancelled       boolean not null,
  count_version   bigint not null,
  status          text not null check (status in ('pending', 'processing', 'sent', 'failed')),
  retry_count     int not null default 0,
  claim_nonce     uuid,
  claimed_at      timestamptz,
  last_error      text,
  updated_at      timestamptz not null default now()
);

alter table public.fcm_count_update_queue enable row level security;
revoke all on public.fcm_count_update_queue from public, anon, authenticated;

create table if not exists public.fcm_count_delivery_attempts (
  id              bigint generated always as identity primary key,
  event_id        text not null references public.events (id) on delete cascade,
  count_version   bigint not null,
  token_id        bigint not null references public.device_push_tokens (id) on delete cascade,
  claimed_user_id uuid not null,
  claim_nonce     uuid not null default gen_random_uuid(),
  status          text not null check (status in ('claimed', 'sent', 'failed')),
  retry_count     int not null default 0,
  fcm_message_id  text,
  error_text      text,
  claimed_at      timestamptz not null default now(),
  sent_at         timestamptz,
  unique (event_id, count_version, token_id)
);

create index if not exists fcda_event_ver_status_idx
  on public.fcm_count_delivery_attempts (event_id, count_version, status);

alter table public.fcm_count_delivery_attempts enable row level security;
revoke all on public.fcm_count_delivery_attempts from public, anon, authenticated;

-- =====================================================================
-- 4. Atomic count sync helper + backfill + events trigger
-- =====================================================================

create or replace function private.sync_event_registration_count(
  eid         text,
  enqueue_fcm boolean default true
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  ev_cap      int;
  ev_cancel   boolean;
  c_confirmed int;
  c_waitlist  int;
  next_ver    bigint;
begin
  select e.capacity, e.cancelled
    into ev_cap, ev_cancel
    from public.events e
   where e.id = eid;

  if not found then
    return null;
  end if;

  select
    count(*) filter (where r.status = 'confirmed'),
    count(*) filter (where r.status = 'waitlisted')
    into c_confirmed, c_waitlist
    from public.registrations r
   where r.event_id = eid;

  insert into public.event_registration_counts as erc (
    event_id, confirmed_count, waitlisted_count, capacity, cancelled, count_version, updated_at
  )
  values (
    eid, c_confirmed, c_waitlist, ev_cap, ev_cancel, 1, now()
  )
  on conflict (event_id) do update
    set confirmed_count  = excluded.confirmed_count,
        waitlisted_count = excluded.waitlisted_count,
        capacity         = excluded.capacity,
        cancelled        = excluded.cancelled,
        count_version    = erc.count_version + 1,
        updated_at       = now()
  returning count_version into next_ver;

  if enqueue_fcm then
    insert into public.fcm_count_update_queue as q (
      event_id, confirmed_count, capacity, cancelled, count_version, status, retry_count, claim_nonce, claimed_at, last_error, updated_at
    )
    values (
      eid, c_confirmed, ev_cap, ev_cancel, next_ver, 'pending', 0, null, null, null, now()
    )
    on conflict (event_id) do update
      set confirmed_count = excluded.confirmed_count,
          capacity        = excluded.capacity,
          cancelled       = excluded.cancelled,
          count_version   = excluded.count_version,
          status          = 'pending',
          retry_count     = 0,
          claim_nonce     = null,
          claimed_at      = null,
          last_error      = null,
          updated_at      = now()
      where excluded.count_version >= q.count_version;
  end if;

  return next_ver;
end $$;

-- Backfill all existing events without enqueueing historical FCM pushes
do $$
declare
  r record;
begin
  for r in select id from public.events loop
    perform private.sync_event_registration_count(r.id, false);
  end loop;
end $$;

create or replace function private.trg_events_sync_counts()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.capacity is distinct from old.capacity
     or new.cancelled is distinct from old.cancelled then
    perform private.sync_event_registration_count(new.id, true);
  end if;
  return new;
end $$;

drop trigger if exists events_sync_counts_trg on public.events;
create trigger events_sync_counts_trg
  after update of capacity, cancelled on public.events
  for each row
  execute function private.trg_events_sync_counts();

-- =====================================================================
-- 5. Update event_json & registration/promotion/cancellation/settlement RPCs
--    (preserving exact signatures, locks, and permissions)
-- =====================================================================

create or replace function private.event_json(e public.events) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id', e.id, 'name', e.name, 'category', e.category, 'description', e.description,
    'location', split_part(e.location, ',', 1), 'fullLocation', e.location,
    'targetCity', coalesce(e.target_city, ''),
    'date', private.ist(e.starts_at, 'Mon DD'), 'fullDate', private.ist(e.starts_at, 'Mon DD, YYYY'),
    'time', private.span(e.starts_at, e.ends_at),
    'joined', coalesce(erc.confirmed_count, c.n),
    'registered', coalesce(erc.confirmed_count, c.n),
    'waitlisted', coalesce(erc.waitlisted_count, 0),
    'countVersion', coalesce(erc.count_version, 1),
    'capacity', e.capacity, 'needed', e.capacity,
    'image', e.image, 'tags', to_jsonb(e.tags), 'trending', e.trending, 'guide', e.guide,
    'status', private.event_status(e), 'startsAt', e.starts_at, 'endsAt', e.ends_at,
    'lat', e.lat, 'lng', e.lng, 'radius', e.radius_m)
  from (select count(*) as n from public.registrations where event_id = e.id and status = 'confirmed') c
  left join public.event_registration_counts erc on erc.event_id = e.id;
$$;

create or replace function private.promote(eid text) returns void
language plpgsql set search_path = '' as $$
declare cap int; nxt uuid; c int; ev text;
begin
  select capacity, name into cap, ev from public.events
    where id = eid and not cancelled and starts_at > now();
  if cap is null then
    perform private.sync_event_registration_count(eid, true);
    return;
  end if;
  while (select count(*) from public.registrations where event_id = eid and status = 'confirmed') < cap loop
    select user_id into nxt from public.registrations
      where event_id = eid and status = 'waitlisted'
      order by private.credits(user_id) desc, updated_at, user_id limit 1;
    exit when nxt is null;
    update public.registrations set status = 'confirmed', promoted = true, updated_at = now()
      where event_id = eid and user_id = nxt;
    c := private.credits(nxt);
    if c > 0 then
      insert into public.credit_ledger (user_id, event_id, delta, note) values (nxt, eid, -c, 'Your turn came');
    end if;
    perform private.upsert_event_notification(
      nxt, eid, 'promotion',
      'A slot opened up: you are now registered for ' || ev,
      '/opportunities/' || eid
    );
  end loop;
  perform private.sync_event_registration_count(eid, true);
end $$;

create or replace function private.settle() returns void
language plpgsql set search_path = '' as $$
declare e record;
begin
  for e in select id from public.events where not settled and starts_at <= now() for update skip locked loop
    insert into public.credit_ledger (user_id, event_id, delta, note)
      select user_id, e.id, 1, 'Slots filled before your turn' from public.registrations
      where event_id = e.id and status = 'waitlisted';
    update public.registrations set status = 'missed' where event_id = e.id and status = 'waitlisted';
    update public.events set settled = true where id = e.id;
    perform private.sync_event_registration_count(e.id, false);
  end loop;
end $$;

create or replace function public.register_event(event_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_member(); e public.events; st text;
begin
  select * into e from public.events v where v.id = register_event.event_id for update;
  if not found or e.cancelled then perform private.fail('This event is no longer available.'); end if;
  if e.starts_at <= now() then perform private.fail('Registration has closed for this event.'); end if;
  select r.status into st from public.registrations r where r.event_id = e.id and r.user_id = uid;
  if st = 'confirmed' then return; end if;
  if (select count(*) from public.registrations r where r.event_id = e.id and r.status = 'confirmed') >= e.capacity then
    perform private.fail('This event is full. You can join the reserve list.');
  end if;
  insert into public.registrations as r (event_id, user_id, status) values (e.id, uid, 'confirmed')
    on conflict on constraint registrations_pkey do update set status = 'confirmed', promoted = false, updated_at = now();
  perform private.sync_event_registration_count(e.id, true);
  perform private.upsert_event_notification(
    uid, e.id, 'registration',
    'You are registered for ' || e.name,
    '/opportunities/' || e.id
  );
end $$;

create or replace function public.join_waitlist(event_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_member(); e public.events; st text;
begin
  select * into e from public.events v where v.id = join_waitlist.event_id for update;
  if not found or e.cancelled then perform private.fail('This event is no longer available.'); end if;
  if e.starts_at <= now() then perform private.fail('Registration has closed for this event.'); end if;
  select r.status into st from public.registrations r where r.event_id = e.id and r.user_id = uid;
  if st in ('confirmed', 'waitlisted') then return; end if;
  if (select count(*) from public.registrations r where r.event_id = e.id and r.status = 'confirmed') < e.capacity then
    perform private.fail('This event still has free slots. Register directly.');
  end if;
  insert into public.registrations as r (event_id, user_id, status) values (e.id, uid, 'waitlisted')
    on conflict on constraint registrations_pkey do update set status = 'waitlisted', promoted = false, updated_at = now();
  perform private.sync_event_registration_count(e.id, false);
end $$;

create or replace function public.cancel_registration(event_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_member(); e public.events;
begin
  select * into e from public.events v where v.id = cancel_registration.event_id for update;
  if not found then perform private.fail('This event is no longer available.'); end if;
  if e.starts_at <= now() then perform private.fail('This event has already started.'); end if;
  update public.registrations r set status = 'cancelled', updated_at = now()
    where r.event_id = e.id and r.user_id = uid and r.status in ('confirmed', 'waitlisted');
  perform private.promote(e.id);
end $$;

create or replace function public.admin_publish_event(event jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare
  uid    uuid := private.require_admin();
  eid    text;
  nm     text := trim(event ->> 'name');
  raw_tc text := nullif(trim(coalesce(event ->> 'targetCity', '')), '');
  tc     text := case when raw_tc is null then null else private.city_display(raw_tc) end;
begin
  if (event ->> 'startsAt')::timestamptz <= now() then perform private.fail('Choose a start time in the future.'); end if;
  if raw_tc is not null and (tc is null or not private.is_valid_volunteer_city(tc)) then
    perform private.fail('Choose a valid targeting city from the volunteer roster.');
  end if;
  eid := trim(both '-' from left(regexp_replace(lower(nm), '[^a-z0-9]+', '-', 'g'), 50)) || '-' || substr(md5(random()::text), 1, 5);
  insert into public.events (id, name, category, description, location, target_city, lat, lng, starts_at, ends_at, capacity, image, tags, guide, created_by)
  values (eid, nm, event ->> 'category', coalesce(event ->> 'description', ''), event ->> 'location',
    tc, (event ->> 'lat')::float8, (event ->> 'lng')::float8,
    (event ->> 'startsAt')::timestamptz, (event ->> 'endsAt')::timestamptz, (event ->> 'capacity')::int,
    coalesce(event ->> 'image', ''), coalesce((select array_agg(x) from jsonb_array_elements_text(event -> 'tags') x), '{}'),
    coalesce(event -> 'guide', '{}'), uid);
  insert into public.communities (id, event_id, name, tagline, description, category, logo)
    values (eid, eid, nm || ' Team', 'Together for a Better Tomorrow', coalesce(event ->> 'description', ''),
            event ->> 'category', coalesce(event ->> 'image', ''));
  perform private.sync_event_registration_count(eid, false);
  return eid;
exception
  when check_violation or not_null_violation then
    perform private.fail('Please check the event name, dates and number of volunteers.');
    return null;
  when invalid_datetime_format or datetime_field_overflow then
    perform private.fail('The event date or time is not valid.');
    return null;
end $$;

create or replace function public.admin_cancel_event(event_id text) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare ev text; u uuid;
begin
  perform private.require_admin();
  update public.events e set cancelled = true where e.id = event_id and not e.cancelled and e.starts_at > now() returning name into ev;
  if ev is null then perform private.fail('Only upcoming events can be cancelled.'); end if;
  -- Trigger events_sync_counts_trg atomically updates event_registration_counts + queue.
  for u in select r.user_id from public.registrations r where r.event_id = event_id and r.status in ('confirmed', 'waitlisted') loop
    perform private.upsert_event_notification(u, event_id, 'cancellation', ev || ' has been cancelled.', null);
  end loop;
end $$;

-- =====================================================================
-- 6. Server-side bounded FCM announcement & count-update worker RPCs
--    (service_role ONLY; never callable from client accounts)
-- =====================================================================

-- Extend claim_fcm_deliveries (from 0011) with event metadata and live counts
-- so send-tier-fcm sends a single unified data payload for the custom Android UI.
drop function if exists public.claim_fcm_deliveries(text, int, int);

create function public.claim_fcm_deliveries(
  p_event_id text,
  p_tier int,
  p_limit int default 100
)
returns table (
  attempt_id        bigint,
  claim_nonce       uuid,
  delivery_id       bigint,
  token_id          bigint,
  broadcast_id      bigint,
  notification_id   bigint,
  profile_id        uuid,
  token             text,
  event_id          text,
  event_name        text,
  event_description text,
  event_date        text,
  event_location    text,
  confirmed_count   int,
  capacity          int,
  cancelled         boolean,
  count_version     bigint,
  tier              int,
  notification_text text,
  notification_link text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  batch_limit int := least(greatest(coalesce(p_limit, 100), 1), 500);
begin
  if p_event_id is null or trim(p_event_id) = '' then
    perform private.fail('Missing event ID.');
  end if;
  if p_tier is null or p_tier not between 1 and 3 then
    perform private.fail('Invalid tier.');
  end if;

  return query
  with eligible_targets as (
    select
      bd.id as delivery_id,
      bd.broadcast_id,
      bd.notification_id,
      bd.profile_id,
      dpt.id as token_id,
      dpt.token,
      bd.event_id,
      e.name as event_name,
      left(coalesce(e.description, ''), 120) as event_description,
      private.ist(e.starts_at, 'Dy, DD Mon') as event_date,
      split_part(e.location, ',', 1) as event_location,
      coalesce(erc.confirmed_count, 0) as confirmed_count,
      e.capacity,
      e.cancelled,
      coalesce(erc.count_version, 1) as count_version,
      bd.tier,
      n.text as notification_text,
      coalesce(n.link, '/opportunities/' || bd.event_id) as notification_link
    from public.broadcasts b
    join public.broadcast_deliveries bd
      on bd.broadcast_id = b.id
     and bd.notification_id is not null
    join public.events e on e.id = bd.event_id
    left join public.event_registration_counts erc on erc.event_id = e.id
    join public.notifications n on n.id = bd.notification_id
    join public.profiles p
      on p.id = bd.profile_id
     and p.role = 'volunteer'
     and p.verification = 'approved'
    join public.profile_volunteer_links pvl
      on pvl.profile_id = bd.profile_id
     and pvl.volunteer_maatram_id = bd.volunteer_maatram_id
     and pvl.status = 'approved'
    join public.device_push_tokens dpt
      on dpt.user_id = bd.profile_id
     and dpt.active = true
    left join public.broadcast_fcm_attempts existing
      on existing.delivery_id = bd.id
     and existing.token_id = dpt.id
    where b.event_id = p_event_id
      and b.tier = p_tier
      and b.eligible is not null
      and (
        existing.id is null
        or (existing.status = 'failed' and existing.retry_count < 3)
        or (
          existing.status = 'claimed'
          and existing.claimed_at < now() - interval '5 minutes'
          and existing.retry_count < 3
        )
      )
    order by bd.id, dpt.id
    limit batch_limit
  ),
  claimed as (
    insert into public.broadcast_fcm_attempts as bfa (
      delivery_id, token_id, claimed_user_id, claim_nonce, status, retry_count, claimed_at, error_text
    )
    select et.delivery_id, et.token_id, et.profile_id, gen_random_uuid(), 'claimed', 0, now(), null
      from eligible_targets et
    on conflict on constraint broadcast_fcm_attempts_delivery_id_token_id_key do update
      set claimed_user_id = excluded.claimed_user_id,
          claim_nonce     = gen_random_uuid(),
          status          = 'claimed',
          retry_count     = bfa.retry_count + 1,
          claimed_at      = now(),
          error_text      = null
      where (
          bfa.status = 'failed'
          and bfa.retry_count < 3
        )
        or (
          bfa.status = 'claimed'
          and bfa.claimed_at < now() - interval '5 minutes'
          and bfa.retry_count < 3
        )
    returning bfa.id, bfa.claim_nonce, bfa.delivery_id, bfa.token_id
  )
  select
    c.id as attempt_id,
    c.claim_nonce,
    et.delivery_id,
    et.token_id,
    et.broadcast_id,
    et.notification_id,
    et.profile_id,
    et.token,
    et.event_id,
    et.event_name,
    et.event_description,
    et.event_date,
    et.event_location,
    et.confirmed_count,
    et.capacity,
    et.cancelled,
    et.count_version,
    et.tier,
    et.notification_text,
    et.notification_link
  from claimed c
  join eligible_targets et
    on et.delivery_id = c.delivery_id
   and et.token_id = c.token_id;
end $$;

create or replace function public.claim_fcm_count_updates(
  p_limit int default 100
)
returns table (
  attempt_id        bigint,
  claim_nonce       uuid,
  event_id          text,
  event_name        text,
  event_description text,
  event_date        text,
  event_location    text,
  count_version     bigint,
  confirmed_count   int,
  capacity          int,
  cancelled         boolean,
  token_id          bigint,
  token             text,
  profile_id        uuid
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  batch_limit int := least(greatest(coalesce(p_limit, 100), 1), 500);
begin
  return query
  with eligible_targets as (
    select distinct on (q.event_id, dpt.id)
      q.event_id,
      e.name as event_name,
      left(coalesce(e.description, ''), 120) as event_description,
      private.ist(e.starts_at, 'Dy, DD Mon') as event_date,
      split_part(e.location, ',', 1) as event_location,
      q.count_version,
      q.confirmed_count,
      q.capacity,
      q.cancelled,
      dpt.id as token_id,
      dpt.token,
      bd.profile_id
    from public.fcm_count_update_queue q
    join public.events e on e.id = q.event_id
    join public.broadcast_deliveries bd
      on bd.event_id = q.event_id
     and bd.notification_id is not null
    join public.profiles p
      on p.id = bd.profile_id
     and p.role = 'volunteer'
     and p.verification = 'approved'
    join public.profile_volunteer_links pvl
      on pvl.profile_id = bd.profile_id
     and pvl.volunteer_maatram_id = bd.volunteer_maatram_id
     and pvl.status = 'approved'
    join public.device_push_tokens dpt
      on dpt.user_id = bd.profile_id
     and dpt.active = true
    left join public.fcm_count_delivery_attempts existing
      on existing.event_id = q.event_id
     and existing.count_version = q.count_version
     and existing.token_id = dpt.id
    where q.status in ('pending', 'processing', 'failed')
      and (
        existing.id is null
        or (existing.status = 'failed' and existing.retry_count < 3)
        or (
          existing.status = 'claimed'
          and existing.claimed_at < now() - interval '5 minutes'
          and existing.retry_count < 3
        )
      )
    order by q.event_id, dpt.id, q.updated_at
    limit batch_limit
  ),
  claimed as (
    insert into public.fcm_count_delivery_attempts as fcda (
      event_id, count_version, token_id, claimed_user_id, claim_nonce, status, retry_count, claimed_at, error_text
    )
    select et.event_id, et.count_version, et.token_id, et.profile_id, gen_random_uuid(), 'claimed', 0, now(), null
      from eligible_targets et
    on conflict on constraint fcm_count_delivery_attempts_event_id_count_version_token_id_key do update
      set claimed_user_id = excluded.claimed_user_id,
          claim_nonce     = gen_random_uuid(),
          status          = 'claimed',
          retry_count     = fcda.retry_count + 1,
          claimed_at      = now(),
          error_text      = null
      where (
          fcda.status = 'failed'
          and fcda.retry_count < 3
        )
        or (
          fcda.status = 'claimed'
          and fcda.claimed_at < now() - interval '5 minutes'
          and fcda.retry_count < 3
        )
    returning fcda.id, fcda.claim_nonce, fcda.event_id, fcda.count_version, fcda.token_id
  )
  select
    c.id as attempt_id,
    c.claim_nonce,
    et.event_id,
    et.event_name,
    et.event_description,
    et.event_date,
    et.event_location,
    et.count_version,
    et.confirmed_count,
    et.capacity,
    et.cancelled,
    et.token_id,
    et.token,
    et.profile_id
  from claimed c
  join eligible_targets et
    on et.event_id = c.event_id
   and et.count_version = c.count_version
   and et.token_id = c.token_id;
end $$;

create or replace function public.verify_fcm_count_attempt_ready(
  p_attempt_id  bigint,
  p_claim_nonce uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  att record;
  still_valid boolean := false;
begin
  select fcda.id, fcda.event_id, fcda.count_version, fcda.token_id, fcda.claimed_user_id, fcda.claim_nonce, fcda.status, fcda.claimed_at
    into att
    from public.fcm_count_delivery_attempts fcda
   where fcda.id = p_attempt_id
   for update;

  if not found then
    return false;
  end if;

  if att.claim_nonce <> p_claim_nonce
     or att.status <> 'claimed'
     or att.claimed_at < now() - interval '5 minutes' then
    return false;
  end if;

  -- Reject stale count_version if a newer version already exists in event_registration_counts
  select exists (
    select 1
      from public.event_registration_counts erc
      join public.broadcast_deliveries bd
        on bd.event_id = att.event_id
       and bd.profile_id = att.claimed_user_id
       and bd.notification_id is not null
      join public.profiles p
        on p.id = bd.profile_id
       and p.role = 'volunteer'
       and p.verification = 'approved'
      join public.profile_volunteer_links pvl
        on pvl.profile_id = bd.profile_id
       and pvl.volunteer_maatram_id = bd.volunteer_maatram_id
       and pvl.status = 'approved'
      join public.device_push_tokens dpt
        on dpt.id = att.token_id
       and dpt.user_id = att.claimed_user_id
       and dpt.active = true
     where erc.event_id = att.event_id
       and erc.count_version = att.count_version
  ) into still_valid;

  if not still_valid then
    update public.fcm_count_delivery_attempts
       set status = 'failed',
           error_text = 'Stale count version, revoked mapping, or reassigned token'
     where id = p_attempt_id
       and claim_nonce = p_claim_nonce
       and status = 'claimed';
  end if;

  return still_valid;
end $$;

create or replace function public.record_fcm_count_update_result(
  p_attempt_id       bigint,
  p_claim_nonce      uuid,
  p_event_id         text,
  p_count_version    bigint,
  p_token_id         bigint,
  p_success          boolean,
  p_message_id       text default null,
  p_error            text default null,
  p_deactivate_token boolean default false
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  claimed_uid uuid;
  pending_left int;
begin
  if p_success then
    update public.fcm_count_delivery_attempts
       set status         = 'sent',
           fcm_message_id = coalesce(p_message_id, fcm_message_id),
           error_text     = null,
           sent_at        = coalesce(sent_at, now())
     where id = p_attempt_id
       and claim_nonce = p_claim_nonce
       and status = 'claimed'
    returning claimed_user_id into claimed_uid;

    if claimed_uid is null then
      return false;
    end if;
  else
    update public.fcm_count_delivery_attempts
       set status     = 'failed',
           error_text = left(coalesce(p_error, 'FCM count update failed'), 500)
     where id = p_attempt_id
       and claim_nonce = p_claim_nonce
       and status = 'claimed'
    returning claimed_user_id into claimed_uid;

    if claimed_uid is null then
      return false;
    end if;
  end if;

  if p_deactivate_token and p_token_id is not null then
    update public.device_push_tokens
       set active     = false,
           last_error = left(coalesce(p_error, 'Token unregistered by FCM'), 500),
           updated_at = now()
     where id = p_token_id
       and user_id = claimed_uid;
  end if;

  -- Mark queue row 'sent' when no more active eligible recipient tokens remain pending for this version
  select count(*)
    into pending_left
    from public.broadcast_deliveries bd
    join public.profiles p
      on p.id = bd.profile_id
     and p.role = 'volunteer'
     and p.verification = 'approved'
    join public.profile_volunteer_links pvl
      on pvl.profile_id = bd.profile_id
     and pvl.volunteer_maatram_id = bd.volunteer_maatram_id
     and pvl.status = 'approved'
    join public.device_push_tokens dpt
      on dpt.user_id = bd.profile_id
     and dpt.active = true
    left join public.fcm_count_delivery_attempts att
      on att.event_id = bd.event_id
     and att.count_version = p_count_version
     and att.token_id = dpt.id
   where bd.event_id = p_event_id
     and bd.notification_id is not null
     and (
       att.id is null
       or att.status = 'claimed'
       or (att.status = 'failed' and att.retry_count < 3)
     );

  if pending_left = 0 then
    update public.fcm_count_update_queue
       set status = 'sent',
           updated_at = now()
     where event_id = p_event_id
       and count_version = p_count_version;
  end if;

  return true;
end $$;

-- =====================================================================
-- 7. Explicit grants
-- =====================================================================

revoke all on function
  private.upsert_event_notification(uuid, text, text, text, text),
  private.sync_event_registration_count(text, boolean),
  public.claim_fcm_deliveries(text, int, int),
  public.claim_fcm_count_updates(int),
  public.verify_fcm_count_attempt_ready(bigint, uuid),
  public.record_fcm_count_update_result(bigint, uuid, text, bigint, bigint, boolean, text, text, boolean)
  from public, anon, authenticated;

grant execute on function
  public.claim_fcm_deliveries(text, int, int),
  public.claim_fcm_count_updates(int),
  public.verify_fcm_count_attempt_ready(bigint, uuid),
  public.record_fcm_count_update_result(bigint, uuid, text, bigint, bigint, boolean, text, text, boolean)
  to service_role;

notify pgrst, 'reload schema';

commit;
