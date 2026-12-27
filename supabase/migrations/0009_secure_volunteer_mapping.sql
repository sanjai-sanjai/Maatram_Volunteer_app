-- Maatram Volunteer Quest · secure one-to-one volunteer account mapping.
-- PREPARED FOR MANUAL REVIEW — do NOT execute on live Supabase without approval.
-- Safe to run multiple times (idempotent). Run after 0008_dynamic_tier_calculation.sql.
--
-- What this adds:
--   1. public.profile_volunteer_links  — strict 1:1 mapping with independent ID proof & admin approval
--   2. public.volunteer_link_audit     — immutable audit history (append-only, admin read-only)
--   3. private.student_from_volunteers — fixes volunteer_type & study_year import mapping
--   4. public.link_student             — hardened to prevent silent account reassignment
--   5. Secure RPCs: my_volunteer_link, request_volunteer_link,
--      admin_volunteer_link_requests, admin_review_volunteer_link, admin_revoke_volunteer_link
--   6. Updated public.admin_audience   — counts reachable ONLY from approved profile_volunteer_links
--      (requires active approved volunteer profile + approved mapping; no fallback to unverified links)
--
-- Guarantees:
--   - Preserves student_login_start, student_login_send, student_login_finish, and all 4500 volunteers.
--   - Does NOT disable allow_first_email_claim or auto-approve existing links.
--   - NOTE: allow_first_email_claim remains an existing authentication risk until an approved
--     alternative onboarding process is introduced; this migration does NOT claim the login flow is
--     fully secured, and instead isolates notification reachability behind verified 1:1 links.
--   - Does NOT send notifications or modify private.audience / admin_send_broadcast.

begin;

-- =====================================================================
-- 1. Mapping & immutable audit tables
-- =====================================================================

create table if not exists public.profile_volunteer_links (
  id                   bigint generated always as identity primary key,
  profile_id           uuid not null references public.profiles (id) on delete cascade,
  volunteer_maatram_id text not null check (volunteer_maatram_id = upper(trim(volunteer_maatram_id)) and volunteer_maatram_id <> ''),
  status               text not null check (status in ('pending', 'approved', 'rejected', 'conflicting', 'revoked')),
  link_method          text not null check (link_method in ('qr_claim', 'signup_claim', 'admin_manual')),
  id_doc_path          text check (id_doc_path like profile_id::text || '/%'),
  note                 text not null default '' check (char_length(note) <= 300),
  requested_at         timestamptz not null default now(),
  reviewed_by          uuid references public.profiles (id) on delete set null,
  reviewed_at          timestamptz,
  updated_at           timestamptz not null default now(),
  revision             int not null default 1 check (revision >= 1)
);

alter table public.profile_volunteer_links
  add column if not exists revision int not null default 1 check (revision >= 1);

create unique index if not exists pvl_one_active_profile_key
  on public.profile_volunteer_links (profile_id)
  where status in ('pending', 'approved', 'conflicting');

create unique index if not exists pvl_one_approved_volunteer_key
  on public.profile_volunteer_links (volunteer_maatram_id)
  where status = 'approved';

create index if not exists pvl_status_idx
  on public.profile_volunteer_links (status, requested_at desc);

create index if not exists pvl_volunteer_id_idx
  on public.profile_volunteer_links (volunteer_maatram_id);

create table if not exists public.volunteer_link_audit (
  id                   bigint generated always as identity primary key,
  link_id              bigint,
  profile_id           uuid not null,
  volunteer_maatram_id text not null,
  from_status          text,
  to_status            text not null,
  actor_id             uuid,
  reason               text not null default '' check (char_length(reason) <= 300),
  at                   timestamptz not null default now()
);

create index if not exists vla_link_idx on public.volunteer_link_audit (link_id, at desc);
create index if not exists vla_profile_idx on public.volunteer_link_audit (profile_id, at desc);

create or replace function private.forbid_audit_mutation() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'Volunteer link audit history is immutable.' using errcode = '42501';
end $$;

drop trigger if exists volunteer_link_audit_immutable on public.volunteer_link_audit;
create trigger volunteer_link_audit_immutable
  before update or delete on public.volunteer_link_audit
  for each row execute function private.forbid_audit_mutation();

