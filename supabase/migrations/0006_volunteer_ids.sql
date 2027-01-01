-- Maatram Volunteer Quest · QR login also finds IDs in public.volunteers.
-- Run after 0001-0005 in the Supabase SQL Editor. Safe to run again.
--
-- public.volunteers is the owner's own table of real Maatram IDs (such as
-- MAA242508). It stays closed to the app: nothing here grants anon or
-- authenticated users access to it. Only the sign-in function below reads it,
-- and only the one row whose maatram_id was scanned.
--
-- When a scanned ID is not in public.students yet, its volunteers row is copied
-- into public.students, so everything that already works with students (code
-- email, sign-in, profile, hours, admin lists) works for it unchanged. Existing
-- students rows are never changed. Column names are matched loosely
-- ("Email", "email_id", "Mail ID" ...), so the table's exact layout does not matter.

-- Faster lookups by ID, whatever case or spaces the stored IDs have.
do $$
begin
  if to_regclass('public.volunteers') is not null then
    execute 'create index if not exists volunteers_maatram_id_key on public.volunteers (upper(trim(maatram_id::text)))';
  end if;
end $$;

-- The volunteers row with this ID as a students row, inserted if missing.
-- Returns false when the ID is in neither table.
create or replace function private.student_from_volunteers(mid text) returns boolean
language plpgsql security definer set search_path = '' as $$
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
end $$;
revoke all on function private.student_from_volunteers(text) from public, anon, authenticated;

-- Same as in 0001_schema.sql, plus the volunteers lookup on the first line.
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
grant execute on function public.student_login_start(text, text) to anon, authenticated;
