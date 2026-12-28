-- Combined Isolated Test Environment Setup for Migration 0009
-- Target ONLY: sruthi232's Project (sxmgpbapzmxisbrazxhx)
-- Do NOT execute on maatram-smart-broadcasting.
--
-- Includes in dependency order:
--   1. public.volunteers (live schema, created BEFORE 0007 and 0008)
--   2. 0001_schema.sql + 0004_login_code.sql
--   3. private.student_from_volunteers(text) + student_login_start hook
--   4. 0007_event_targeting_city.sql + 0008_dynamic_tier_calculation.sql
--   5. Synthetic volunteers, event (with name/starts_at/ends_at/capacity), admin & volunteer fixtures

begin;

create table if not exists public.volunteers (
  id                 bigint generated always as identity primary key,
  maatram_id         text not null unique,
  full_name          text,
  volunteer_type     text,
  native_location    text,
  college_location   text,
  college_name       text,
  department         text,
  study_year         text,
  photo_url          text,
  program_start_year int,
  program_end_year   int,
  mobile_number      text,
  email_id           text,
  is_available       boolean default true,
  created_at         timestamptz not null default now()
);
alter table public.volunteers enable row level security;
revoke all on public.volunteers from public, anon, authenticated;
-- Maatram Volunteer Quest · database schema, rules and access.
-- Run this whole file first in Supabase → SQL Editor, then 0002_data.sql.
-- Safe to run again.
--
-- How it is organised
--   students            the Maatram roster (one row per Maatram ID)
--   profiles            one row per sign-in account; links to a student
--   events ─ registrations ─ attendance ─ proofs ─ thank_notes
--          └ communities ─ messages ─ poll_votes
--          └ fund_requests, feedback, issue_reports, verification_cases
--   credit_ledger       Fair Turn credits; notifications; broadcasts
--
-- The app never writes to tables directly. Every change goes through a
-- function below that checks who is asking and whether it is allowed.

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to anon, authenticated;

-- =====================================================================
-- 1. Tables
-- =====================================================================

create table if not exists public.app_settings (
  key   text primary key,
  value jsonb not null
);
-- Students start without an email. While this is true, the first person to scan
-- an ID with no email on file can attach their own verified email to it. Set it
-- to false once real emails are loaded.
insert into public.app_settings values ('allow_first_email_claim', 'true')
  on conflict (key) do nothing;

create table if not exists public.students (
  maatram_id       text primary key check (maatram_id = upper(trim(maatram_id))),
  name             text not null,
  member_type      text not null default 'Student',
  location         text not null default '',
  college          text not null default '',
  department       text,
  academic_period  text,
  year             text,
  native_location  text,
  college_location text,
  activities       text[] not null default '{}',
  hours            int  not null default 0 check (hours >= 0),
  recognition      text not null default 'Not Recognized'
                   check (recognition in ('Recognized', 'Not Recognized', 'Verify Pending')),
  phone_number     text,
  email_id         text,
  updated_at       timestamptz not null default now()
);
create unique index if not exists students_email_key on public.students (lower(email_id));
create index if not exists students_name_idx on public.students (lower(name));
create index if not exists students_hours_idx on public.students (hours desc);
create index if not exists students_location_idx on public.students (location);

create table if not exists public.profiles (
  id             uuid primary key references auth.users (id) on delete cascade,
  student_id     text unique references public.students (maatram_id) on delete set null,
  email          text not null,
  full_name      text not null default '' check (char_length(full_name) <= 120),
  phone          text not null default '' check (char_length(phone) <= 20),
  working_status text not null default '' check (char_length(working_status) <= 40),
  location       text not null default '' check (char_length(location) <= 80),
  availability   text not null default '' check (char_length(availability) <= 40),
  motivation     text not null default '' check (char_length(motivation) <= 300),
  photo_path     text check (photo_path  like id::text || '/%'),
  id_doc_path    text check (id_doc_path like id::text || '/%'),
  voice_path     text check (voice_path  like id::text || '/%'),
  available      boolean not null default true,
  role           text not null default 'volunteer' check (role in ('volunteer', 'admin')),
  verification   text not null default 'pending' check (verification in ('pending', 'approved', 'rejected')),
  review_note    text not null default '' check (char_length(review_note) <= 300),
  reviewed_by    uuid references auth.users (id) on delete set null,
  reviewed_at    timestamptz,
  created_at     timestamptz not null default now()
);
create index if not exists profiles_verification_idx on public.profiles (verification, created_at);

create table if not exists private.login_attempts (
  maatram_id text not null,
  at         timestamptz not null default now()
);
create index if not exists login_attempts_idx on private.login_attempts (maatram_id, at);

create table if not exists public.events (
  id                text primary key,
  name              text not null check (char_length(name) between 3 and 120),
  category          text not null,
  description       text not null default '' check (char_length(description) <= 1000),
  location          text not null,
  lat               double precision check (lat between -90 and 90),
  lng               double precision check (lng between -180 and 180),
  radius_m          int not null default 300 check (radius_m between 20 and 5000),
  starts_at         timestamptz not null,
  ends_at           timestamptz not null,
  attendance_from   timestamptz,
  attendance_until  timestamptz,
  capacity          int not null check (capacity between 1 and 10000),
  image             text not null default '',
  tags              text[] not null default '{}',
  guide             jsonb not null default '{}',
  proof_rules       jsonb not null default '{"photos": 1}',
  trending          boolean not null default false,
  cancelled         boolean not null default false,
  settled           boolean not null default false,
  created_by        uuid references public.profiles (id) on delete set null,
  created_at        timestamptz not null default now(),
  check (ends_at > starts_at)
);
create index if not exists events_starts_idx on public.events (starts_at);

create table if not exists public.registrations (
  event_id   text not null references public.events (id) on delete cascade,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  status     text not null check (status in ('confirmed', 'waitlisted', 'cancelled', 'missed')),
  promoted   boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (event_id, user_id)
);
create index if not exists registrations_user_idx on public.registrations (user_id);

create table if not exists public.credit_ledger (
  id       bigint generated always as identity primary key,
  user_id  uuid not null references public.profiles (id) on delete cascade,
  event_id text references public.events (id) on delete set null,
  delta    int not null,
  note     text not null,
  at       timestamptz not null default now()
);
create index if not exists credit_ledger_user_idx on public.credit_ledger (user_id);

create table if not exists public.communities (
  id          text primary key,
  event_id    text not null unique references public.events (id) on delete cascade,
  name        text not null,
  tagline     text not null default '',
  description text not null default '',
  category    text not null,
  logo        text not null default '',
  created_at  timestamptz not null default now()
);

create table if not exists public.messages (
  id           bigint generated always as identity primary key,
  community_id text not null references public.communities (id) on delete cascade,
  sender_id    uuid references public.profiles (id) on delete set null,
  desk         text,
  type         text not null check (type in ('text', 'poll', 'announcement', 'meeting', 'location', 'media', 'voice', 'file')),
  text         text not null default '' check (char_length(text) <= 2000),
  payload      jsonb not null default '{}' check (pg_column_size(payload) <= 8000),
  pinned       boolean not null default false,
  created_at   timestamptz not null default now()
);
create index if not exists messages_community_idx on public.messages (community_id, id desc);

create table if not exists public.poll_votes (
  message_id bigint not null references public.messages (id) on delete cascade,
  option_id  text not null,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  primary key (message_id, option_id, user_id)
);

create table if not exists public.attendance (
  event_id   text not null references public.events (id) on delete cascade,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  marked_at  timestamptz not null default now(),
  lat        double precision not null,
  lng        double precision not null,
  accuracy_m double precision not null,
  distance_m int not null,
  primary key (event_id, user_id)
);
create index if not exists attendance_user_idx on public.attendance (user_id);

create table if not exists public.proofs (
  id               bigint generated always as identity (start with 1001) primary key,
  event_id         text not null references public.events (id) on delete cascade,
  user_id          uuid not null references public.profiles (id) on delete cascade,
  photos           jsonb not null,
  notes            text not null default '' check (char_length(notes) <= 500),
  distance_m       int not null,
  within_radius    boolean not null,
  status           text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  rejection_reason text not null default '' check (char_length(rejection_reason) <= 500),
  submitted_at     timestamptz not null default now(),
  reviewed_by      uuid references public.profiles (id) on delete set null,
  reviewed_at      timestamptz
);
-- At most one proof per person and event that is waiting or approved.
create unique index if not exists proofs_active_key on public.proofs (event_id, user_id)
  where status <> 'rejected';
create index if not exists proofs_status_idx on public.proofs (status);

create table if not exists public.fund_requests (
  id               bigint generated always as identity (start with 1001) primary key,
  event_id         text not null references public.events (id) on delete cascade,
  user_id          uuid not null references public.profiles (id) on delete cascade,
  title            text not null check (char_length(title) between 1 and 120),
  description      text not null check (char_length(description) between 1 and 1000),
  amount           numeric(10, 2) not null check (amount > 0 and amount <= 100000),
  category         text not null check (char_length(category) between 1 and 60),
  payment          text not null check (payment in ('UPI', 'Bank Account')),
  upi_id           text,
  bank_account     text,
  ifsc             text,
  receipts         text[] not null check (cardinality(receipts) between 1 and 10),
  status           text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  rejection_reason text not null default '' check (char_length(rejection_reason) <= 500),
  submitted_at     timestamptz not null default now(),
  reviewed_by      uuid references public.profiles (id) on delete set null,
  reviewed_at      timestamptz,
  check ((payment = 'UPI' and upi_id ~ '^[\w.-]+@\w+$')
      or (payment = 'Bank Account' and bank_account ~ '^\d{9,18}$' and ifsc ~ '^[A-Z]{4}0[A-Z0-9]{6}$'))
);
create index if not exists fund_requests_status_idx on public.fund_requests (status);

create table if not exists public.feedback (
  id         bigint generated always as identity primary key,
  event_id   text not null references public.events (id) on delete cascade,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  rating     int not null check (rating between 1 and 5),
  tags       text[] not null default '{}',
  text       text not null default '' check (char_length(text) <= 1000),
  created_at timestamptz not null default now(),
  unique (event_id, user_id)
);

create table if not exists public.feedback_replies (
  id          bigint generated always as identity primary key,
  feedback_id bigint not null references public.feedback (id) on delete cascade,
  admin_id    uuid references public.profiles (id) on delete set null,
  text        text not null check (char_length(text) between 1 and 1000),
  created_at  timestamptz not null default now()
);

create table if not exists public.issue_reports (
  id          bigint generated always as identity (start with 1001) primary key,
  event_id    text not null references public.events (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  category    text not null check (char_length(category) <= 60),
  priority    text not null check (priority in ('Normal', 'Urgent')),
  description text not null check (char_length(description) between 1 and 1000),
  created_at  timestamptz not null default now()
);

create table if not exists public.thank_notes (
  id       bigint generated always as identity (start with 1001) primary key,
  event_id text not null references public.events (id) on delete cascade,
  user_id  uuid not null references public.profiles (id) on delete cascade,
  sent_at  timestamptz not null default now(),
  unique (event_id, user_id)
);

create table if not exists public.notifications (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  text       text not null,
  link       text,
  read       boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists notifications_user_idx on public.notifications (user_id, id desc);

create table if not exists public.broadcasts (
  id        bigint generated always as identity primary key,
  event_id  text not null references public.events (id) on delete cascade,
  tier      int not null check (tier between 1 and 3),
  matched   int not null,
  delivered int not null,
  sent_by   uuid references public.profiles (id) on delete set null,
  sent_at   timestamptz not null default now()
);

-- Applicants to visit in a Physical Verification event. Sensitive: only admins
-- and the assigned volunteer can read a case.
create table if not exists public.verification_cases (
  id          text primary key,
  event_id    text not null references public.events (id) on delete cascade,
  assigned_to uuid references public.profiles (id) on delete set null,
  details     jsonb not null,
  status      text not null default 'Assigned'
              check (status in ('Assigned', 'Visit Scheduled', 'In Progress', 'Submitted', 'Revisit Required')),
  notes       text not null default '' check (char_length(notes) <= 2000),
  report      jsonb not null default '{}',  -- checklist, photos, GPS, voice note
  updated_at  timestamptz not null default now()
);

-- =====================================================================
-- 2. Private helpers (not reachable from the app)
-- =====================================================================

-- Raised for anything the user should read. The app shows the text as is.
create or replace function private.fail(msg text) returns void
language plpgsql set search_path = '' as $$
begin raise exception '%', msg using errcode = 'P0001'; end $$;

create or replace function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = (select auth.uid()) and role = 'admin');
$$;

create or replace function private.require_admin() returns uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.is_admin() then
    raise exception 'Only admins can do this.' using errcode = '42501';
  end if;
  return auth.uid();
end $$;

-- A verified volunteer, or an admin.
create or replace function private.require_member() returns uuid
language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Please sign in first.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.profiles
                 where id = auth.uid() and (verification = 'approved' or role = 'admin')) then
    raise exception 'Your account has not been verified yet.' using errcode = '42501';
  end if;
  return auth.uid();