-- =====================================================================
-- 2. Lock ordering & roster validation helpers
-- =====================================================================

create or replace function private.lock_volunteer_claim(mid text, pid uuid) returns void
language plpgsql set search_path = '' as $$
begin
  -- Consistent lock order: always volunteer_maatram_id first, then profile_id.
  if mid is not null and mid <> '' then
    perform pg_advisory_xact_lock(hashtextextended('pvl:id:' || upper(trim(mid)), 0));
  end if;
  if pid is not null then
    perform pg_advisory_xact_lock(hashtextextended('pvl:profile:' || pid::text, 0));
  end if;
end $$;

create or replace function private.require_clean_volunteer(mid text) returns public.volunteers
language plpgsql stable security definer set search_path = '' as $$
declare
  norm text := upper(trim(coalesce(mid, '')));
  cnt  int;
  v    public.volunteers;
begin
  if norm = '' then
    perform private.fail('Enter a valid Maatram ID.');
  end if;
  select count(*) into cnt
  from public.volunteers x
  where upper(trim(x.maatram_id)) = norm;

  if cnt = 0 then
    perform private.fail('This Maatram ID was not found in the volunteer roster.');
  end if;
  if cnt > 1 then
    perform private.fail('This Maatram ID has duplicate roster entries. Please contact an admin.');
  end if;

  select * into v
  from public.volunteers x
  where upper(trim(x.maatram_id)) = norm;
  return v;
end $$;

create or replace function private.map_member_type(raw text) returns text
language sql immutable set search_path = '' as $$
  select case lower(trim(coalesce(raw, '')))
    when 'admin' then 'Admin'
    when 'administrator' then 'Admin'
    when 'alumni' then 'Alumni Volunteer'
    when 'alumni volunteer' then 'Alumni Volunteer'
    when 'coordinator' then 'Coordinator'
    when 'mentor' then 'Mentor'
    when 'other volunteer' then 'Other Volunteer'
    else 'Student'
  end;
$$;

-- =====================================================================
-- 3. Fix volunteer_type & study_year import + harden link_student
-- =====================================================================

