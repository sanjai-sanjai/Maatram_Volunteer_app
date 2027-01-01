-- Maatram Volunteer Quest · Volunteer Adventures (3D games), saved progress,
-- achievements and Priority Pass requests.
-- Run after 0001 and 0002 in Supabase → SQL Editor. It only adds things: no
-- existing table, row or function is changed. Safe to run again.
--
-- Finishing an adventure is a learning result that the player's own device
-- reports. It never adds volunteering hours, attendance, points or certificates.

-- ---------------------------------------------------------------- tables

create table if not exists public.adventure_games (
  id        text primary key check (id ~ '^[a-z_]{3,40}$'),
  title     text not null,
  tagline   text not null default '',
  position  int  not null default 0,
  status    text not null default 'soon' check (status in ('live', 'soon')),
  code      text not null unique check (code ~ '^[A-Z]{2}$'),
  states    text[] not null default '{}',   -- story steps in order
  finish    text,                           -- the step that completes the story
  badge     text not null default ''
);
comment on table public.adventure_games is 'One row per 3D adventure. Add a row and set status to live to open a new one.';

create table if not exists public.adventure_progress (
  user_id      uuid not null references public.profiles (id) on delete cascade,
  game_id      text not null references public.adventure_games (id) on delete cascade,
  state        text not null,
  save         jsonb not null check (pg_column_size(save) < 20000),
  score        int not null default 0 check (score between 0 and 100),
  best_score   int not null default 0 check (best_score between 0 and 100),
  started_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  completed_at timestamptz,
  primary key (user_id, game_id)
);

create table if not exists public.adventure_achievements (
  user_id   uuid not null references public.profiles (id) on delete cascade,
  game_id   text not null references public.adventure_games (id) on delete cascade,
  title     text not null,
  score     int  not null default 0,
  earned_at timestamptz not null default now(),
  primary key (user_id, game_id)
);

create table if not exists public.priority_passes (
  id           bigint generated always as identity primary key,
  ref          text not null unique,
  user_id      uuid not null references public.profiles (id) on delete cascade,
  game_id      text not null references public.adventure_games (id) on delete cascade,
  consent      text not null,               -- the words the volunteer agreed to
  consented_at timestamptz not null default now(),
  status       text not null default 'registered' check (status in ('registered', 'contacted', 'closed')),
  note         text not null default '' check (char_length(note) <= 300),
  handled_by   uuid references auth.users (id) on delete set null,
  handled_at   timestamptz,
  created_at   timestamptz not null default now(),
  unique (user_id, game_id)                 -- one request per person and activity
);
create index if not exists priority_passes_status_idx on public.priority_passes (status, created_at);