end $$;

create or replace function private.in_community(cid text) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_admin() or exists (
    select 1 from public.communities c
    join public.registrations r on r.event_id = c.event_id
    where c.id = cid and r.user_id = (select auth.uid()) and r.status = 'confirmed');
$$;

create or replace function private.ist(t timestamptz, f text) returns text
language sql stable set search_path = '' as $$
  select to_char(t at time zone 'Asia/Kolkata', f);
$$;
-- "R. Sanjai" -> "Sanjai": skips initials.
create or replace function private.first_name(n text) returns text
language sql immutable set search_path = '' as $$
  select coalesce((select w from unnest(string_to_array(trim(n), ' ')) with ordinality t(w, i)
                   where length(replace(w, '.', '')) > 2 order by i limit 1), trim(n));
$$;
create or replace function private.ago(t timestamptz) returns text
language sql stable set search_path = '' as $$
  select case
    when private.ist(t, 'YYYY-MM-DD') = private.ist(now(), 'YYYY-MM-DD') then 'Today, ' || private.ist(t, 'FMHH12:MI AM')
    when private.ist(t, 'YYYY-MM-DD') = private.ist(now() - interval '1 day', 'YYYY-MM-DD') then 'Yesterday, ' || private.ist(t, 'FMHH12:MI AM')
    else private.ist(t, 'Mon DD, YYYY') end;
$$;
create or replace function private.span(a timestamptz, b timestamptz) returns text
language sql stable set search_path = '' as $$
  select private.ist(a, 'FMHH12:MI AM') || ' – ' || private.ist(b, 'FMHH12:MI AM');
$$;

-- Metres between two points.
create or replace function private.distance_m(a1 float8, o1 float8, a2 float8, o2 float8) returns int
language sql immutable set search_path = '' as $$
  select round(2 * 6371000 * asin(least(1, sqrt(
    power(sin(radians(a2 - a1) / 2), 2) +
    cos(radians(a1)) * cos(radians(a2)) * power(sin(radians(o2 - o1) / 2), 2)))))::int;
$$;

create or replace function private.event_status(e public.events) returns text
language sql stable set search_path = '' as $$
  select case when e.cancelled then 'Cancelled' when e.ends_at <= now() then 'Completed'
              when e.starts_at <= now() then 'Ongoing' else 'Upcoming' end;
$$;

create or replace function private.credits(uid uuid) returns int
language sql stable set search_path = '' as $$
  select coalesce(sum(delta), 0)::int from public.credit_ledger where user_id = uid;
$$;

-- Name, ID, contact details and city for any account.
create or replace view private.people as
  select p.id, coalesce(s.name, nullif(p.full_name, ''), split_part(p.email, '@', 1)) as name,
         coalesce(p.student_id, 'VOL-' || upper(left(p.id::text, 6))) as maatram_id,
         coalesce(s.college, p.working_status) as college,
         coalesce(s.location, p.location) as location,
         coalesce(s.phone_number, p.phone, '') as phone,
         coalesce(s.member_type, 'Volunteer') as member_type,
         coalesce(s.hours, 0) as base_hours, coalesce(cardinality(s.activities), 0) as base_events,
         p.role, '/assets/dashboard/avatar-generic.png'::text as avatar
  from public.profiles p left join public.students s on s.maatram_id = p.student_id
  where p.role = 'admin' or p.verification = 'approved';
revoke all on private.people from anon, authenticated;

-- Hours are credited when the event ends, from check-in to the end.
create or replace view private.hours as
  select a.user_id, a.event_id, e.category, e.name, e.location, e.starts_at, e.ends_at, a.marked_at,
         round((extract(epoch from e.ends_at - greatest(a.marked_at, e.starts_at)) / 3600)::numeric, 1) as hours,
         exists (select 1 from public.proofs p where p.event_id = a.event_id and p.user_id = a.user_id
                 and p.status = 'approved') as verified
  from public.attendance a join public.events e on e.id = a.event_id
  where e.ends_at <= now() and not e.cancelled and e.ends_at > a.marked_at;
revoke all on private.hours from anon, authenticated;

-- Every roster member and volunteer with all-time, 30-day and 7-day hours.
create or replace view private.board as
  select coalesce(s.maatram_id, pe.maatram_id) as key,
    -- Shown instead of a name: the leaderboard is anonymous.
    lpad((('x' || substr(md5(coalesce(s.maatram_id, pe.maatram_id)), 1, 7))::bit(28)::int % 100000)::text, 5, '0') as code, pr.id as board_uid, coalesce(s.name, pe.name) as name,
    coalesce(s.member_type, pe.member_type) as role, coalesce(s.location, pe.location) as city,
    coalesce(s.hours, 0) + coalesce(h.total, 0) as alltime, coalesce(h.month, 0) as month, coalesce(h.week, 0) as week,
    coalesce(h.category, case
      when s.activities && array['Tree Plantation', 'Beach Clean-up'] then 'environment'
      when s.activities && array['Tutoring', 'Mentoring Juniors', 'Career Guidance Session', 'Digital Literacy Class', 'Library Setup'] then 'education'
      else 'community' end) as category,
    case when cardinality(s.activities) > 0 then array_to_string(s.activities, ', ') else 'Getting started' end as note
  from public.students s
  full join (select * from public.profiles where verification = 'approved' and role = 'volunteer') pr on pr.student_id = s.maatram_id
  left join private.people pe on pe.id = pr.id
  left join (
    select user_id, sum(hours) as total,
      sum(hours) filter (where ends_at > now() - interval '30 days') as month,
      sum(hours) filter (where ends_at > now() - interval '7 days') as week,
      (array_agg(case category when 'Environment' then 'environment' when 'School Visits' then 'education'
         when 'Mock Interviews' then 'education' else 'community' end order by ends_at desc))[1] as category
    from private.hours group by user_id) h on h.user_id = pr.id;

create or replace view private.roster_hours as
  select s.maatram_id, s.name, s.member_type, s.college, s.year, s.academic_period, s.recognition,
         s.hours + coalesce(h.hours, 0) as total, cardinality(s.activities) + coalesce(h.n, 0) as events
  from public.students s left join public.profiles p on p.student_id = s.maatram_id
  left join (select user_id, sum(hours) as hours, count(*) as n from private.hours group by 1) h on h.user_id = p.id;

create or replace function private.notify(uid uuid, msg text, go text default null) returns void
language sql set search_path = '' as $$
  insert into public.notifications (user_id, text, link) values (uid, msg, go);
$$;

-- Gives free slots to the waitlist: most Fair Turn credits first, then whoever
-- joined earlier. Credits are spent when your turn comes. Callers lock the event.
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

-- People still waiting when an event starts get a credit for next time.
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

create or replace function private.event_json(e public.events) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id', e.id, 'name', e.name, 'category', e.category, 'description', e.description,
    'location', split_part(e.location, ',', 1), 'fullLocation', e.location,
    'date', private.ist(e.starts_at, 'Mon DD'), 'fullDate', private.ist(e.starts_at, 'Mon DD, YYYY'),
    'time', private.span(e.starts_at, e.ends_at),
    'joined', n, 'registered', n, 'capacity', e.capacity, 'needed', e.capacity,
    'image', e.image, 'tags', to_jsonb(e.tags), 'trending', e.trending, 'guide', e.guide,
    'status', private.event_status(e), 'startsAt', e.starts_at, 'endsAt', e.ends_at,
    'lat', e.lat, 'lng', e.lng, 'radius', e.radius_m)
  from (select count(*) as n from public.registrations where event_id = e.id and status = 'confirmed') c;
$$;

create or replace function private.trust(uid uuid) returns jsonb
language sql stable set search_path = '' as $$
  with v as (
    select count(*) filter (where verified) as done,
           count(*) filter (where verified and category = 'Mock Interviews') as mocks,
           count(distinct date_part('year', starts_at)) filter (where verified) as seasons
    from private.hours where user_id = uid)
  select case
    when seasons >= 2 and mocks >= 3 then jsonb_build_object('level', 4, 'done', seasons, 'needed', 2)
    when mocks >= 3 then jsonb_build_object('level', 3, 'done', seasons, 'needed', 2)
    when done >= 4 then jsonb_build_object('level', 2, 'done', mocks, 'needed', 3)
    when done >= 2 then jsonb_build_object('level', 1, 'done', done, 'needed', 4)
    else jsonb_build_object('level', 0, 'done', done, 'needed', 2) end
  from v;
$$;