create or replace function private.student_from_volunteers(mid text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  norm        text := upper(trim(coalesce(mid, '')));
  v           public.volunteers;
  clean_email text;
  clean_phone text;
begin
  if norm = '' then return false; end if;
  if exists (select 1 from public.students s where s.maatram_id = norm) then
    return true;
  end if;

  select * into v
  from public.volunteers x
  where upper(trim(x.maatram_id)) = norm
  limit 1;
  if not found then return false; end if;

  clean_email := nullif(left(lower(trim(coalesce(v.email_id, ''))), 160), '');
  if clean_email is not null and clean_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    clean_email := null;
  end if;
  if clean_email is not null and exists (
    select 1 from public.students s where lower(s.email_id) = clean_email
  ) then
    clean_email := null;
  end if;

  clean_phone := nullif(left(trim(coalesce(v.mobile_number, '')), 20), '');

  insert into public.students (
    maatram_id,
    name,
    member_type,
    location,
    college,
    department,
    year,
    native_location,
    college_location,
    phone_number,
    email_id
  )
  values (
    norm,
    left(coalesce(nullif(trim(v.full_name), ''), norm), 120),
    private.map_member_type(v.volunteer_type),
    left(coalesce(
      nullif(trim(v.college_location), ''),
      nullif(trim(v.native_location), ''),
      ''
    ), 80),
    left(coalesce(nullif(trim(v.college_name), ''), ''), 160),
    nullif(left(trim(coalesce(v.department, '')), 120), ''),
    nullif(left(trim(coalesce(v.study_year::text, '')), 20), ''),
    nullif(left(trim(coalesce(v.native_location, '')), 80), ''),
    nullif(left(trim(coalesce(v.college_location, '')), 80), ''),
    clean_phone,
    clean_email
  )
  on conflict (maatram_id) do nothing;

  return true;
end $$;

create or replace function public.link_student(maatram_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s   public.students;
  me  public.profiles;
  em  text;
  mid text := upper(trim(maatram_id));
begin
  select lower(u.email) into em
  from auth.users u
  where u.id = auth.uid() and u.email_confirmed_at is not null;
  if em is null then raise exception 'Verify your email first.' using errcode = '42501'; end if;

  perform private.lock_volunteer_claim(mid, auth.uid());

  select * into me from public.profiles p where p.id = auth.uid() for update;
  if not found then
    perform private.fail('Profile not found. Please sign out and sign in again.');
  end if;
  select * into s from public.students t where t.maatram_id = mid for update;
  if not found then perform private.fail('This Maatram ID is not registered.'); end if;

  if me.student_id = mid then return; end if;
  if me.student_id is not null then
    perform private.fail('This email already belongs to another Maatram ID.');
  end if;

  -- Prevent silent reassignment: refuse if another profile already holds this Maatram ID.
  if exists (select 1 from public.profiles p where p.student_id = mid and p.id <> auth.uid()) then
    perform private.fail('This Maatram ID is already linked to another account. Contact the Maatram team.');
  end if;
  if exists (
    select 1 from public.profile_volunteer_links pvl
    where pvl.volunteer_maatram_id = mid and pvl.status = 'approved' and pvl.profile_id <> auth.uid()
  ) then
    perform private.fail('This Maatram ID is already verified on another account.');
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

  update public.students t set email_id = em, updated_at = now() where t.maatram_id = mid;
  -- Do NOT auto-create an approved profile_volunteer_links record; notification
  -- eligibility requires independent ID proof and explicit admin approval.
  update public.profiles p
     set student_id = mid,
         full_name = s.name,
         verification = 'approved',
         review_note = '',
         reviewed_at = now()
   where p.id = auth.uid();
end $$;

-- =====================================================================
-- 4. Volunteer & Admin mapping RPCs
-- =====================================================================

create or replace function public.my_volunteer_link() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  r   public.profile_volunteer_links;
  v   public.volunteers;
begin
  if uid is null then
    raise exception 'Please sign in first.' using errcode = '42501';
  end if;
  select * into r
  from public.profile_volunteer_links pvl
  where pvl.profile_id = uid
  order by pvl.updated_at desc, pvl.id desc
  limit 1;
  if not found then return null; end if;

  select * into v
  from public.volunteers x
  where upper(trim(x.maatram_id)) = r.volunteer_maatram_id
  limit 1;

  return jsonb_build_object(
    'id', r.id,
    'profileId', r.profile_id,
    'maatramId', r.volunteer_maatram_id,
    'status', r.status,
    'linkMethod', r.link_method,
    'idDocPath', r.id_doc_path,
    'note', r.note,
    'requestedAt', private.ago(r.requested_at),
    'reviewedAt', case when r.reviewed_at is not null then private.ago(r.reviewed_at) end,
    'revision', r.revision,
    'volunteerName', coalesce(v.full_name, ''),
    'volunteerType', coalesce(v.volunteer_type, ''),
    'volunteerLocation', coalesce(nullif(trim(v.college_location), ''), nullif(trim(v.native_location), ''), '')
  );
end $$;

create or replace function public.request_volunteer_link(
  maatram_id  text,
  id_doc_path text
) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare
  uid          uuid := auth.uid();
  mid          text := upper(trim(coalesce(maatram_id, '')));
  v            public.volunteers;
  p            public.profiles;
  existing     public.profile_volunteer_links;
  other_active boolean;
  new_status   text := 'pending';
  conflict_msg text := '';
  method_used  text;
  lid          bigint;
  old_status   text;
begin
  if uid is null then
    raise exception 'Please sign in first.' using errcode = '42501';
  end if;
  if not exists (
    select 1 from auth.users u where u.id = uid and u.email_confirmed_at is not null
  ) then
    raise exception 'Verify your email before requesting identity verification.' using errcode = '42501';
  end if;

  v := private.require_clean_volunteer(mid);

  if request_volunteer_link.id_doc_path is null
     or not private.own_file('verification', request_volunteer_link.id_doc_path, uid) then
    perform private.fail('Upload your ID proof before submitting for verification.');
  end if;

  perform private.lock_volunteer_claim(mid, uid);

  select * into p from public.profiles pr where pr.id = uid for update;
  if not found or p.role <> 'volunteer' then
    perform private.fail('Only volunteer accounts can link a Maatram volunteer ID.');
  end if;

  select * into existing
  from public.profile_volunteer_links pvl
  where pvl.profile_id = uid
  order by pvl.id desc
  limit 1
  for update;

  if found and existing.status = 'approved' and existing.volunteer_maatram_id = mid then
    perform private.fail('Your Maatram ID is already verified and its proof cannot be replaced.');
  end if;
  if found and existing.status = 'approved' and existing.volunteer_maatram_id <> mid then
    perform private.fail('Your account already has a verified Maatram ID. Contact an admin to change it.');
  end if;

  select exists (
    select 1 from public.profile_volunteer_links pvl
    where pvl.volunteer_maatram_id = mid
      and pvl.profile_id <> uid
      and pvl.status in ('approved', 'pending', 'conflicting')
  ) into other_active;

  if other_active then
    new_status := 'conflicting';
    conflict_msg := 'Another account already has an active or approved claim for this Maatram ID.';
  end if;

  method_used := case when p.student_id = mid then 'qr_claim' else 'signup_claim' end;

  if existing.id is not null and existing.status in ('pending', 'rejected', 'conflicting', 'revoked') then
    old_status := existing.status;
    update public.profile_volunteer_links pvl
       set volunteer_maatram_id = mid,
           status = new_status,
           link_method = method_used,
           id_doc_path = request_volunteer_link.id_doc_path,
           note = conflict_msg,
           requested_at = now(),
           reviewed_by = null,
           reviewed_at = null,
           updated_at = now(),
           revision = existing.revision + 1
     where pvl.id = existing.id
     returning pvl.id into lid;
  else
    old_status := null;
    insert into public.profile_volunteer_links (
      profile_id, volunteer_maatram_id, status, link_method, id_doc_path, note
    )
    values (uid, mid, new_status, method_used, request_volunteer_link.id_doc_path, conflict_msg)
    returning id into lid;
  end if;

  insert into public.volunteer_link_audit (
    link_id, profile_id, volunteer_maatram_id, from_status, to_status, actor_id, reason
  )
  values (
    lid, uid, mid, old_status, new_status, uid,
    case when new_status = 'conflicting' then conflict_msg else 'ID proof submitted for admin review' end
  );

  return public.my_volunteer_link();
end $$;

create or replace function public.admin_volunteer_link_requests() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id', pvl.id,
      'profileId', pvl.profile_id,
      'maatramId', pvl.volunteer_maatram_id,
      'status', pvl.status,
      'linkMethod', pvl.link_method,
      'idDocPath', pvl.id_doc_path,
      'note', pvl.note,
      'requestedAt', private.ago(pvl.requested_at),
      'reviewedAt', case when pvl.reviewed_at is not null then private.ago(pvl.reviewed_at) end,
      'revision', pvl.revision,
      'profileName', coalesce(nullif(trim(p.full_name), ''), p.email),
      'profileEmail', p.email,
      'profileVerification', p.verification,
      'volunteerName', coalesce(v.full_name, ''),
      'volunteerType', coalesce(v.volunteer_type, ''),
      'volunteerLocation', coalesce(nullif(trim(v.college_location), ''), nullif(trim(v.native_location), ''), ''),
      'studyYear', coalesce(v.study_year::text, '')
    ) order by
      case pvl.status
        when 'conflicting' then 1
        when 'pending' then 2
        when 'approved' then 3
        else 4
      end,
      pvl.updated_at desc, pvl.id desc), '[]'::jsonb)
    from public.profile_volunteer_links pvl
    join public.profiles p on p.id = pvl.profile_id
    left join public.volunteers v on upper(trim(v.maatram_id)) = pvl.volunteer_maatram_id
  );
