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
  ('project_url', '"https://dvvqjmexpxpmpvoijidn.supabase.co"'),
  ('publishable_key', '"sb_publishable_vpxLhuxtGKzkQJfnw-XpfQ_MrD6V2sf"')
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

-- Asks about an address nobody has, so no email is sent. Should say READY.
select case
    when r #>> '{body,error_code}' = 'otp_disabled' then 'READY: the code is now emailed by itself after a scan.'
    when r ->> 'code' = '0' then 'NOT READY: the database could not reach the sign-in service. ' || coalesce(r #>> '{body,msg}', '')
    else 'NOT READY: the sign-in service answered ' || (r ->> 'code') || '. ' || coalesce(r #>> '{body,msg}', r #>> '{body,message}', '')
  end as login_codes
from private.auth_call('otp', jsonb_build_object('email', 'nobody-' || md5(random()::text) || '@example.com', 'create_user', false)) r;