-- Files must already be uploaded by this user to the right folder.
create or replace function private.own_file(bucket text, path text, uid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select path like uid::text || '/%' and exists (
    select 1 from storage.objects where bucket_id = bucket and name = path);
$$;

-- =====================================================================
-- 3. Accounts
-- =====================================================================

-- A profile is created with every sign-up. The metadata comes from the client,
-- so role, verification and student link are never read from it.
create or replace function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  insert into public.profiles (id, email, full_name, phone, working_status, location, availability, motivation)
  values (new.id, coalesce(new.email, ''),
    left(coalesce(m ->> 'full_name', ''), 120), left(coalesce(m ->> 'phone', ''), 20),
    left(coalesce(m ->> 'working_status', ''), 40), left(coalesce(m ->> 'location', ''), 80),
    left(coalesce(m ->> 'availability', ''), 40), left(coalesce(m ->> 'motivation', ''), 300))
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- A confirmed email change reaches the profile and the student record.
create or replace function private.handle_email_change() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.email is distinct from old.email and new.email is not null then
    update public.profiles set email = new.email where id = new.id;
    update public.students set email_id = lower(new.email), updated_at = now()
      where maatram_id = (select student_id from public.profiles where id = new.id);
  end if;
  return new;
end $$;
drop trigger if exists on_auth_email_changed on auth.users;
create trigger on_auth_email_changed after update of email on auth.users
  for each row execute function private.handle_email_change();

-- Replacing the ID document sends a volunteer back for review.
create or replace function private.reset_review() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.id_doc_path is distinct from old.id_doc_path and new.student_id is null then
    new.verification := 'pending';
    new.review_note := '';
    new.reviewed_by := null;
    new.reviewed_at := null;
  end if;
  return new;
end $$;
drop trigger if exists profiles_reset_review on public.profiles;
create trigger profiles_reset_review before update on public.profiles
  for each row execute function private.reset_review();

-- Step 1 of the QR login, before anyone is signed in. Says only whether the ID
-- exists and a masked email, never the student's details.
create or replace function public.student_login_start(maatram_id text, email text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare s public.students; mid text := upper(trim(maatram_id)); em text := lower(trim(email)); claim boolean;
begin
  select * into s from public.students t where t.maatram_id = mid;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  select value = 'true'::jsonb into claim from public.app_settings where key = 'allow_first_email_claim';

  if em is null or em = '' then
    return jsonb_build_object('maatramId', mid, 'firstName', private.first_name(s.name),
      'status', case when s.email_id is not null then 'has_email'
                     when claim then 'needs_email' else 'no_email' end,
      'hint', case when s.email_id is not null then
        left(s.email_id, 2) || '•••' || substring(s.email_id from position('@' in s.email_id)) end);
  end if;

  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return jsonb_build_object('status', 'bad_email'); end if;
  if s.email_id is null then
    if not claim then return jsonb_build_object('status', 'no_email'); end if;
    if exists (select 1 from public.students t where lower(t.email_id) = em) then
      return jsonb_build_object('status', 'email_in_use');
    end if;
    return jsonb_build_object('status', 'ok');
  end if;

  delete from private.login_attempts where at < now() - interval '1 day';
  if (select count(*) from private.login_attempts a
      where a.maatram_id = mid and a.at > now() - interval '15 minutes') >= 8 then
    return jsonb_build_object('status', 'too_many');
  end if;
  if lower(s.email_id) <> em then
    insert into private.login_attempts (maatram_id) values (mid);
    return jsonb_build_object('status', 'wrong_email');
  end if;
  return jsonb_build_object('status', 'ok');
end $$;

-- Step 2, after the emailed code was accepted: joins this account to the student.
create or replace function public.link_student(maatram_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.students; me public.profiles; em text; mid text := upper(trim(maatram_id));
begin
  select lower(u.email) into em from auth.users u where u.id = auth.uid() and u.email_confirmed_at is not null;
  if em is null then raise exception 'Verify your email first.' using errcode = '42501'; end if;
  select * into me from public.profiles p where p.id = auth.uid();
  select * into s from public.students t where t.maatram_id = mid for update;
  if not found then perform private.fail('This Maatram ID is not registered.'); end if;
  if me.student_id = mid then return; end if;
  if me.student_id is not null then
    perform private.fail('This email already belongs to another Maatram ID.');
  end if;
  if s.email_id is null then
    if not coalesce((select value = 'true'::jsonb from public.app_settings where key = 'allow_first_email_claim'), false) then
      perform private.fail('No email is on file for this ID. Please contact the Maatram team.');
    end if;
    if exists (select 1 from public.students t where lower(t.email_id) = em) then
      perform private.fail('This email already belongs to another Maatram ID.');
    end if;
  elsif lower(s.email_id) <> em then
    raise exception 'This email does not match the Maatram ID.' using errcode = '42501';
  end if;
  update public.profiles p set student_id = null where p.student_id = mid;
  update public.students t set email_id = em, updated_at = now() where t.maatram_id = mid;
  update public.profiles p set student_id = mid, full_name = s.name, verification = 'approved',
    review_note = '', reviewed_at = now() where p.id = auth.uid();
end $$;

-- Everything on a student record is read-only to the student except the phone
-- number here and the email (changed through a code sent to the new address).
create or replace function public.update_my_phone(phone text) returns text
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_member(); d text := regexp_replace(coalesce(phone, ''), '\D', '', 'g'); sid text;
begin
  if length(d) = 12 and d like '91%' then d := substr(d, 3); end if;
  if d !~ '^[6-9]\d{9}$' then perform private.fail('Enter a valid 10-digit mobile number.'); end if;
  d := '+91' || d;
  select student_id into sid from public.profiles where id = uid;
  if sid is not null then
    update public.students set phone_number = d, updated_at = now() where maatram_id = sid;
  end if;
  update public.profiles p set phone = d where p.id = uid;
  return d;
end $$;

create or replace function public.set_available(available boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.profiles p set available = set_available.available where p.id = private.require_member();
end $$;

-- Whether an email is free, so the app can say so before sending a code.
create or replace function public.email_available(email text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_member();
  return not exists (select 1 from auth.users u where lower(u.email) = lower(trim(email_available.email)))
     and not exists (select 1 from public.students s where lower(s.email_id) = lower(trim(email_available.email)));
end $$;

create or replace function public.review_volunteer(volunteer uuid, approve boolean, note text default '') returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_admin();
  if approve and exists (select 1 from public.profiles where id = volunteer and id_doc_path is null) then
    perform private.fail('This volunteer has not uploaded an ID proof yet.');
  end if;
  update public.profiles
     set verification = case when approve then 'approved' else 'rejected' end,
         review_note = left(coalesce(note, ''), 300), reviewed_by = auth.uid(), reviewed_at = now()
   where id = volunteer and role = 'volunteer' and student_id is null;
  if not found then perform private.fail('Volunteer not found.'); end if;
  if approve then
    perform private.notify(volunteer, 'Your profile is verified. Welcome to Maatram!', '/opportunities');
  end if;
end $$;

-- =====================================================================
-- 4. Volunteer functions
-- =====================================================================

-- Everything the volunteer screens show, in one call.
create or replace function public.my_snapshot() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_member(); me private.people; s public.students; p public.profiles;
  hrs numeric; evs int; tot jsonb; rk int; board jsonb;
begin
  perform private.settle();
  select * into me from private.people where id = uid;
  select * into p from public.profiles where id = uid;
  select * into s from public.students where maatram_id = p.student_id;
  select me.base_hours + coalesce(sum(hours), 0), me.base_events + count(*) into hrs, evs
    from private.hours where user_id = uid;

  select count(*) + 1 into rk from private.board b where b.alltime > hrs;
  select jsonb_build_object('volunteers', count(*) filter (where alltime > 0), 'hours', round(sum(alltime)),
    'events', (select count(*) from public.events where ends_at <= now() and not cancelled),
    'points', round(sum(alltime) * 10)) into tot from private.board;
  -- The leaders of each period, plus me.
  select jsonb_agg(jsonb_build_object('id', code, 'role', role, 'city', city, 'hours', month,
      'weekly', week, 'allTime', alltime, 'category', category, 'contribution', note,
      'me', board_uid is not distinct from uid) order by alltime desc, key) into board
    from (
      (select * from private.board order by alltime desc, key limit 30)
      union (select * from private.board where month > 0 order by month desc, key limit 30)
      union (select * from private.board where week > 0 order by week desc, key limit 30)
      union (select * from private.board where board_uid = uid)) x;

  return jsonb_build_object(
    'student', jsonb_build_object(
      'name', me.name, 'firstName', split_part(me.name, ' ', 1), 'maatramId', me.maatram_id,
      'category', me.member_type, 'college', me.college, 'department', coalesce(s.department, ''),
      'academicPeriod', coalesce(s.academic_period, ''), 'year', coalesce(s.year, ''),
      'nativeLocation', coalesce(s.native_location, me.location), 'collegeLocation', coalesce(s.college_location, me.location),
      'phone', nullif(me.phone, ''), 'email', p.email, 'isStudent', p.student_id is not null, 'available', p.available,
      'activities', coalesce(to_jsonb(s.activities), '[]'), 'recognition', coalesce(s.recognition, '')),
    'stats', jsonb_build_object('volunteerHours', hrs, 'contributed', evs, 'impactPoints', round(hrs * 10),
      'goalHours', 50 * (floor(hrs / 50) + 1), 'completedHours', hrs,
      'progress', floor(100 * hrs / (50 * (floor(hrs / 50) + 1))), 'rank', rk,
      'hoursToTop3', greatest(0, ceil(coalesce((select alltime from private.board order by alltime desc offset 2 limit 1), 0) - hrs))),
    'opportunities', (select coalesce(jsonb_agg(private.event_json(e) order by e.starts_at), '[]')
      from public.events e where not e.cancelled and (e.ends_at > now() or exists (
        select 1 from public.registrations r where r.event_id = e.id and r.user_id = uid and r.status = 'confirmed'))),
    'registrations', (select coalesce(jsonb_object_agg(event_id, jsonb_build_object('status', status, 'promoted', promoted)), '{}')
      from public.registrations where user_id = uid and status in ('confirmed', 'waitlisted')),
    'attended', (select coalesce(jsonb_agg(event_id), '[]') from public.attendance where user_id = uid),
    'communities', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'category', c.category,
        'members', (select count(*) from public.registrations r where r.event_id = c.event_id and r.status = 'confirmed'),
        'active', coalesce('Active ' || private.ago((select max(created_at) from public.messages m where m.community_id = c.id)), 'New community'),
        'image', e.image, 'eventId', c.event_id) order by e.starts_at), '[]')
      from public.communities c join public.events e on e.id = c.event_id
      where not e.cancelled and (e.ends_at > now() or exists (select 1 from public.registrations r
        where r.event_id = e.id and r.user_id = uid and r.status = 'confirmed'))),
    'fairTurn', jsonb_build_object('myCredits', private.credits(uid),
      'myLastServed', coalesce((select private.ist(max(updated_at), 'Mon DD') from public.registrations
        where user_id = uid and status = 'confirmed'), 'Not yet'),
      'history', (select coalesce(jsonb_agg(jsonb_build_object('event', coalesce(e.name, 'Event'),
          'date', private.ist(l.at, 'Mon DD'), 'note', l.note, 'credit', l.delta) order by l.id desc), '[]')
        from public.credit_ledger l left join public.events e on e.id = l.event_id where l.user_id = uid),
      -- Names are shortened: the queue is visible to everyone waiting.
      'waitlists', (select coalesce(jsonb_object_agg(event_id, q), '{}') from (
        select r.event_id, jsonb_agg(jsonb_build_object('name', split_part(pe.name, ' ', 1), 'credits', private.credits(r.user_id),
            'level', (array['Explorer', 'Field Verifier', 'Mock Interviewer', 'Panelist', 'Mentor'])[(private.trust(r.user_id) ->> 'level')::int + 1],
            'me', r.user_id = uid)
          order by private.credits(r.user_id) desc, r.updated_at, r.user_id) as q
        from public.registrations r join private.people pe on pe.id = r.user_id
        join public.events e on e.id = r.event_id and e.starts_at > now()
        where r.status = 'waitlisted' group by r.event_id) w)),
    'trust', private.trust(uid),
    'impact', jsonb_build_object('totals', tot, 'position', rk, 'hours', hrs, 'contributors', coalesce(board, '[]')),
    'history', (select coalesce(jsonb_agg(jsonb_build_object('event', h.name, 'category', h.category, 'date', private.ist(h.starts_at, 'Mon DD, YYYY'),
        'location', h.location, 'hours', h.hours, 'verified', h.verified, 'image', e.image) order by h.starts_at desc), '[]')
      from private.hours h join public.events e on e.id = h.event_id where h.user_id = uid),
    'certificates', (select coalesce(jsonb_agg(jsonb_build_object('event', e.name, 'date', private.ist(t.sent_at, 'Mon DD, YYYY'),
        'code', 'CERT-' || t.id) order by t.id desc), '[]')
      from public.thank_notes t join public.events e on e.id = t.event_id where t.user_id = uid),
    'notifications', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'text', text, 'link', link, 'read', read,
        'time', private.ago(created_at)) order by id desc), '[]')
      from (select * from public.notifications where user_id = uid order by id desc limit 30) n));
end $$;