end $$;

drop function if exists public.admin_review_volunteer_link(bigint, boolean, int, text);
drop function if exists public.admin_review_volunteer_link(bigint, boolean, text);
drop function if exists public.admin_review_volunteer_link(bigint, boolean, text, text);
create or replace function public.admin_review_volunteer_link(
  link_id            bigint,
  approve            boolean,
  expected_revision  int,
  confirmed_identity boolean default false,
  note               text default ''
) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare
  adm         uuid := private.require_admin();
  r           public.profile_volunteer_links;
  initial_mid text;
  initial_doc text;
  v           public.volunteers;
  clean_note  text := left(trim(coalesce(note, '')), 300);
  new_status  text;
begin
  if approve is null then
    perform private.fail('Specify whether to approve or reject this request.');
  end if;

  if expected_revision is null or expected_revision < 1 then
    perform private.fail('Refresh the request list before reviewing.');
  end if;

  select * into r from public.profile_volunteer_links pvl where pvl.id = link_id;
  if not found then
    perform private.fail('Verification request not found.');
  end if;

  if r.status not in ('pending', 'conflicting') then
    perform private.fail('Only pending or conflicting requests can be reviewed here. Use revoke for approved links.');
  end if;

  initial_mid := r.volunteer_maatram_id;
  initial_doc := r.id_doc_path;

  perform private.lock_volunteer_claim(initial_mid, r.profile_id);

  select * into r from public.profile_volunteer_links pvl where pvl.id = link_id for update;
  if not found then
    perform private.fail('Verification request not found.');
  end if;

  if r.status not in ('pending', 'conflicting') then
    perform private.fail('This verification request is no longer pending review.');
  end if;

  if r.revision <> expected_revision
     or r.volunteer_maatram_id <> initial_mid
     or coalesce(r.id_doc_path, '') <> coalesce(initial_doc, '') then
    perform private.fail('This verification request changed while under review. Refresh and inspect the latest proof.');
  end if;

  if not approve then
    if clean_note = '' then
      perform private.fail('Give a reason so the volunteer knows what to fix.');
    end if;
    new_status := 'rejected';
    update public.profile_volunteer_links pvl
       set status = new_status,
           note = clean_note,
           reviewed_by = adm,
           reviewed_at = now(),
           updated_at = now(),
           revision = r.revision + 1
     where pvl.id = r.id;

    insert into public.volunteer_link_audit (
      link_id, profile_id, volunteer_maatram_id, from_status, to_status, actor_id, reason
    ) values (r.id, r.profile_id, r.volunteer_maatram_id, r.status, new_status, adm, clean_note);
    return;
  end if;

  if not coalesce(confirmed_identity, false) then
    perform private.fail('Confirm independent identity verification before approving.');
  end if;

  if r.id_doc_path is null or not private.own_file('verification', r.id_doc_path, r.profile_id) then
    perform private.fail('Independent ID proof is required before approving.');
  end if;

  v := private.require_clean_volunteer(r.volunteer_maatram_id);

  if exists (
    select 1 from public.profile_volunteer_links pvl
    where pvl.volunteer_maatram_id = r.volunteer_maatram_id
      and pvl.status = 'approved'
      and pvl.profile_id <> r.profile_id
  ) then
    perform private.fail('Another account already holds an approved link for this Maatram ID.');
  end if;

  if not exists (
    select 1 from public.profiles p
    where p.id = r.profile_id and p.role = 'volunteer' and p.verification = 'approved'
  ) then
    perform private.fail('The volunteer profile must be approved before linking.');
  end if;

  new_status := 'approved';
  update public.profile_volunteer_links pvl
     set status = new_status,
         note = clean_note,
         reviewed_by = adm,
         reviewed_at = now(),
         updated_at = now(),
         revision = r.revision + 1
   where pvl.id = r.id;

  insert into public.volunteer_link_audit (
    link_id, profile_id, volunteer_maatram_id, from_status, to_status, actor_id, reason
  ) values (
    r.id, r.profile_id, r.volunteer_maatram_id, r.status, new_status, adm,
    left('Identity verified: ' || coalesce(nullif(clean_note, ''), 'Approved by admin'), 300)
  );