-- Nobody touches the tables directly; the functions below check every rule.
do $$
declare t text;
begin
  foreach t in array array['adventure_games', 'adventure_progress', 'adventure_achievements', 'priority_passes'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

insert into public.adventure_games (id, title, tagline, position, status, code, states, finish, badge) values
  ('school_visit', 'School Visit', 'Inspire young minds.', 1, 'live', 'SV', array[
     'NOT_STARTED', 'CHARACTER_SELECTED', 'INTRO_COMPLETED', 'TEAM_LOCATED', 'TEAM_DIALOGUE_COMPLETED', 'PENDRIVE_COLLECTED',
     'SCHOOL_ENTERED', 'HEADMASTER_LOCATED', 'HEADMASTER_PERMISSION_GRANTED', 'CLASSROOM_LOCATED', 'TEACHER_PERMISSION_GRANTED',
     'PRESENTATION_SETUP', 'PENDRIVE_CONNECTED', 'PRESENTATION_IN_PROGRESS', 'PRESENTATION_COMPLETED', 'STUDENT_QA_COMPLETED',
     'PENDRIVE_RECOLLECTED', 'SCHOOL_VISIT_COMPLETED', 'SCHOOL_EXITED', 'IMPACT_CINEMATIC_COMPLETED', 'MISSION_COMPLETED',
     'PRIORITY_PASS_REQUESTED'], 'MISSION_COMPLETED', 'Hope Ambassador'),
  ('physical_verification', 'Physical Verification', 'Understand real stories.', 2, 'soon', 'PV', '{}', null, ''),
  ('admission_interview', 'Admission Panel Interview', 'Recognize potential.', 3, 'soon', 'AI', '{}', null, ''),
  ('palm_plantation', 'Palm Plantation', 'Grow a greener tomorrow.', 4, 'soon', 'PP', '{}', null, ''),
  ('mock_interview', 'Mock Interview', 'Build confidence.', 5, 'soon', 'MI', '{}', null, ''),
  ('sangamam', 'Sangamam', 'Celebrate together.', 6, 'soon', 'SG', '{}', null, '')
on conflict (id) do update set title = excluded.title, tagline = excluded.tagline, position = excluded.position,
  states = excluded.states, finish = excluded.finish, badge = excluded.badge;

-- ---------------------------------------------------------------- volunteers

create or replace function private.pass_json(p public.priority_passes) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object('ref', p.ref, 'status', p.status, 'date', private.ist(p.created_at, 'DD Mon YYYY'));
$$;

-- Saved games, achievements and passes of the signed-in volunteer.
create or replace function public.my_adventures() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_member();
begin
  return jsonb_build_object(
    'games', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'title', g.title, 'tagline', g.tagline, 'status', g.status)
                order by g.position), '[]') from public.adventure_games g),
    'progress', (select coalesce(jsonb_object_agg(p.game_id, jsonb_build_object('state', p.state, 'save', p.save, 'score', p.score,
                'bestScore', p.best_score, 'completed', p.completed_at is not null)), '{}')
                from public.adventure_progress p where p.user_id = uid),
    'achievements', (select coalesce(jsonb_object_agg(a.game_id, jsonb_build_object('title', a.title, 'score', a.score,
                'date', private.ist(a.earned_at, 'DD Mon YYYY'))), '{}') from public.adventure_achievements a where a.user_id = uid),
    'passes', (select coalesce(jsonb_object_agg(p.game_id, private.pass_json(p)), '{}')
                from public.priority_passes p where p.user_id = uid));
end $$;

-- Keeps a checkpoint. The further of two saved games wins, so an old phone never
-- throws away progress made elsewhere; "restart" begins again on purpose.
create or replace function public.save_adventure(game_id text, save jsonb, score int default 0, restart boolean default false) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare uid uuid := private.require_member(); g public.adventure_games; old public.adventure_progress;
  st text := save_adventure.save ->> 'state'; at_new int; s int := least(greatest(coalesce(save_adventure.score, 0), 0), 100); done boolean;
begin
  select * into g from public.adventure_games where id = save_adventure.game_id and status = 'live';
  if not found then perform private.fail('This adventure is not open yet.'); end if;
  at_new := array_position(g.states, st);
  if at_new is null or jsonb_typeof(save_adventure.save) <> 'object' or pg_column_size(save_adventure.save) >= 20000 then
    perform private.fail('This saved game could not be read.');
  end if;
  done := at_new >= array_position(g.states, g.finish);
  if done and jsonb_typeof(save_adventure.save -> 'done') is distinct from 'array' then perform private.fail('This saved game could not be read.'); end if;

  select * into old from public.adventure_progress where user_id = uid and game_id = g.id for update;
  if not found then
    insert into public.adventure_progress (user_id, game_id, state, save, score, best_score, completed_at)
      values (uid, g.id, st, save_adventure.save, s, case when done then s else 0 end, case when done then now() end)
      on conflict (user_id, game_id) do nothing;
  elsif restart or at_new >= array_position(g.states, old.state) then
    update public.adventure_progress set state = st, save = save_adventure.save, score = s, updated_at = now(),
      best_score = case when done then greatest(old.best_score, s) else old.best_score end,
      completed_at = coalesce(old.completed_at, case when done then now() end)
      where user_id = uid and game_id = g.id;
  end if;

  if done then
    insert into public.adventure_achievements (user_id, game_id, title, score) values (uid, g.id, g.badge, s)
      on conflict (user_id, game_id) do update set score = greatest(public.adventure_achievements.score, excluded.score);
  end if;
  return (select jsonb_build_object('state', p.state, 'save', p.save, 'score', p.score, 'bestScore', p.best_score, 'completed', p.completed_at is not null)
          from public.adventure_progress p where p.user_id = uid and p.game_id = g.id);
end $$;

