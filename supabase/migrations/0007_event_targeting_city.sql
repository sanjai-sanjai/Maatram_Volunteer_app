-- Maatram Volunteer Quest · event targeting city & city alias normalization.
-- PREPARED FOR MANUAL EXECUTION IN SUPABASE SQL EDITOR.
-- Safe to run multiple times (idempotent). Run after 0001_schema.sql and public.volunteers setup.
--
-- What this adds:
--   1. public.events.target_city   — nullable canonical city for volunteer targeting
--                                    (preserves full address in events.location + lat/lng;
--                                     NULL remains valid for existing events/older clients)
--   2. public.city_aliases         — maintainable alias table for equivalent city names
--   3. private.city_display / private.city_key / private.is_valid_volunteer_city helpers
--   4. public.admin_volunteer_cities() — dynamic distinct cities from public.volunteers
--      (native_location & college_location) + aliases, admin-only
--   5. public.admin_set_event_target_city() — admin-only RPC to assign/confirm target_city
--      on an event, validated against public.volunteers
--   6. Updated public.admin_publish_event() (validates supplied targetCity against
--      public.volunteers while preserving backward compatibility when omitted/NULL)
--      and private.event_json() (returns targetCity)
--
-- Does NOT modify authentication, account mapping, tier calculation, or notification delivery.

begin;

-- =====================================================================
-- 1. Schema changes
-- =====================================================================

alter table public.events
  add column if not exists target_city text;

create index if not exists events_target_city_idx
  on public.events (lower(trim(target_city)))
  where target_city is not null and trim(target_city) <> '';

-- Maintainable equivalent-city-name mapping (admins can add/update entries in SQL).
create table if not exists public.city_aliases (
  alias          text primary key check (alias = lower(regexp_replace(trim(alias), '\s+', ' ', 'g')) and alias <> ''),
  canonical_city text not null check (canonical_city = regexp_replace(trim(canonical_city), '\s+', ' ', 'g') and canonical_city <> ''),
  updated_at     timestamptz not null default now()
);

insert into public.city_aliases (alias, canonical_city) values
  ('madras',         'Chennai'),
  ('chennai city',   'Chennai'),
  ('cbe',            'Coimbatore'),
  ('kovai',          'Coimbatore'),
  ('trichy',         'Tiruchirappalli'),
  ('tiruchy',        'Tiruchirappalli'),
  ('tiruchirapalli', 'Tiruchirappalli'),
  ('tanjore',        'Thanjavur'),
  ('tuticorin',      'Thoothukudi'),
  ('nellai',         'Tirunelveli'),
  ('tirunelvelli',   'Tirunelveli'),
  ('kancheepuram',   'Kanchipuram'),
  ('pondicherry',    'Puducherry'),
  ('pondy',          'Puducherry'),
  ('bangalore',      'Bengaluru'),
  ('blr',            'Bengaluru'),
  ('mysore',         'Mysuru'),
  ('cochin',         'Kochi'),
  ('calicut',        'Kozhikode'),
  ('trivandrum',     'Thiruvananthapuram'),
  ('bombay',         'Mumbai'),
  ('calcutta',       'Kolkata')
on conflict (alias) do nothing;

-- =====================================================================
-- 2. Normalization & validation helpers
-- =====================================================================

create or replace function private.city_display(raw text) returns text
language sql stable security definer set search_path = '' as $$
  with cleaned as (
    select nullif(regexp_replace(trim(coalesce(raw, '')), '[\s,.;:]+$', ''), '') as v
  ), norm as (
    select nullif(regexp_replace(v, '\s+', ' ', 'g'), '') as v from cleaned
  )
  select coalesce(
    (select a.canonical_city from public.city_aliases a where a.alias = lower(norm.v)),
    (select a.canonical_city from public.city_aliases a where lower(a.canonical_city) = lower(norm.v) limit 1),
    norm.v
  )
  from norm;
$$;

create or replace function private.city_key(raw text) returns text
language sql stable security definer set search_path = '' as $$
  select lower(private.city_display(raw));
$$;

create or replace function private.is_valid_volunteer_city(city text) returns boolean
language sql stable security definer set search_path = '' as $$
  with target as (
    select private.city_key(city) as k
  )
  select exists (
    select 1
    from target t
    join public.volunteers v
      on private.city_key(v.native_location) = t.k
      or private.city_key(v.college_location) = t.k
    where t.k is not null and t.k <> ''
  );
$$;

-- =====================================================================
-- 3. Admin RPCs: dynamic cities & event target_city assignment
-- =====================================================================

create or replace function public.admin_volunteer_cities() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return jsonb_build_object(
    'cities', (
      select coalesce(jsonb_agg(city order by lower(city)), '[]'::jsonb)
      from (
        select distinct on (lower(d.city)) d.city
        from (
          select private.city_display(v.native_location) as city from public.volunteers v
          union all
          select private.city_display(v.college_location) as city from public.volunteers v
        ) d
        where d.city is not null and d.city <> ''
        order by lower(d.city), d.city
      ) uniq
    ),
    'aliases', (
      select coalesce(jsonb_object_agg(a.alias, a.canonical_city), '{}'::jsonb)
      from public.city_aliases a
    )
  );
end $$;

create or replace function public.admin_set_event_target_city(event_id text, target_city text) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare
  tc text := private.city_display(target_city);
begin
  perform private.require_admin();
  if tc is null or tc = '' or not private.is_valid_volunteer_city(tc) then
    perform private.fail('Choose a valid targeting city from the volunteer roster.');
  end if;
  update public.events e
     set target_city = tc
   where e.id = event_id and not e.cancelled;
  if not found then
    perform private.fail('This event is no longer available.');
  end if;
end $$;

-- =====================================================================
-- 4. Update event JSON & publish RPC (backward-compatible)
-- =====================================================================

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

-- =====================================================================
-- 5. Row Level Security & grants (preserve existing function privileges)
-- =====================================================================

alter table public.city_aliases enable row level security;
revoke all on public.city_aliases from anon, authenticated;
grant select, insert, update, delete on public.city_aliases to authenticated;

drop policy if exists "admins manage city aliases" on public.city_aliases;
create policy "admins manage city aliases" on public.city_aliases
  for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

revoke all on function private.city_display(text), private.city_key(text), private.is_valid_volunteer_city(text), private.event_json(public.events)
  from public, anon, authenticated;
revoke all on function public.admin_volunteer_cities(), public.admin_set_event_target_city(text, text), public.admin_publish_event(jsonb)
  from public, anon, authenticated;
grant execute on function public.admin_volunteer_cities(), public.admin_set_event_target_city(text, text), public.admin_publish_event(jsonb)
  to authenticated;

notify pgrst, 'reload schema';

commit;