end $$;

drop function if exists public.admin_revoke_volunteer_link(bigint, text);
drop function if exists public.admin_revoke_volunteer_link(bigint, text, int);
create or replace function public.admin_revoke_volunteer_link(
  link_id           bigint,
  reason            text,
  expected_revision int
) returns void
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare
  adm         uuid := private.require_admin();
  r           public.profile_volunteer_links;
  initial_mid text;
  clean_msg   text := left(trim(coalesce(reason, '')), 300);
begin
  if expected_revision is null or expected_revision < 1 then
    perform private.fail('Refresh the request list before revoking.');
  end if;

  if clean_msg = '' then
    perform private.fail('Provide a reason for revoking this verified link.');
  end if;

  select * into r from public.profile_volunteer_links pvl where pvl.id = link_id;
  if not found then
    perform private.fail('Verified link not found.');
  end if;

  if r.status <> 'approved' then
    perform private.fail('Only approved links can be revoked.');
  end if;

  initial_mid := r.volunteer_maatram_id;
  perform private.lock_volunteer_claim(initial_mid, r.profile_id);

  select * into r from public.profile_volunteer_links pvl where pvl.id = link_id for update;
  if not found or r.status <> 'approved' then
    perform private.fail('Only approved links can be revoked.');
  end if;

  if r.volunteer_maatram_id <> initial_mid or r.revision <> expected_revision then
    perform private.fail('This verified link changed since you loaded it. Refresh and try again.');
  end if;

  update public.profile_volunteer_links pvl
     set status = 'revoked',
         note = clean_msg,
         reviewed_by = adm,
         reviewed_at = now(),
         updated_at = now(),
         revision = r.revision + 1
   where pvl.id = r.id;

  insert into public.volunteer_link_audit (
    link_id, profile_id, volunteer_maatram_id, from_status, to_status, actor_id, reason
  ) values (r.id, r.profile_id, r.volunteer_maatram_id, 'approved', 'revoked', adm, clean_msg);