create or replace function public.register_event(event_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_member(); e public.events; st text;
begin
  -- The lock makes simultaneous sign-ups queue, so capacity can't be exceeded.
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

-- Leaves an event or its reserve list; a freed slot goes to the next in line.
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

create or replace function public.community_feed(community_id text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_member(); cid text := community_id;
begin
  if not private.in_community(cid) then
    raise exception 'Register for this event to open its community.' using errcode = '42501';
  end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'id', m.id::text, 'sender', coalesce(m.desk, p.name, 'Former member'), 'mine', m.sender_id = uid,
      'role', case when p.role = 'admin' then 'Admin' else 'Volunteer' end,
      'avatar', case when m.desk is not null then '/assets/brand/maatram-foundation-logo.png'
                     else coalesce(p.avatar, '/assets/dashboard/avatar-generic.png') end,
      'time', private.ist(m.created_at, 'FMHH12:MI AM'), 'date', private.ist(m.created_at, 'Mon DD'),
      'type', m.type, 'text', m.text, 'pinned', m.pinned)
      || case when m.type = 'poll' then jsonb_build_object('poll', m.payload || jsonb_build_object(
          'options', (select jsonb_agg(o || jsonb_build_object('votes',
              (select count(*) from public.poll_votes v where v.message_id = m.id and v.option_id = o ->> 'id')) order by n)
            from jsonb_array_elements(m.payload -> 'options') with ordinality t(o, n)),
          'totalVotes', (select count(*) from public.poll_votes v where v.message_id = m.id),
          'userVoted', (select coalesce(jsonb_agg(v.option_id), '[]') from public.poll_votes v
                        where v.message_id = m.id and v.user_id = uid)))
        when m.payload <> '{}' then jsonb_build_object(m.type, m.payload) else '{}' end
      order by m.id), '[]')
    from (select * from public.messages where messages.community_id = cid order by id desc limit 200) m
    left join private.people p on p.id = m.sender_id);
end $$;

