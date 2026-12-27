-- Maatram Volunteer Quest · Rollback for 0012_live_registration_sync.sql.
-- Preserves all notifications, broadcasts, broadcast_deliveries,
-- event_registration_counts, and fcm_count_update_queue history.
-- Restores exact prior RPC definitions and permissions.

begin;

drop trigger if exists events_sync_counts_trg on public.events;
drop function if exists private.trg_events_sync_counts();

do $$
begin
  alter publication supabase_realtime drop table public.event_registration_counts;
exception
  when undefined_object or undefined_table or object_not_in_prerequisite_state then null;
end $$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('fcm_count_sync_worker');
  end if;
exception
  when others then null;
end $$;

revoke all on function
  public.claim_fcm_deliveries(text, int, int),
  public.claim_fcm_count_updates(int),
  public.verify_fcm_count_attempt_ready(bigint, uuid),
  public.record_fcm_count_update_result(bigint, uuid, text, bigint, bigint, boolean, text, text, boolean)
  from public, anon, authenticated, service_role;

drop function if exists public.record_fcm_count_update_result(bigint, uuid, text, bigint, bigint, boolean, text, text, boolean);
drop function if exists public.verify_fcm_count_attempt_ready(bigint, uuid);
drop function if exists public.claim_fcm_count_updates(int);
drop function if exists public.claim_fcm_deliveries(text, int, int);
drop function if exists private.sync_event_registration_count(text, boolean);
drop function if exists private.upsert_event_notification(uuid, text, text, text, text);

-- Restore 0011 claim_fcm_deliveries signature and permissions
create or replace function public.claim_fcm_deliveries(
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
      bd.tier,
      n.text as notification_text,
      coalesce(n.link, '/opportunities/' || bd.event_id) as notification_link
    from public.broadcasts b
    join public.broadcast_deliveries bd
      on bd.broadcast_id = b.id
     and bd.notification_id is not null
    join public.events e on e.id = bd.event_id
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
    et.tier,
    et.notification_text,
    et.notification_link
  from claimed c
  join eligible_targets et
    on et.delivery_id = c.delivery_id
   and et.token_id = c.token_id;
end $$;

revoke all on function public.claim_fcm_deliveries(text, int, int) from public, anon, authenticated;
grant execute on function public.claim_fcm_deliveries(text, int, int) to service_role;

-- Restore prior private.event_json (from 0007_event_targeting_city.sql)
create or replace function private.event_json(e public.events) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id', e.id, 'name', e.name, 'category', e.category, 'description', e.description,
    'location', split_part(e.location, ',', 1), 'fullLocation', e.location,
    'targetCity', coalesce(e.target_city, ''),
    'date', private.ist(e.starts_at, 'Mon DD'), 'fullDate', private.ist(e.starts_at, 'Mon DD, YYYY'),
    'time', private.span(e.starts_at, e.ends_at),
    'joined', n, 'registered', n, 'capacity', e.capacity, 'needed', e.capacity,
    'image', e.image, 'tags', to_jsonb(e.tags), 'trending', e.trending, 'guide', e.guide,
    'status', private.event_status(e), 'startsAt', e.starts_at, 'endsAt', e.ends_at,
    'lat', e.lat, 'lng', e.lng, 'radius', e.radius_m)
  from (select count(*) as n from public.registrations where event_id = e.id and status = 'confirmed') c;
$$;

-- Restore prior private.promote, private.settle, register_event, join_waitlist,
-- cancel_registration, admin_cancel_event (from 0001_schema.sql) and admin_publish_event (from 0007)
create or replace function private.promote(eid text) returns void
language plpgsql set search_path = '' as $$
declare cap int; nxt uuid; c int; ev text;
begin
  select capacity, name into cap, ev from public.events
    where id = eid and not cancelled and starts_at > now();
  if cap is null then return; end if;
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
    perform private.notify(nxt, 'A slot opened up: you are now registered for ' || ev, '/opportunities/' || eid);
  end loop;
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
  perform private.notify(uid, 'You are registered for ' || e.name, '/opportunities/' || e.id);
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
  for u in select r.user_id from public.registrations r where r.event_id = event_id and r.status in ('confirmed', 'waitlisted') loop
    perform private.notify(u, ev || ' has been cancelled.', null);
  end loop;
end $$;

revoke all on function
  private.event_json(public.events),
  private.promote(text),
  private.settle()
  from public, anon, authenticated;

revoke all on function
  public.register_event(text),
  public.join_waitlist(text),
  public.cancel_registration(text),
  public.admin_publish_event(jsonb),
  public.admin_cancel_event(text)
  from public, anon, authenticated;

grant execute on function
  public.register_event(text),
  public.join_waitlist(text),
  public.cancel_registration(text),
  public.admin_publish_event(jsonb),
  public.admin_cancel_event(text)
  to authenticated;

notify pgrst, 'reload schema';

commit;
