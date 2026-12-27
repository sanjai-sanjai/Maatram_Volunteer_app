-- Maatram Volunteer Quest · Rollback for 0009_secure_volunteer_mapping.sql
-- Preserves public.profile_volunteer_links and public.volunteer_link_audit history.
-- Restores original public.link_student, private.student_from_volunteers, and
-- public.admin_audience definitions and grants.

begin;

-- 1. Drop 0009-only RPCs and helpers (verification & audit tables remain intact)
drop function if exists public.my_volunteer_link();
drop function if exists public.request_volunteer_link(text, text);
drop function if exists public.admin_volunteer_link_requests();
drop function if exists public.admin_review_volunteer_link(bigint, boolean, int, boolean, text);
drop function if exists public.admin_revoke_volunteer_link(bigint, text, int);
drop function if exists private.lock_volunteer_claim(text, uuid);
drop function if exists private.require_clean_volunteer(text);
drop function if exists private.map_member_type(text);

-- 2. Restore original public.link_student(text) from 0001_schema.sql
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

-- 3. Restore original live private.student_from_volunteers(text)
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

  -- Keys as lowercase letters and digits only: "Email ID" -> emailid.
  select jsonb_object_agg(regexp_replace(lower(key), '[^a-z0-9]', '', 'g'), value)
    into j from jsonb_each(v) where jsonb_typeof(value) not in ('null', 'object', 'array');

  nm := nullif(trim(coalesce(j->>'name', j->>'fullname', j->>'volunteername', j->>'studentname',
          nullif(trim(coalesce(j->>'firstname', '') || ' ' || coalesce(j->>'lastname', '')), ''))), '');
  em := lower(trim(coalesce(j->>'emailid', j->>'email', j->>'mailid', j->>'emailaddress', j->>'mail')));
  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'
     or exists (select 1 from public.students t where lower(t.email_id) = em) then
    em := null;  -- missing, malformed or already used: the first login asks for it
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

-- 4. Restore original public.admin_audience(text) from 0008_dynamic_tier_calculation.sql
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
    linked_profiles as (
      select distinct upper(trim(p.student_id)) as maatram_id
      from public.profiles p
      where p.student_id is not null
        and p.verification = 'approved'
        and p.role = 'volunteer'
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
        count(*) filter (where lp.maatram_id is not null) as reachable_count
      from roster r
      left join linked_profiles lp on lp.maatram_id = r.maatram_id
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

-- 5. Restore original grants (postgres execute only for private.student_from_volunteers)
revoke all on function private.student_from_volunteers(text) from public, anon, authenticated, service_role;
grant execute on function private.student_from_volunteers(text) to postgres;
revoke all on function public.link_student(text), public.admin_audience(text) from public, anon, authenticated, service_role;
grant execute on function public.link_student(text), public.admin_audience(text) to authenticated, service_role;

notify pgrst, 'reload schema';

commit;