-- First names only: members don't need each other's full details.
create or replace function public.community_members(community_id text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_variable
begin
  perform private.require_member();
  if not private.in_community(community_id) then return '[]'; end if;
  return (select coalesce(jsonb_agg(x order by x ->> 'role', x ->> 'name'), '[]') from (
    select jsonb_build_object('name', private.first_name(p.name), 'role', p.member_type, 'avatar', p.avatar, 'me', p.id = auth.uid()) as x
    from public.communities c join public.registrations r on r.event_id = c.event_id and r.status = 'confirmed'
    join private.people p on p.id = r.user_id where c.id = community_id limit 300) m);
end $$;

create or replace function public.send_message(community_id text, type text, text text default '', payload jsonb default '{}') returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member(); adm boolean := private.is_admin(); pl jsonb := coalesce(payload, '{}'); d text;
begin
  if not private.in_community(community_id) then
    raise exception 'Register for this event to open its community.' using errcode = '42501';
  end if;
  if type in ('announcement', 'meeting', 'poll') and not adm then
    raise exception 'Only admins can post this.' using errcode = '42501';
  end if;
  if type = 'text' and trim(text) = '' then perform private.fail('Write a message first.'); end if;
  if type in ('media', 'voice', 'file') and not private.own_file('community', pl ->> 'path', uid) then
    perform private.fail('The file was not uploaded. Please try again.');
  end if;
  if type = 'poll' then
    if jsonb_typeof(pl -> 'options') is distinct from 'array' or jsonb_array_length(pl -> 'options') not between 2 and 10
       or coalesce(trim(pl ->> 'question'), '') = '' then
      perform private.fail('A poll needs a question and 2 to 10 options.');
    end if;
    pl := jsonb_build_object('question', pl ->> 'question', 'multiple', coalesce((pl ->> 'multiple')::boolean, false),
      'options', (select jsonb_agg(jsonb_build_object('id', 'o' || n, 'text', left(o #>> '{}', 120)) order by n)
                  from jsonb_array_elements(pl -> 'options') with ordinality t(o, n)));
  end if;
  if (select count(*) from public.messages m where m.sender_id = uid and m.created_at > now() - interval '10 seconds') >= 8 then
    perform private.fail('You are sending messages too quickly.');
  end if;
  if adm then d := nullif(pl ->> 'desk', ''); end if;
  insert into public.messages (community_id, sender_id, desk, type, text, payload, pinned)
    values (community_id, uid, d, type, left(trim(text), 2000), pl - 'desk' - 'pinned',
            adm and coalesce((pl ->> 'pinned')::boolean, false));
end $$;

create or replace function public.vote_poll(message_id bigint, option_id text) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member(); m public.messages;
begin
  select * into m from public.messages x where x.id = message_id and x.type = 'poll' for update;
  if not found or not private.in_community(m.community_id) then perform private.fail('This poll is not available.'); end if;
  if not exists (select 1 from jsonb_array_elements(m.payload -> 'options') o where o ->> 'id' = option_id) then
    perform private.fail('That option does not exist.');
  end if;
  if not (m.payload ->> 'multiple')::boolean then
    delete from public.poll_votes v where v.message_id = m.id and v.user_id = uid;
  end if;
  insert into public.poll_votes values (m.id, option_id, uid) on conflict do nothing;
end $$;

-- The distance is worked out here, not in the app.
create or replace function public.mark_attendance(event_id text, lat float8, lng float8, accuracy float8) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member(); e public.events; d int; t timestamptz;
begin
  select * into e from public.events v where v.id = event_id;
  if not found or e.cancelled then perform private.fail('This event is no longer available.'); end if;
  if not exists (select 1 from public.registrations r where r.event_id = e.id and r.user_id = uid and r.status = 'confirmed') then
    perform private.fail('You are not registered for this event.');
  end if;
  select a.marked_at, a.distance_m into t, d from public.attendance a where a.event_id = e.id and a.user_id = uid;
  if t is null then
    if e.lat is null or e.lng is null then
      perform private.fail('The organiser has not set the event location yet.');
    end if;
    if now() < coalesce(e.attendance_from, e.starts_at - interval '1 hour') then
      perform private.fail('Attendance opens at ' || private.ist(coalesce(e.attendance_from, e.starts_at - interval '1 hour'), 'Mon DD, FMHH12:MI AM') || '.');
    end if;
    if now() > coalesce(e.attendance_until, e.ends_at) then perform private.fail('Attendance has closed for this event.'); end if;
    if accuracy is null or accuracy > 150 then
      perform private.fail('Your GPS signal is too weak. Move outdoors and try again.');
    end if;
    d := private.distance_m(e.lat, e.lng, lat, lng);
    if d is null then perform private.fail('Your location could not be read.'); end if;
    if d > e.radius_m then
      perform private.fail('You are ' || case when d >= 1000 then round(d / 1000.0, 1) || ' km' else d || ' m' end
        || ' from the event. You need to be within ' || e.radius_m || ' m.');
    end if;
    insert into public.attendance (event_id, user_id, lat, lng, accuracy_m, distance_m)
      values (e.id, uid, lat, lng, accuracy, d) on conflict do nothing;
    t := now();
  end if;
  return jsonb_build_object('distance', d, 'radius', e.radius_m, 'markedAt', private.ist(t, 'FMHH12:MI AM'));
end $$;

create or replace function public.submit_proof(event_id text, photos jsonb, notes text default '') returns text
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member(); e public.events; ph jsonb; d int; worst int := 0; need int; pid bigint;
begin
  select * into e from public.events v where v.id = event_id;
  if not found then perform private.fail('This event is no longer available.'); end if;
  if not exists (select 1 from public.attendance a where a.event_id = e.id and a.user_id = uid) then
    perform private.fail('Mark your attendance before uploading proof.');
  end if;
  if e.lat is null then perform private.fail('The organiser has not set the event location yet.'); end if;
  need := coalesce((e.proof_rules ->> 'photos')::int, 1);
  if jsonb_typeof(photos) is distinct from 'array' or jsonb_array_length(photos) < need or jsonb_array_length(photos) > 10 then
    perform private.fail('Add at least ' || need || ' photo(s), and at most 10.');
  end if;
  for ph in select * from jsonb_array_elements(photos) loop
    if not private.own_file('proofs', ph ->> 'path', uid) then
      perform private.fail('A photo was not uploaded. Please try again.');
    end if;
    d := private.distance_m(e.lat, e.lng, (ph ->> 'lat')::float8, (ph ->> 'lng')::float8);
    if d is null then perform private.fail('Every photo needs a GPS location.'); end if;
    worst := greatest(worst, d);
  end loop;
  insert into public.proofs (event_id, user_id, photos, notes, distance_m, within_radius)
    values (e.id, uid, photos, left(coalesce(notes, ''), 500), worst, worst <= e.radius_m) returning id into pid;
  return 'PRF-' || pid;
exception when unique_violation then
  perform private.fail('You already submitted a proof for this event.');
  return null;
end $$;

create or replace function public.submit_fund_request(request jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_member(); eid text; rid bigint; f text; files text[];
begin
  select r.event_id into eid from public.registrations r join public.events e on e.id = r.event_id
    where r.user_id = uid and r.status = 'confirmed' and (request ->> 'eventId' is null or r.event_id = request ->> 'eventId')
    order by abs(extract(epoch from e.starts_at - now())) limit 1;
  if eid is null then perform private.fail('Register for an event before requesting funds.'); end if;
  select array_agg(x) into files from jsonb_array_elements_text(request -> 'receipts') x;
  if files is null then perform private.fail('Attach at least one bill or proof.'); end if;
  foreach f in array files loop
    if not private.own_file('receipts', f, uid) then perform private.fail('A bill was not uploaded. Please try again.'); end if;
  end loop;
  insert into public.fund_requests (event_id, user_id, title, description, amount, category, payment, upi_id, bank_account, ifsc, receipts)
  values (eid, uid, request ->> 'title', request ->> 'description', (request ->> 'amount')::numeric, request ->> 'category',
    request ->> 'payment',
    case when request ->> 'payment' = 'UPI' then request ->> 'upi' end,
    case when request ->> 'payment' <> 'UPI' then request ->> 'bankAccount' end,
    case when request ->> 'payment' <> 'UPI' then request ->> 'ifsc' end, files) returning id into rid;
  return 'FND-' || rid;
exception when check_violation or not_null_violation or invalid_text_representation or numeric_value_out_of_range then
  perform private.fail('Please check the amount and payment details.');
  return null;
end $$;

create or replace function public.submit_feedback(event_id text, rating int, tags text[], text text) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member();
begin
  if not exists (select 1 from public.registrations r where r.event_id = event_id and r.user_id = uid and r.status = 'confirmed') then
    perform private.fail('You are not registered for this event.');
  end if;
  insert into public.feedback as f (event_id, user_id, rating, tags, text)
    values (event_id, uid, rating, coalesce(tags, '{}'), left(coalesce(text, ''), 1000))
    on conflict on constraint feedback_event_id_user_id_key
    do update set rating = excluded.rating, tags = excluded.tags, text = excluded.text, created_at = now();
end $$;

create or replace function public.report_issue(event_id text, category text, priority text, description text) returns text
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member(); rid bigint; a uuid; ev text;
begin
  select e.name into ev from public.registrations r join public.events e on e.id = r.event_id
    where r.event_id = event_id and r.user_id = uid and r.status = 'confirmed';
  if ev is null then perform private.fail('You are not registered for this event.'); end if;
  if trim(coalesce(description, '')) = '' then perform private.fail('Describe the issue.'); end if;
  insert into public.issue_reports (event_id, user_id, category, priority, description)
    values (event_id, uid, left(category, 60), priority, left(trim(description), 1000)) returning id into rid;
  for a in select id from public.profiles where role = 'admin' loop
    perform private.notify(a, priority || ' issue at ' || ev || ': ' || left(trim(description), 120), '/admin/community/' || event_id);
  end loop;
  return 'REP-' || rid;
end $$;

-- Real statuses for the Action Centre of one community.
create or replace function public.action_centre(event_id text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member(); e public.events;
begin
  select * into e from public.events v where v.id = event_id;
  if not found then perform private.fail('This event is no longer available.'); end if;
  return jsonb_build_object(
    'event', private.event_json(e),
    'attendanceOpen', not e.cancelled and e.lat is not null
      and now() between coalesce(e.attendance_from, e.starts_at - interval '1 hour') and coalesce(e.attendance_until, e.ends_at),
    'attendanceFrom', private.ist(coalesce(e.attendance_from, e.starts_at - interval '1 hour'), 'Mon DD, FMHH12:MI AM'),
    'attendance', (select jsonb_build_object('markedAt', private.ago(a.marked_at), 'distance', a.distance_m)
      from public.attendance a where a.event_id = e.id and a.user_id = uid),
    'markedCount', (select count(*) from public.attendance a where a.event_id = e.id),
    'proofRules', e.proof_rules,
    'proof', (select jsonb_build_object('id', 'PRF-' || p.id, 'status', p.status, 'reason', p.rejection_reason,
        'submittedAt', private.ago(p.submitted_at), 'photos', p.photos)
      from public.proofs p where p.event_id = e.id and p.user_id = uid order by p.id desc limit 1),
    'funds', (select coalesce(jsonb_agg(jsonb_build_object('id', 'FND-' || f.id, 'title', f.title, 'amount', f.amount,
        'category', f.category, 'description', f.description, 'payment', f.payment, 'status', f.status,
        'reason', f.rejection_reason, 'submittedAt', private.ago(f.submitted_at)) order by f.id desc), '[]')
      from public.fund_requests f where f.event_id = e.id and f.user_id = uid),
    'issues', (select coalesce(jsonb_agg(jsonb_build_object('id', 'REP-' || i.id, 'category', i.category, 'priority', i.priority,
        'description', i.description, 'time', private.ago(i.created_at)) order by i.id desc), '[]')
      from public.issue_reports i where i.event_id = e.id and i.user_id = uid),
    'feedback', (select jsonb_build_object('rating', f.rating, 'text', f.text, 'replies',
        (select coalesce(jsonb_agg(jsonb_build_object('text', r.text, 'time', private.ago(r.created_at)) order by r.id), '[]')
         from public.feedback_replies r where r.feedback_id = f.id))
      from public.feedback f where f.event_id = e.id and f.user_id = uid),
    'thankNote', (select jsonb_build_object('code', 'CERT-' || t.id, 'time', private.ago(t.sent_at))
      from public.thank_notes t where t.event_id = e.id and t.user_id = uid),
    'hours', (select h.hours from private.hours h where h.event_id = e.id and h.user_id = uid));
end $$;

create or replace function public.mark_notifications_read() returns void
language sql security definer set search_path = '' as $$
  update public.notifications set read = true where user_id = auth.uid() and not read;
$$;

-- The volunteer's applicants to visit. Unassigned cases of an event are handed
-- out five at a time when a registered volunteer opens the list.
create or replace function public.my_cases(event_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member();
begin
  if not exists (select 1 from public.registrations r where r.event_id = event_id and r.user_id = uid and r.status = 'confirmed') then
    perform private.fail('You are not registered for this event.');
  end if;
  if not exists (select 1 from public.verification_cases c where c.event_id = event_id and c.assigned_to = uid) then
    update public.verification_cases c set assigned_to = uid where c.id in (
      select x.id from public.verification_cases x where x.event_id = event_id and x.assigned_to is null
      order by x.id limit 5 for update skip locked);
  end if;
  return (select coalesce(jsonb_agg(c.details || jsonb_build_object('id', c.id, 'applicationNo', c.id, 'status', c.status,
      'verifiedNotes', nullif(c.notes, ''), 'report', c.report) order by c.id), '[]')
    from public.verification_cases c where c.event_id = event_id and c.assigned_to = uid);
end $$;

create or replace function public.update_case(case_id text, status text, notes text default '', report jsonb default '{}') returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_member(); f text;
begin
  if status = 'Submitted' and jsonb_array_length(coalesce(report -> 'photos', '[]')) not between 1 and 6 then
    perform private.fail('Add at least one photo of the visit.');
  end if;
  for f in select jsonb_array_elements_text(coalesce(report -> 'photos', '[]')) loop
    if not private.own_file('proofs', f, uid) then
      perform private.fail('A photo was not uploaded. Please try again.');
    end if;
  end loop;
  update public.verification_cases c set status = status, notes = left(coalesce(nullif(notes, ''), c.notes), 2000),
      report = case when coalesce(report, '{}') = '{}' then c.report else report end, updated_at = now()
    where c.id = case_id and (c.assigned_to = uid or private.is_admin())
      and (c.status <> 'Submitted' or private.is_admin());
  if not found then perform private.fail('This case is not assigned to you, or was already submitted.'); end if;
exception when check_violation then perform private.fail('Unknown status.');
end $$;

-- =====================================================================
-- 5. Admin functions
-- =====================================================================

create or replace function public.admin_publish_event(event jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); eid text; nm text := trim(event ->> 'name');
begin
  if (event ->> 'startsAt')::timestamptz <= now() then perform private.fail('Choose a start time in the future.'); end if;
  eid := trim(both '-' from left(regexp_replace(lower(nm), '[^a-z0-9]+', '-', 'g'), 50)) || '-' || substr(md5(random()::text), 1, 5);
  insert into public.events (id, name, category, description, location, lat, lng, starts_at, ends_at, capacity, image, tags, guide, created_by)
  values (eid, nm, event ->> 'category', coalesce(event ->> 'description', ''), event ->> 'location',
    (event ->> 'lat')::float8, (event ->> 'lng')::float8,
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

create or replace function public.admin_open_attendance(event_id text, lat float8, lng float8, radius int,
  opens timestamptz, closes timestamptz, announcement text) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare cid text; uid uuid := private.require_admin();
begin
  if lat is null or lng is null then perform private.fail('The event location could not be found on the map.'); end if;
  if closes <= opens or closes <= now() then perform private.fail('Choose a closing time after the opening time, in the future.'); end if;
  update public.events e set lat = lat, lng = lng, radius_m = radius, attendance_from = opens, attendance_until = closes
    where e.id = event_id and not e.cancelled;
  if not found then perform private.fail('This event is no longer available.'); end if;
  select c.id into cid from public.communities c where c.event_id = event_id;
  insert into public.messages (community_id, sender_id, desk, type, text, pinned)
    values (cid, uid, 'Attendance Coordinator', 'announcement', left(announcement, 2000), true);
exception when check_violation then perform private.fail('The radius must be between 20 m and 5 km.');
end $$;

create or replace function public.admin_set_proof_rules(event_id text, photos int, announcement text) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_admin(); cid text;
begin
  if photos not between 1 and 10 then perform private.fail('Ask for 1 to 10 photos.'); end if;
  update public.events e set proof_rules = jsonb_build_object('photos', photos, 'text', left(announcement, 1000)) where e.id = event_id;
  select c.id into cid from public.communities c where c.event_id = event_id;
  if cid is null then perform private.fail('This event is no longer available.'); end if;
  insert into public.messages (community_id, sender_id, desk, type, text)
    values (cid, uid, 'Proof Verification Desk', 'announcement', left(announcement, 2000));
end $$;

create or replace function public.admin_review(kind text, id bigint, approve boolean, reason text default '') returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_admin(); who uuid; eid text; st text := case when approve then 'approved' else 'rejected' end; ev text;
begin
  if not approve and trim(coalesce(reason, '')) = '' then perform private.fail('Give a reason so the volunteer knows what to fix.'); end if;
  if kind = 'proof' then
    update public.proofs p set status = st, rejection_reason = left(coalesce(reason, ''), 500), reviewed_by = uid, reviewed_at = now()
      where p.id = id and p.status = 'pending' returning p.user_id, p.event_id into who, eid;
  elsif kind = 'fund' then
    update public.fund_requests f set status = st, rejection_reason = left(coalesce(reason, ''), 500), reviewed_by = uid, reviewed_at = now()
      where f.id = id and f.status = 'pending' returning f.user_id, f.event_id into who, eid;
  else perform private.fail('Unknown request.'); end if;
  if who is null then perform private.fail('This was already reviewed.'); end if;
  select e.name into ev from public.events e where e.id = eid;
  perform private.notify(who, 'Your ' || case kind when 'proof' then 'photo proof' else 'fund request' end || ' for ' || ev || ' was ' || st
    || case when approve then '.' else ': ' || left(reason, 200) end, '/community/' || eid || '/chat?tab=action');
end $$;

create or replace function public.admin_reply_feedback(feedback_id bigint, text text) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare uid uuid := private.require_admin(); who uuid; eid text;
begin
  if trim(coalesce(text, '')) = '' then perform private.fail('Write a reply first.'); end if;
  select f.user_id, f.event_id into who, eid from public.feedback f where f.id = feedback_id;
  if who is null then perform private.fail('This feedback no longer exists.'); end if;
  insert into public.feedback_replies (feedback_id, admin_id, text) values (feedback_id, uid, left(trim(text), 1000));
  perform private.notify(who, 'The Maatram team replied to your feedback: ' || left(trim(text), 150), '/community/' || eid || '/chat?tab=action');
end $$;

-- Thanks everyone who attended and whose proof was approved, once each.
create or replace function public.admin_send_thank_notes(event_id text) returns int
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare n int; ev text;
begin
  perform private.require_admin();
  select e.name into ev from public.events e where e.id = event_id;
  with sent as (
    insert into public.thank_notes (event_id, user_id)
      select a.event_id, a.user_id from public.attendance a
      join public.proofs p on p.event_id = a.event_id and p.user_id = a.user_id and p.status = 'approved'
      where a.event_id = event_id on conflict do nothing returning user_id),
  told as (
    insert into public.notifications (user_id, text, link)
      select user_id, 'You received a thank-you note for ' || ev, '/community/' || event_id || '/chat?tab=action' from sent returning 1)
  select count(*) into n from told;
  return n;
end $$;

-- 1: same city with experience · 2: same city, or relevant experience · 3: everyone else.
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

create or replace function public.admin_audience(event_id text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_variable
declare e public.events;
begin
  perform private.require_admin();
  select * into e from public.events v where v.id = event_id;
  if not found then perform private.fail('This event is no longer available.'); end if;
  return (select jsonb_build_object(
    'audienceTiers', jsonb_build_array(
      jsonb_build_object('tier', 1, 'count', count(*) filter (where tier = 1), 'reachable', count(profile_id) filter (where tier = 1), 'label', 'Best match – nearby and experienced.'),
      jsonb_build_object('tier', 2, 'count', count(*) filter (where tier = 2), 'reachable', count(profile_id) filter (where tier = 2), 'label', 'Good match – nearby or relevant experience.'),
      jsonb_build_object('tier', 3, 'count', count(*) filter (where tier = 3), 'reachable', count(profile_id) filter (where tier = 3), 'label', 'Wider reach – the rest of the community.')),
    'matchingInsights', jsonb_build_object(
      'location', (select round(100.0 * count(*) filter (where position(lower(s.location) in lower(e.location)) > 0 and s.location <> '') / greatest(count(*), 1)) from public.students s),
      'experience', (select round(100.0 * count(*) filter (where s.hours > 0) / greatest(count(*), 1)) from public.students s),
      'availability', round(100 - 100.0 * (select count(distinct r.user_id) from public.registrations r join public.events o on o.id = r.event_id
        where r.status = 'confirmed' and o.id <> e.id and o.starts_at < e.ends_at and o.ends_at > e.starts_at) / greatest(count(*), 1)),
      'relevance', round(100.0 * count(*) filter (where tier < 3) / greatest(count(*), 1))))
    from private.audience(event_id));
end $$;

-- Sends an in-app notification to everyone in the tier who has signed in.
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

-- A page of the roster for the Volunteers screens.
create or replace function public.admin_students(query text default '', filter text default 'all', page_size int default 30, skip int default 0, member text default '') returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare q text := '%' || replace(replace(lower(trim(coalesce(query, ''))), '%', '\%'), '_', '\_') || '%';
begin
  perform private.require_admin();
  return (
    with m as (
      select s.*, p.id as uid, coalesce(h.hours, 0) as live, coalesce(h.n, 0) as live_n
      from public.students s left join public.profiles p on p.student_id = s.maatram_id
      left join (select user_id, sum(hours) as hours, count(*) as n from private.hours group by 1) h on h.user_id = p.id
      where (lower(s.name) like q or lower(s.maatram_id) like q or lower(s.location) like q or lower(s.college) like q or lower(coalesce(s.email_id, '')) like q)
        and (member = '' or s.member_type = member)
        and case filter when 'active' then p.id is not null when 'volunteered' then s.hours > 0 or h.n > 0
                        when 'non' then s.hours = 0 and h.n is null when 'top' then s.hours >= 120 else true end)
    select jsonb_build_object('total', (select count(*) from m), 'rows', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', maatram_id, 'name', name, 'status', member_type, 'location', location, 'org', college,
        'email', email_id, 'phone', phone_number, 'activities', cardinality(activities) + live_n, 'activityNames', to_jsonb(activities),
        'events', cardinality(activities) + live_n, 'hours', hours + live, 'recognition', recognition,
        'department', department, 'year', year, 'signedIn', uid is not null,
        'volunteered', hours + live > 0, 'top', hours + live >= 120, 'pending', false) order by hours + live desc, maatram_id), '[]')
      from (select * from m order by hours + live desc, maatram_id limit least(greatest(page_size, 1), 5000) offset greatest(skip, 0)) x)));
end $$;

-- One roster member, with the events done in the app.
create or replace function public.admin_student(maatram_id text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare s public.students; uid uuid; d jsonb;
begin
  perform private.require_admin();
  select * into s from public.students t where t.maatram_id = upper(trim(admin_student.maatram_id));
  if not found then return null; end if;
  select p.id into uid from public.profiles p where p.student_id = s.maatram_id;
  select jsonb_build_object('n', count(*), 'hours', coalesce(sum(h.hours), 0)) into d from private.hours h where h.user_id = uid;
  return jsonb_build_object('id', s.maatram_id, 'name', s.name, 'status', s.member_type, 'location', s.location, 'org', s.college,
    'email', s.email_id, 'phone', s.phone_number, 'department', s.department, 'year', s.year, 'recognition', s.recognition,
    'activityNames', to_jsonb(s.activities), 'signedIn', uid is not null,
    'available', coalesce((select p.available from public.profiles p where p.id = uid), true),
    'joined', (select private.ist(p.created_at, 'Mon DD, YYYY') from public.profiles p where p.id = uid),
    'activities', cardinality(s.activities) + (d ->> 'n')::int, 'events', cardinality(s.activities) + (d ->> 'n')::int,
    'hours', s.hours + (d ->> 'hours')::numeric, 'volunteered', s.hours + (d ->> 'hours')::numeric > 0,
    'recent', (select coalesce(jsonb_agg(jsonb_build_object('name', e.name, 'date', private.ist(e.starts_at, 'Mon DD, YYYY'),
        'location', split_part(e.location, ',', 1), 'image', e.image,
        'status', case when e.ends_at <= now() then 'Completed' else 'Upcoming' end) order by e.starts_at desc), '[]')
      from public.registrations r join public.events e on e.id = r.event_id
      left join public.attendance a on a.event_id = e.id and a.user_id = uid
      where r.user_id = uid and r.status = 'confirmed' and not e.cancelled and (e.ends_at > now() or a.user_id is not null)));
end $$;

-- An in-app notification to one student.
create or replace function public.admin_message_student(maatram_id text, text text) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid;
begin
  perform private.require_admin();
  if trim(coalesce(text, '')) = '' then perform private.fail('Write a message first.'); end if;
  select p.id into uid from public.profiles p where p.student_id = upper(trim(admin_message_student.maatram_id));
  if uid is null then perform private.fail('This student has not signed in to the app yet, so they cannot receive it.'); end if;
  perform private.notify(uid, 'Message from Maatram: ' || left(trim(text), 500), null);
end $$;

-- Staff can fill in or correct contact details. Once a student has signed in,
-- only the student can change the email, because it is how they sign in.
create or replace function public.admin_update_contact(maatram_id text, email text, phone text) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.students; em text := nullif(lower(trim(coalesce(email, ''))), '');
  ph text := regexp_replace(coalesce(phone, ''), '\D', '', 'g');
begin
  perform private.require_admin();
  select * into s from public.students t where t.maatram_id = upper(trim(admin_update_contact.maatram_id)) for update;
  if not found then perform private.fail('This Maatram ID is not registered.'); end if;
  if em is not null and em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then perform private.fail('Enter a valid email.'); end if;
  if length(ph) = 12 and ph like '91%' then ph := substr(ph, 3); end if;
  if ph <> '' and ph !~ '^[6-9]\d{9}$' then perform private.fail('Enter a valid 10-digit mobile number.'); end if;
  if em is distinct from lower(s.email_id) then
    if exists (select 1 from public.profiles p where p.student_id = s.maatram_id) then
      perform private.fail('This student already signs in with that email. Only they can change it, from their profile.');
    end if;
    if exists (select 1 from public.students t where lower(t.email_id) = em) then
      perform private.fail('This email already belongs to another Maatram ID.');
    end if;
  end if;
  update public.students t set email_id = em, phone_number = case when ph = '' then null else '+91' || ph end, updated_at = now()
    where t.maatram_id = s.maatram_id;
  update public.profiles p set phone = case when ph = '' then '' else '+91' || ph end where p.student_id = s.maatram_id;
end $$;

-- Attendance, proofs, funds and feedback of one event, as the review screens show them.
create or replace function public.admin_event_desk(event_id text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_variable
declare e public.events;
begin
  perform private.require_admin();
  select * into e from public.events v where v.id = event_id;
  if not found then perform private.fail('This event is no longer available.'); end if;
  return jsonb_build_object(
    'attendance', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'studentName', p.name, 'maatramId', p.maatram_id,
        'college', p.college, 'avatar', p.avatar, 'phone', p.phone, 'status', case when a.user_id is null then 'Not Marked' else 'Marked' end,
        'markedAt', private.ist(a.marked_at, 'FMHH12:MI AM'), 'distance', a.distance_m,
        'hoursContributed', coalesce((select h.hours || ' hrs' from private.hours h where h.event_id = e.id and h.user_id = p.id), '0 hrs'),
        'eventDate', private.ist(e.starts_at, 'Mon DD, YYYY')) order by a.marked_at nulls last, p.name), '[]')
      from public.registrations r join private.people p on p.id = r.user_id
      left join public.attendance a on a.event_id = r.event_id and a.user_id = r.user_id
      where r.event_id = e.id and r.status = 'confirmed'),
    'proofs', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id::text, 'studentName', p.name, 'maatramId', p.maatram_id,
        'college', p.college, 'avatar', p.avatar, 'photos', x.photos, 'submittedAt', private.ago(x.submitted_at),
        'proofType', 'GPS Geotagged Photo', 'status', x.status, 'rejectionReason', x.rejection_reason,
        'resubmissionEligible', x.status = 'rejected', 'studentNotes', x.notes,
        'adminInstructions', coalesce(e.proof_rules ->> 'text', 'Photos must be taken at the event location.'),
        'gps', jsonb_build_object('latitude', (x.photos -> 0 ->> 'lat') || '° N', 'longitude', (x.photos -> 0 ->> 'lng') || '° E',
          'locationName', coalesce(x.photos -> 0 ->> 'place', 'Unknown'), 'accuracy', coalesce(x.photos -> 0 ->> 'accuracy', '?') || ' meters',
          'distance', x.distance_m || 'm from target (Allowed: ' || e.radius_m || 'm)', 'withinRadius', x.within_radius,
          'timestamp', private.ist((x.photos -> 0 ->> 'takenAt')::timestamptz, 'DD Mon YYYY · HH12:MI:SS AM'))) order by x.id desc), '[]')
      from public.proofs x join private.people p on p.id = x.user_id where x.event_id = e.id),
    'funds', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id::text, 'studentName', p.name, 'maatramId', p.maatram_id,
        'avatar', p.avatar, 'college', p.college, 'amount', f.amount, 'purpose', f.title, 'description', f.description,
        'category', f.category, 'payment', f.payment, 'payTo', coalesce(f.upi_id, f.bank_account || ' · ' || f.ifsc),
        'receipts', to_jsonb(f.receipts), 'submittedAt', private.ago(f.submitted_at), 'status', f.status,
        'rejectionReason', f.rejection_reason) order by f.id desc), '[]')
      from public.fund_requests f join private.people p on p.id = f.user_id where f.event_id = e.id),
    'feedback', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id::text, 'studentName', p.name, 'maatramId', p.maatram_id,
        'avatar', p.avatar, 'category', case when f.rating >= 4 then 'Positive' when f.rating = 3 then 'Suggestion' else 'Issue' end,
        'rating', f.rating, 'feedbackText', trim(f.text || case when cardinality(f.tags) > 0 then ' [' || array_to_string(f.tags, ', ') || ']' else '' end),
        'submittedAt', private.ago(f.created_at), 'isReviewed', exists (select 1 from public.feedback_replies r where r.feedback_id = f.id),
        'adminReplies', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id::text, 'sender', coalesce(a.name, 'Admin'), 'role', 'Admin',
            'text', r.text, 'time', private.ago(r.created_at)) order by r.id), '[]')
          from public.feedback_replies r left join private.people a on a.id = r.admin_id where r.feedback_id = f.id)) order by f.id desc), '[]')
      from public.feedback f join private.people p on p.id = f.user_id where f.event_id = e.id),
    'issues', (select coalesce(jsonb_agg(jsonb_build_object('id', 'REP-' || i.id, 'studentName', p.name, 'category', i.category,
        'priority', i.priority, 'description', i.description, 'time', private.ago(i.created_at)) order by i.id desc), '[]')
      from public.issue_reports i join private.people p on p.id = i.user_id where i.event_id = e.id),
    'thanked', (select count(*) from public.thank_notes t where t.event_id = e.id));