-- "I am interested in doing this for real." One request per activity; asking
-- again returns the first one.
create or replace function public.request_priority_pass(game_id text, consent boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare uid uuid := private.require_member(); g public.adventure_games; p public.priority_passes; r text; a record;
begin
  if consent is not true then perform private.fail('Please agree before sending your request.'); end if;
  select * into g from public.adventure_games where id = request_priority_pass.game_id and status = 'live';
  if not found then perform private.fail('This adventure is not open yet.'); end if;
  if not exists (select 1 from public.adventure_progress x where x.user_id = uid and x.game_id = g.id and x.completed_at is not null) then
    perform private.fail('Please finish the adventure first.');
  end if;
  select * into p from public.priority_passes x where x.user_id = uid and x.game_id = g.id;
  if found then return private.pass_json(p) || '{"already": true}'; end if;

  loop  -- letters and digits that cannot be mixed up
    select string_agg(substr('ABCDEFGHJKMNPQRSTUVWXYZ23456789', 1 + (get_byte(b, i) % 31), 1), '') into r
      from (select decode(replace(gen_random_uuid()::text, '-', ''), 'hex') as b) t, generate_series(0, 5) as i;
    r := 'MTP-' || g.code || '-' || r;
    exit when not exists (select 1 from public.priority_passes x where x.ref = r);
  end loop;
  insert into public.priority_passes (ref, user_id, game_id, consent) values (r, uid, g.id,
    'Maatram may use the name, student ID and contact details in my profile to contact me about upcoming ' || g.title || ' volunteering.')
    on conflict (user_id, game_id) do nothing returning * into p;
  if p.id is null then  -- the same request arrived twice at the same moment
    select * into p from public.priority_passes x where x.user_id = uid and x.game_id = g.id;
    return private.pass_json(p) || '{"already": true}';
  end if;
  perform private.notify(uid, 'Your interest in ' || g.title || ' is registered (' || p.ref || '). The Maatram team may contact you when a suitable opportunity becomes available.', '/dashboard');
  for a in select id from public.profiles where role = 'admin' and id <> uid loop
    perform private.notify(a.id, 'New Priority Pass request for ' || g.title || '.', '/admin/priority-passes');
  end loop;
  return private.pass_json(p) || '{"already": false}';
end $$;

-- ---------------------------------------------------------------- admins

create or replace function public.admin_priority_passes(game_id text default null, status text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'ref', p.ref, 'activity', g.title, 'name', coalesce(nullif(f.full_name, ''), s.name, f.email), 'maatramId', f.student_id,
      'email', f.email, 'phone', f.phone, 'location', coalesce(nullif(f.location, ''), s.location, ''), 'date', private.ist(p.created_at, 'DD Mon YYYY'),
      'score', coalesce(r.best_score, 0), 'status', p.status, 'note', p.note) order by p.status = 'registered' desc, p.created_at), '[]')
    from public.priority_passes p
    join public.adventure_games g on g.id = p.game_id
    join public.profiles f on f.id = p.user_id
    left join public.students s on s.maatram_id = f.student_id
    left join public.adventure_progress r on r.user_id = p.user_id and r.game_id = p.game_id
    where (admin_priority_passes.game_id is null or p.game_id = admin_priority_passes.game_id)
      and (admin_priority_passes.status is null or p.status = admin_priority_passes.status));
end $$;

create or replace function public.admin_update_priority_pass(pass_id bigint, status text, note text default '') returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_admin();
  if admin_update_priority_pass.status is null or admin_update_priority_pass.status not in ('registered', 'contacted', 'closed') then
    perform private.fail('Please choose a status.');
  end if;
  update public.priority_passes p set status = admin_update_priority_pass.status, note = left(coalesce(admin_update_priority_pass.note, ''), 300),
    handled_by = auth.uid(), handled_at = now() where p.id = pass_id;
  if not found then perform private.fail('This request was not found.'); end if;
end $$;

-- ---------------------------------------------------------------- access

revoke all on function private.pass_json(public.priority_passes) from public, anon, authenticated;
revoke all on function public.my_adventures(), public.save_adventure(text, jsonb, int, boolean), public.request_priority_pass(text, boolean),
  public.admin_priority_passes(text, text), public.admin_update_priority_pass(bigint, text, text) from public, anon, authenticated;
grant execute on function public.my_adventures(), public.save_adventure(text, jsonb, int, boolean), public.request_priority_pass(text, boolean),
  public.admin_priority_passes(text, text), public.admin_update_priority_pass(bigint, text, text) to authenticated;

select 'Volunteer Adventures are ready: ' || count(*) || ' adventures, ' || count(*) filter (where status = 'live') || ' open.' as result
  from public.adventure_games;