end $$;

-- =====================================================================
-- 5. Update admin_audience: reachable ONLY via approved mappings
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
      select distinct pvl.volunteer_maatram_id as maatram_id
      from public.profile_volunteer_links pvl
      join public.profiles p on p.id = pvl.profile_id
      where pvl.status = 'approved'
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
        count(*) filter (where va.maatram_id is not null and not r.has_conflict) as reachable_count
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
-- 6. Row Level Security & explicit grants
-- =====================================================================

alter table public.profile_volunteer_links enable row level security;
alter table public.volunteer_link_audit enable row level security;

revoke all on public.profile_volunteer_links, public.volunteer_link_audit from public, anon, authenticated;
grant select on public.profile_volunteer_links to authenticated;
grant select on public.volunteer_link_audit to authenticated;

drop policy if exists "read own or admin volunteer links" on public.profile_volunteer_links;
create policy "read own or admin volunteer links" on public.profile_volunteer_links
  for select to authenticated
  using (profile_id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists "admins read volunteer link audit" on public.volunteer_link_audit;
create policy "admins read volunteer link audit" on public.volunteer_link_audit
  for select to authenticated
  using ((select private.is_admin()));

revoke all on function
  private.forbid_audit_mutation(),
  private.lock_volunteer_claim(text, uuid),
  private.require_clean_volunteer(text),
  private.map_member_type(text),
  private.student_from_volunteers(text)
  from public, anon, authenticated;

revoke all on function
  public.link_student(text),
  public.my_volunteer_link(),
  public.request_volunteer_link(text, text),
  public.admin_volunteer_link_requests(),
  public.admin_review_volunteer_link(bigint, boolean, int, boolean, text),
  public.admin_revoke_volunteer_link(bigint, text, int),
  public.admin_audience(text)
  from public, anon, authenticated;

grant execute on function
  public.link_student(text),
  public.my_volunteer_link(),
  public.request_volunteer_link(text, text),
  public.admin_volunteer_link_requests(),
  public.admin_review_volunteer_link(bigint, boolean, int, boolean, text),
  public.admin_revoke_volunteer_link(bigint, text, int),
  public.admin_audience(text)
  to authenticated;

notify pgrst, 'reload schema';

commit;