end $$;

-- Dashboard, reports and community list for admins, in one call.
create or replace function public.admin_snapshot() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); months timestamptz[];
begin
  perform private.settle();
  select array_agg(m order by m) into months
    from generate_series(date_trunc('month', now()) - interval '11 months', date_trunc('month', now()), interval '1 month') m;
  return jsonb_build_object(
    'me', (select to_jsonb(p) - 'id' from private.people p where p.id = uid),
    'adminStats', jsonb_build_object(
      'activeEvents', (select count(*) from public.events where not cancelled and ends_at > now()),
      'registered', (select count(*) from public.profiles where role = 'volunteer'),
      'verified', (select count(*) from public.profiles where verification = 'approved' and role = 'volunteer'),
      'pending', (select count(*) from public.proofs where status = 'pending') + (select count(*) from public.fund_requests where status = 'pending')
        + (select count(*) from public.profiles where verification = 'pending' and role = 'volunteer' and full_name <> ''),
      'newEventsWeek', (select count(*) from public.events where created_at > now() - interval '7 days'),
      'newVolunteersWeek', (select count(*) from public.profiles where role = 'volunteer' and created_at > now() - interval '7 days')),
    'pendingActions', jsonb_build_array(
      jsonb_build_object('id', 'proofs', 'title', 'Proofs to Verify', 'icon', 'image', 'sub', 'Across all events',
        'count', (select count(*) from public.proofs where status = 'pending')),
      jsonb_build_object('id', 'funds', 'title', 'Fund Requests to Approve', 'icon', 'rupee',
        'sub', 'Total ₹' || (select to_char(coalesce(sum(amount), 0), 'FM99,99,99,990') from public.fund_requests where status = 'pending'),
        'count', (select count(*) from public.fund_requests where status = 'pending')),
      jsonb_build_object('id', 'attendance', 'title', 'Attendance to Review', 'icon', 'attendance', 'sub', 'Events in progress',
        'count', (select count(*) from public.events where not cancelled and now() between starts_at and ends_at)),
      jsonb_build_object('id', 'profiles', 'title', 'Other Volunteer Profiles', 'icon', 'profile', 'sub', 'Awaiting verification',
        'count', (select count(*) from public.profiles where verification = 'pending' and role = 'volunteer' and full_name <> ''))),
    'adminEvents', (select coalesce(jsonb_agg(private.event_json(e) || jsonb_build_object('date', private.ist(e.starts_at, 'Mon DD, YYYY'),
        'location', replace(e.location, 'Tamil Nadu', 'TN')) order by (e.ends_at <= now()), abs(extract(epoch from e.starts_at - now()))), '[]')
      from public.events e where not e.cancelled),
    'communities', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'tagline', c.tagline, 'description', c.description,
        'members', n.members, 'activeVolunteers', n.marked,
        'recentActivity', coalesce('Active ' || private.ago((select max(created_at) from public.messages m where m.community_id = c.id)), 'No messages yet'),
        'pendingProofs', (select count(*) from public.proofs x where x.event_id = e.id and x.status = 'pending'),
        'pendingFunds', (select count(*) from public.fund_requests f where f.event_id = e.id and f.status = 'pending'),
        'lat', e.lat, 'lng', e.lng, 'attendanceOpen', coalesce(now() between e.attendance_from and e.attendance_until, false), 'unreadCount', 0, 'category', c.category, 'logo', c.logo, 'eventId', e.id, 'eventName', e.name,
        'eventDate', private.ist(e.starts_at, 'Mon DD, YYYY'), 'eventTime', private.span(e.starts_at, e.ends_at), 'eventLocation', e.location,
        'eventStatus', case private.event_status(e) when 'Ongoing' then 'Live' else private.event_status(e) end,
        'eventRadius', e.radius_m || ' meters') order by (e.ends_at <= now()), abs(extract(epoch from e.starts_at - now()))), '[]')
      from public.communities c join public.events e on e.id = c.event_id,
      lateral (select (select count(*) from public.registrations r where r.event_id = e.id and r.status = 'confirmed') as members,
                      (select count(*) from public.attendance a where a.event_id = e.id) as marked) n
      where not e.cancelled),
    'volunteerCounts', (select jsonb_build_object('all', count(*), 'volunteered', count(*) filter (where hours > 0),
        'nonVolunteered', count(*) filter (where hours = 0), 'top', count(*) filter (where hours >= 120),
        'hours', sum(hours), 'colleges', count(distinct college),
        'tier1', count(*) filter (where hours >= 40), 'tier2', count(*) filter (where hours >= 15 and hours < 40),
        'tier3', count(*) filter (where hours < 15),
        'active', (select count(*) from public.profiles where student_id is not null),
        'verification', (select count(*) from public.profiles where verification = 'pending' and role = 'volunteer' and full_name <> ''))
      from public.students),
    'months', (select jsonb_agg(private.ist(m + interval '12 hours', 'Mon') order by m) from unnest(months) m),
    'monthlyHours', (select jsonb_agg(coalesce((select round(sum(h.hours)) from private.hours h where date_trunc('month', h.ends_at) = m), 0) order by m) from unnest(months) m),
    'monthlyEvents', (select jsonb_agg((select count(*) from public.events e where not e.cancelled and e.ends_at <= now() and date_trunc('month', e.ends_at) = m) order by m) from unnest(months) m),
    'monthlyFunded', (select jsonb_agg(coalesce((select round(sum(f.amount)) from public.fund_requests f where f.status = 'approved' and date_trunc('month', f.reviewed_at) = m), 0) order by m) from unnest(months) m),
    'categories', (select coalesce(jsonb_agg(jsonb_build_object('name', category, 'hours', h) order by h desc), '[]')
      from (select category, sum(hours) as h from private.hours group by 1) x),
    'completedEvents', (select count(*) from public.events where not cancelled and ends_at <= now()),
    'fundedTotal', (select coalesce(sum(amount), 0) from public.fund_requests where status = 'approved'),
    'topContributors', (select coalesce(jsonb_agg(jsonb_build_object('rank', rn, 'name', name, 'college', college, 'year', coalesce(year, member_type), 'hours', total) order by rn), '[]')
      from (select *, row_number() over (order by total desc, maatram_id) as rn from private.roster_hours where member_type = 'Student' limit 30) x),
    'topAlumni', (select coalesce(jsonb_agg(jsonb_build_object('rank', rn, 'name', name, 'batch', coalesce(academic_period, '—'), 'college', college, 'eventsLed', events, 'hours', total, 'badge', recognition) order by rn), '[]')
      from (select *, row_number() over (order by total desc, maatram_id) as rn from private.roster_hours where member_type = 'Alumni Volunteer' limit 10) x),
    'inactive', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'college', college, 'last', 'No activity yet')), '[]')
      from (select name, college from private.roster_hours where total = 0 order by maatram_id limit 8) x),
    'colleges', (select coalesce(jsonb_agg(jsonb_build_object('college', college, 'volunteers', n, 'hours', h) order by h), '[]')
      from (select college, count(*) as n, sum(total) as h from private.roster_hours where total > 0 group by 1 order by 3 limit 10) x),
    'notifications', (select coalesce(jsonb_agg(jsonb_build_object('text', text, 'link', link, 'read', read, 'time', private.ago(created_at)) order by id desc), '[]')
      from (select * from public.notifications where user_id = uid order by id desc limit 20) n),
    'broadcasts', (select coalesce(jsonb_agg(jsonb_build_object('eventId', event_id, 'tier', tier, 'matched', matched, 'delivered', delivered) order by id desc), '[]') from public.broadcasts));
end $$;

-- =====================================================================
-- 6. Access: nobody touches tables directly except where listed
-- =====================================================================

do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
revoke all on all tables in schema private from anon, authenticated;

grant select on public.profiles to authenticated;
grant update (full_name, phone, working_status, location, availability, motivation, photo_path, id_doc_path, voice_path)
  on public.profiles to authenticated;
drop policy if exists "read own profile or all as admin" on public.profiles;
create policy "read own profile or all as admin" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.is_admin()));
drop policy if exists "update own profile" on public.profiles;
create policy "update own profile" on public.profiles for update to authenticated
  using (id = (select auth.uid()) and student_id is null) with check (id = (select auth.uid()));

-- Live updates need read access; only community members receive them.
grant select on public.messages to authenticated;
drop policy if exists "members read messages" on public.messages;
create policy "members read messages" on public.messages for select to authenticated
  using (private.in_community(community_id));
grant select on public.notifications to authenticated;
drop policy if exists "read own notifications" on public.notifications;
create policy "read own notifications" on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));
do $$
begin
  alter publication supabase_realtime add table public.messages, public.notifications;
exception when duplicate_object then null;
end $$;

-- Functions: closed by default, then opened one by one.
revoke all on all functions in schema private from public, anon, authenticated;
grant execute on function private.is_admin(), private.in_community(text) to authenticated;
revoke all on all functions in schema public from public, anon, authenticated;
grant execute on function public.student_login_start(text, text) to anon, authenticated;
grant execute on function
  public.link_student(text), public.update_my_phone(text), public.email_available(text), public.set_available(boolean), public.my_snapshot(),
  public.register_event(text), public.join_waitlist(text), public.cancel_registration(text),
  public.community_feed(text), public.community_members(text), public.send_message(text, text, text, jsonb), public.vote_poll(bigint, text),
  public.mark_attendance(text, float8, float8, float8), public.submit_proof(text, jsonb, text),
  public.submit_fund_request(jsonb), public.submit_feedback(text, int, text[], text),
  public.report_issue(text, text, text, text), public.action_centre(text), public.mark_notifications_read(),
  public.my_cases(text), public.update_case(text, text, text, jsonb),
  public.review_volunteer(uuid, boolean, text), public.admin_publish_event(jsonb), public.admin_cancel_event(text),
  public.admin_open_attendance(text, float8, float8, int, timestamptz, timestamptz, text),
  public.admin_set_proof_rules(text, int, text), public.admin_review(text, bigint, boolean, text),
  public.admin_reply_feedback(bigint, text), public.admin_send_thank_notes(text), public.admin_audience(text),
  public.admin_send_broadcast(text, int), public.admin_students(text, text, int, int, text),
  public.admin_student(text), public.admin_message_student(text, text), public.admin_update_contact(text, text, text),
  public.admin_event_desk(text), public.admin_snapshot()
  to authenticated;

-- =====================================================================
-- 7. Files (all private except event pictures)
-- =====================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('verification', 'verification', false, 10485760, array['application/pdf', 'image/jpeg', 'image/png', 'image/webp', 'audio/mp4', 'audio/webm']),
  ('proofs',       'proofs',       false, 10485760, array['image/jpeg', 'image/png', 'image/webp']),
  ('receipts',     'receipts',     false, 10485760, array['application/pdf', 'image/jpeg', 'image/png', 'image/webp']),
  ('community',    'community',    false, 26214400, null),
  ('events',       'events',       true,  10485760, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Everyone uploads only into a folder named after their own account id.
drop policy if exists "upload own files" on storage.objects;
create policy "upload own files" on storage.objects for insert to authenticated with check (
  (storage.foldername(name))[1] = (select auth.uid())::text
  and (bucket_id in ('verification', 'proofs', 'receipts', 'community')
       or (bucket_id = 'events' and (select private.is_admin()))));
drop policy if exists "read own files or as admin" on storage.objects;
create policy "read own files or as admin" on storage.objects for select to authenticated using (
  bucket_id in ('verification', 'proofs', 'receipts', 'community', 'events')
  and ((storage.foldername(name))[1] = (select auth.uid())::text or (select private.is_admin())));
-- Files shared in a chat: readable by that community, via the message that shares them.
drop policy if exists "members read shared files" on storage.objects;
create policy "members read shared files" on storage.objects for select to authenticated using (
  bucket_id = 'community' and exists (
    select 1 from public.messages m where m.payload ->> 'path' = name and private.in_community(m.community_id)));

-- Maatram Volunteer Quest · emails the login code by itself after an ID is scanned.
-- Run after 0001 and 0002 in Supabase → SQL Editor. Safe to run again, and run it
-- again if you ever re-run 0001. The result of the last line says if it works.
--
-- Someone who has not signed in may only see a masked email (sa•••@gmail.com), so
-- the app cannot request the code itself. The database does it instead, by calling
-- this project's own sign-in service (Supabase Auth):
--   student_login_send    emails a one-time code to the address on the record
--   student_login_finish  checks the code and hands back the new session
-- Until this file is run, the app asks the student to type their email.

create extension if not exists http with schema extensions;

-- The two public values the app also ships with (auth_store.dart); not secrets.
-- Change them here too if the app moves to another Supabase project.
insert into public.app_settings values
  ('project_url', '"https://sxmgpbapzmxisbrazxhx.supabase.co"'),
  ('publishable_key', '"test-project-publishable-key-not-used"')
  on conflict (key) do update set value = excluded.value;

-- Codes sent lately, so that nobody can fill a student's inbox.
create table if not exists private.login_codes (
  maatram_id text not null,
  at         timestamptz not null default now()
);
create index if not exists login_codes_idx on private.login_codes (maatram_id, at);
alter table private.login_codes enable row level security;

-- Calls the sign-in service: {"code": 200, "body": {…}}, or code 0 if it could not
-- be reached (the reason is in the Postgres logs).
create or replace function private.auth_call(path text, body jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r extensions.http_response; url text; key text;
begin
  select s.value #>> '{}' into url from public.app_settings s where s.key = 'project_url';
  select s.value #>> '{}' into key from public.app_settings s where s.key = 'publishable_key';
  perform extensions.http_set_curlopt('CURLOPT_CONNECTTIMEOUT', '5');
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '15000');
  select * into r from extensions.http(('POST', url || '/auth/v1/' || path,
    array[extensions.http_header('apikey', key)], 'application/json', body::text)::extensions.http_request);
  return jsonb_build_object('code', r.status,
    'body', case when r.content_type like 'application/json%' then r.content::jsonb else '{}' end);
exception when others then
  raise warning 'Sign-in service not reached: %', sqlerrm;
  return jsonb_build_object('code', 0, 'body', jsonb_build_object('msg', sqlerrm));
end $$;

-- Emails a code to the student's address on file. Adds to student_login_start:
--   sent (a new one can be asked for after "wait" seconds) | wait (try again after
--   "wait" seconds) | busy | too_many_codes | mail_limit | no_inbox | mail_failed
create or replace function public.student_login_send(maatram_id text) returns jsonb
language plpgsql security definer set search_path = '' set statement_timeout = '25s' as $$
declare mid text := upper(trim(maatram_id)); s jsonb := public.student_login_start(maatram_id);
  em text; r jsonb; left_s int;
begin
  if s ->> 'status' <> 'has_email' then return s; end if;
  select lower(t.email_id) into em from public.students t where t.maatram_id = mid;
  -- Addresses that can never receive mail, such as those of the demo students.
  if em ~ '[@.](example|example\.(com|net|org)|test|invalid|local|localhost)$' then
    return s || '{"status": "no_inbox"}';
  end if;
  -- One request at a time per student.
  if not pg_try_advisory_xact_lock(hashtextextended('student login ' || mid, 0)) then
    return s || '{"status": "busy"}';
  end if;

  select ceil(60 - extract(epoch from now() - max(c.at))) into left_s from private.login_codes c where c.maatram_id = mid;
  if left_s > 0 then return s || jsonb_build_object('status', 'sent', 'wait', left_s); end if;
  if (select count(*) from private.login_codes c where c.maatram_id = mid and c.at > now() - interval '1 hour') >= 5 then
    return s || '{"status": "too_many_codes"}';
  end if;

  r := private.auth_call('otp', jsonb_build_object('email', em, 'create_user', true));
  if (r ->> 'code')::int = 200 then
    -- Only this student's rows, and only now: a lock held during the call above
    -- would make other students wait.
    delete from private.login_codes c where c.maatram_id = mid and c.at < now() - interval '1 hour';
    insert into private.login_codes (maatram_id) values (mid);
    return s || '{"status": "sent", "wait": 60}';
  end if;
  -- "…you can only request this after 34 seconds."
  left_s := substring(r #>> '{body,msg}' from 'after (\d+) second');
  return s || case
    when left_s is not null then jsonb_build_object('status', 'wait', 'wait', left_s + 1)
    when r #>> '{body,error_code}' = 'over_email_send_rate_limit' then '{"status": "mail_limit"}'
    when r #>> '{body,error_code}' in ('email_address_invalid', 'email_address_not_authorized') then '{"status": "no_inbox"}'
    when (r ->> 'code')::int = 429 then '{"status": "busy"}'
    else '{"status": "mail_failed"}' end;
end $$;

-- Checks the code. On success returns the session for the app to sign in with:
-- ok | wrong_code | too_many | busy | not_found | failed
create or replace function public.student_login_finish(maatram_id text, code text) returns jsonb
language plpgsql security definer set search_path = '' set statement_timeout = '25s' as $$
declare mid text := upper(trim(maatram_id)); digits text := trim(coalesce(code, '')); em text; r jsonb;
begin
  select lower(t.email_id) into em from public.students t where t.maatram_id = mid;
  if em is null then return '{"status": "not_found"}'; end if;
  if digits !~ '^\d{6,10}$' then return '{"status": "wrong_code"}'; end if;
  if not pg_try_advisory_xact_lock(hashtextextended('student login ' || mid, 0)) then return '{"status": "busy"}'; end if;

  if (select count(*) from private.login_attempts a
      where a.maatram_id = mid and a.at > now() - interval '15 minutes') >= 8 then
    return '{"status": "too_many"}';
  end if;

  r := private.auth_call('verify', jsonb_build_object('type', 'email', 'email', em, 'token', digits));
  if (r ->> 'code')::int = 200 and r #>> '{body,access_token}' is not null then
    delete from private.login_attempts a where a.maatram_id = mid;
    delete from private.login_codes c where c.maatram_id = mid;
    return jsonb_build_object('status', 'ok', 'session', r -> 'body');
  elsif (r ->> 'code')::int between 400 and 428 then
    delete from private.login_attempts a where a.maatram_id = mid and a.at < now() - interval '15 minutes';
    insert into private.login_attempts (maatram_id) values (mid);
    return '{"status": "wrong_code"}';
  end if;
  return jsonb_build_object('status', case when (r ->> 'code')::int = 429 then 'busy' else 'failed' end);
end $$;

revoke all on function private.auth_call(text, jsonb), public.student_login_send(text), public.student_login_finish(text, text)
  from public, anon, authenticated;
grant execute on function public.student_login_send(text), public.student_login_finish(text, text) to anon, authenticated;
notify pgrst, 'reload schema';

-- (Executable OTP smoke test calling private.auth_call removed for isolated test setup.)

-- =====================================================================
-- Live-only helpers: private.student_from_volunteers + student_login_start
-- =====================================================================

CREATE OR REPLACE FUNCTION private.student_from_volunteers(mid text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare j jsonb; v jsonb;
  nm text; em text; ph text; kind text;
begin
  if exists (select 1 from public.students t where t.maatram_id = mid) then return true; end if;
  if mid is null or mid = '' or to_regclass('public.volunteers') is null then return false; end if;

  execute 'select to_jsonb(v) from public.volunteers v where upper(trim(v.maatram_id::text)) = $1 limit 1'
    into v using mid;
  if v is null then return false; end if;

  select jsonb_object_agg(regexp_replace(lower(key), '[^a-z0-9]', '', 'g'), value)
    into j from jsonb_each(v) where jsonb_typeof(value) not in ('null', 'object', 'array');

  nm := nullif(trim(coalesce(j->>'name', j->>'fullname', j->>'volunteername', j->>'studentname',
          nullif(trim(coalesce(j->>'firstname', '') || ' ' || coalesce(j->>'lastname', '')), ''))), '');
  em := lower(trim(coalesce(j->>'emailid', j->>'email', j->>'mailid', j->>'emailaddress', j->>'mail')));
  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'
     or exists (select 1 from public.students t where lower(t.email_id) = em) then
    em := null;
  end if;
  ph := nullif(trim(coalesce(j->>'phonenumber', j->>'phone', j->>'mobilenumber', j->>'mobile',
          j->>'contactnumber', j->>'whatsappnumber')), '');
  kind := nullif(trim(coalesce(j->>'membertype', j->>'type', j->>'category')), '');

  insert into public.students (maatram_id, name, member_type, location, college, department,
                               year, native_location, college_location, phone_number, email_id)
  values (mid,
          left(coalesce(nm, mid), 120),
          left(coalesce(kind, 'Student'), 40),
          left(coalesce(nullif(trim(coalesce(j->>'location', j->>'city', j->>'district')), ''), ''), 80),
          left(coalesce(nullif(trim(coalesce(j->>'college', j->>'collegename', j->>'institution')), ''), ''), 160),
          left(nullif(trim(coalesce(j->>'department', j->>'course', j->>'branch')), ''), 120),
          left(nullif(trim(j->>'year'), ''), 20),
          left(nullif(trim(j->>'nativelocation'), ''), 80),
          left(nullif(trim(j->>'collegelocation'), ''), 80),
          left(ph, 20),
          em)
  on conflict (maatram_id) do nothing;
  return true;
end $function$;

revoke all on function private.student_from_volunteers(text) from public, anon, authenticated;
grant execute on function private.student_from_volunteers(text) to postgres;

create or replace function public.student_login_start(maatram_id text, email text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare s public.students; mid text := upper(trim(maatram_id)); em text := lower(trim(email)); claim boolean;
begin
  perform private.student_from_volunteers(mid);
  select * into s from public.students t where t.maatram_id = mid;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  select value = 'true'::jsonb into claim from public.app_settings where key = 'allow_first_email_claim';

  if em is null or em = '' then
    return jsonb_build_object('maatramId', mid, 'firstName', private.first_name(s.name),
      'status', case when s.email_id is not null then 'has_email'
                     when claim then 'needs_email' else 'no_email' end,
      'hint', case when s.email_id is not null then
        left(s.email_id, 2) || '•••' || substring(s.email_id from position('@' in s.email_id)) end);
  end if;

  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return jsonb_build_object('status', 'bad_email'); end if;
  if s.email_id is null then
    if not claim then return jsonb_build_object('status', 'no_email'); end if;
    if exists (select 1 from public.students t where lower(t.email_id) = em) then
      return jsonb_build_object('status', 'email_in_use');
    end if;
    return jsonb_build_object('maatramId', mid, 'firstName', private.first_name(s.name), 'status', 'needs_email');
  end if;
  if lower(s.email_id) <> em then return jsonb_build_object('status', 'wrong_email'); end if;
  return jsonb_build_object('maatramId', mid, 'firstName', private.first_name(s.name), 'status', 'has_email');
end $$;
revoke all on function public.student_login_start(text, text) from public, anon, authenticated;
grant execute on function public.student_login_start(text, text) to anon, authenticated;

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

-- =====================================================================
-- Synthetic test data (volunteers, event, admin & volunteer accounts)
-- =====================================================================

insert into public.app_settings (key, value)
values ('allow_first_email_claim', 'true'::jsonb)
on conflict (key) do nothing;

insert into public.volunteers (
  maatram_id, full_name, volunteer_type, native_location, college_location,
  college_name, department, study_year, photo_url, program_start_year, program_end_year,
  mobile_number, email_id, is_available
) values
  ('SYNTH-001', 'Synthetic Student One',   'Student',         'Chennai',         'Chennai',    'Test College A', 'Computer Science', '3rd Year', null, 2024, 2028, '+919000000001', null, true),
  ('SYNTH-002', 'Synthetic Alumni Two',    'Alumni',          'Coimbatore',      null,         'Test College B', 'Mechanical',       'Alumni',   null, 2020, 2024, '+919000000002', null, false),
  ('SYNTH-003', 'Synthetic Other Three',   'Other Volunteer', 'Madurai',         'Chennai',    'Test College C', 'Commerce',         '2nd Year', null, 2025, 2028, '+919000000003', null, true),
  ('SYNTH-004', 'Synthetic Unavailable',   'Student',         'Chennai',         null,         'Test College D', 'Physics',          '1st Year', null, 2026, 2029, '+919000000004', null, false),
  ('SYNTH-005', 'Synthetic Wider Reach',   'Student',         'Tiruchirappalli', null,         'Test College E', 'Mathematics',      '2nd Year', null, 2025, 2028, '+919000000005', null, true)
on conflict (maatram_id) do nothing;

insert into public.events (
  id, name, category, description, location, target_city, starts_at, ends_at, capacity
) values (
  'synth-test-event-chn',
  'Synthetic Chennai Event',
  'School Visits',
  'Isolated test event for migration 0009 verification.',
  'Chennai, Tamil Nadu',
  'Chennai',
  now() + interval '1 day',
  now() + interval '1 day 3 hours',
  25
)
on conflict (id) do nothing;

-- Deterministic synthetic accounts for RLS, concurrent-claim & UI tests
do $$
declare
  adm_id uuid := '11111111-1111-1111-1111-111111111111';
  vol_a  uuid := '22222222-2222-2222-2222-222222222222';
  vol_b  uuid := '33333333-3333-3333-3333-333333333333';
begin
  insert into auth.users (id, email, email_confirmed_at) values
    (adm_id, 'synth_admin@example.com', now()),
    (vol_a,  'synth_vol_a@example.com', now()),
    (vol_b,  'synth_vol_b@example.com', now())
  on conflict (id) do nothing;

  update public.profiles set role = 'admin', verification = 'approved', full_name = 'Synth Admin'
   where id = adm_id;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Synth Vol A'
   where id = vol_a;
  update public.profiles set role = 'volunteer', verification = 'approved', full_name = 'Synth Vol B'
   where id = vol_b;

  insert into storage.objects (bucket_id, name, owner) values
    ('verification', vol_a::text || '/synth_proof_a.pdf', vol_a),
    ('verification', vol_b::text || '/synth_proof_b.pdf', vol_b)
  on conflict do nothing;
end $$;

-- Align isolated test schema with production notifications/broadcasts columns
alter table public.notifications
  add column if not exists event_id text,
  add column if not exists tier     int;

alter table public.broadcasts
  add column if not exists test boolean not null default false;

commit;