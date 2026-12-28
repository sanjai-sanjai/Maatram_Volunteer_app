-- Maatram Volunteer Quest · Part 9: Firebase Cloud Messaging (FCM) Device Tokens & Ledger Delivery.
-- PREPARED FOR MANUAL REVIEW — do NOT execute on production Supabase without approval.
-- Run after 0010_secure_tier_notifications.sql.

begin;

-- =====================================================================
-- 1. Device push token registry (strict RLS, RPC-only mutations)
-- =====================================================================

create table if not exists public.device_push_tokens (
  id           bigint generated always as identity primary key,
  user_id      uuid not null references auth.users (id) on delete cascade,
  token        text not null,
  platform     text not null default 'android'
                 check (platform in ('android', 'ios', 'web')),
  active       boolean not null default true,
  last_error   text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  unique (token)
);

create index if not exists dpt_user_active_idx
  on public.device_push_tokens (user_id, active);

alter table public.device_push_tokens enable row level security;
revoke all on public.device_push_tokens from public, anon, authenticated;
grant select on public.device_push_tokens to authenticated;

drop policy if exists "users read own push tokens" on public.device_push_tokens;
create policy "users read own push tokens" on public.device_push_tokens
  for select to authenticated
  using (user_id = (select auth.uid()));

-- =====================================================================
-- 2. FCM delivery tracking columns & per-device atomic attempt ledger
-- =====================================================================

alter table public.broadcast_deliveries
  add column if not exists fcm_sent_at    timestamptz,
  add column if not exists fcm_error      text,
  add column if not exists fcm_message_id text;

create table if not exists public.broadcast_fcm_attempts (
  id              bigint generated always as identity primary key,
  delivery_id     bigint not null references public.broadcast_deliveries (id) on delete cascade,
  token_id        bigint not null references public.device_push_tokens (id) on delete cascade,
  claimed_user_id uuid not null,
  claim_nonce     uuid not null default gen_random_uuid(),
  status          text not null check (status in ('claimed', 'sent', 'failed')),
  retry_count     int not null default 0,
  fcm_message_id  text,
  error_text      text,
  claimed_at      timestamptz not null default now(),
  sent_at         timestamptz,
  unique (delivery_id, token_id)
);

create index if not exists bfa_delivery_status_idx
  on public.broadcast_fcm_attempts (delivery_id, status);

alter table public.broadcast_fcm_attempts enable row level security;
revoke all on public.broadcast_fcm_attempts from public, anon, authenticated;

-- =====================================================================
-- 3. Authenticated volunteer token registration & logout cleanup RPCs
-- =====================================================================

create or replace function public.register_push_token(
  p_token text,
  p_platform text default 'android'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  clean_token text := trim(coalesce(p_token, ''));
  clean_platform text := lower(trim(coalesce(p_platform, 'android')));
begin
  if uid is null then
    perform private.fail('Not signed in.');
  end if;

  if not exists (
    select 1
      from public.profiles p
     where p.id = uid
       and p.verification = 'approved'
  ) then
    perform private.fail('Account is not approved.');
  end if;

  if length(clean_token) < 20 or length(clean_token) > 4096 then
    perform private.fail('Invalid push notification token.');
  end if;

  if clean_platform not in ('android', 'ios', 'web') then
    perform private.fail('Unsupported push platform.');
  end if;

  insert into public.device_push_tokens (
    user_id, token, platform, active, last_error, updated_at, last_seen_at
  )
  values (
    uid, clean_token, clean_platform, true, null, now(), now()
  )
  on conflict (token) do update
    set user_id      = excluded.user_id,
        platform     = excluded.platform,
        active       = true,
        last_error   = null,
        updated_at   = now(),
        last_seen_at = now();
end $$;

create or replace function public.unregister_push_token(
  p_token text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
  clean_token text := nullif(trim(coalesce(p_token, '')), '');
begin
  if uid is null then
    perform private.fail('Not signed in.');
  end if;

  if clean_token is not null then
    update public.device_push_tokens
       set active = false,
           updated_at = now()
     where user_id = uid
       and token = clean_token;
  else
    update public.device_push_tokens
       set active = false,
           updated_at = now()
     where user_id = uid
       and active = true;
  end if;
end $$;

-- =====================================================================
-- 4. Server-side bounded atomic FCM claim, pre-send revalidation & result RPCs
--    (service_role execute ONLY; never callable from client accounts)
-- =====================================================================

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

create or replace function public.verify_fcm_attempt_ready(
  p_attempt_id bigint,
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
  select bfa.id, bfa.delivery_id, bfa.token_id, bfa.claimed_user_id, bfa.claim_nonce, bfa.status, bfa.claimed_at
    into att
    from public.broadcast_fcm_attempts bfa
   where bfa.id = p_attempt_id
   for update;

  if not found then
    return false;
  end if;

  if att.claim_nonce <> p_claim_nonce
     or att.status <> 'claimed'
     or att.claimed_at < now() - interval '5 minutes' then
    return false;
  end if;

  select exists (
    select 1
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
        on dpt.id = att.token_id
       and dpt.user_id = att.claimed_user_id
       and dpt.active = true
     where bd.id = att.delivery_id
       and bd.profile_id = att.claimed_user_id
       and bd.notification_id is not null
  ) into still_valid;

  if not still_valid then
    update public.broadcast_fcm_attempts
       set status = 'failed',
           error_text = 'Recipient approval or device token changed before send'
     where id = p_attempt_id
       and claim_nonce = p_claim_nonce
       and status = 'claimed';
  end if;

  return still_valid;
end $$;

create or replace function public.record_fcm_delivery_result(
  p_attempt_id bigint,
  p_claim_nonce uuid,
  p_delivery_id bigint,
  p_token_id bigint,
  p_success boolean,
  p_message_id text default null,
  p_error text default null,
  p_deactivate_token boolean default false
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  claimed_uid uuid;
begin
  if p_success then
    update public.broadcast_fcm_attempts
       set status = 'sent',
           fcm_message_id = coalesce(p_message_id, fcm_message_id),
           error_text = null,
           sent_at = coalesce(sent_at, now())
     where id = p_attempt_id
       and claim_nonce = p_claim_nonce
       and status = 'claimed'
    returning claimed_user_id into claimed_uid;

    if claimed_uid is null then
      return false;
    end if;

    update public.broadcast_deliveries
       set fcm_sent_at = coalesce(fcm_sent_at, now()),
           fcm_message_id = coalesce(p_message_id, fcm_message_id),
           fcm_error = null
     where id = p_delivery_id;
  else
    update public.broadcast_fcm_attempts
       set status = 'failed',
           error_text = left(coalesce(p_error, 'FCM delivery failed'), 500)
     where id = p_attempt_id
       and claim_nonce = p_claim_nonce
       and status = 'claimed'
    returning claimed_user_id into claimed_uid;

    if claimed_uid is null then
      return false;
    end if;

    update public.broadcast_deliveries
       set fcm_error = left(coalesce(p_error, 'FCM delivery failed'), 500)
     where id = p_delivery_id
       and fcm_sent_at is null;
  end if;

  if p_deactivate_token and p_token_id is not null then
    update public.device_push_tokens
       set active = false,
           last_error = left(coalesce(p_error, 'Token rejected by FCM'), 500),
           updated_at = now()
     where id = p_token_id
       and user_id = claimed_uid;
  end if;

  return true;
end $$;

-- =====================================================================
-- 5. Explicit permissions
-- =====================================================================

revoke all on function
  public.register_push_token(text, text),
  public.unregister_push_token(text),
  public.claim_fcm_deliveries(text, int, int),
  public.verify_fcm_attempt_ready(bigint, uuid),
  public.record_fcm_delivery_result(bigint, uuid, bigint, bigint, boolean, text, text, boolean)
  from public, anon, authenticated;

grant execute on function
  public.register_push_token(text, text),
  public.unregister_push_token(text)
  to authenticated;

grant execute on function
  public.claim_fcm_deliveries(text, int, int),
  public.verify_fcm_attempt_ready(bigint, uuid),
  public.record_fcm_delivery_result(bigint, uuid, bigint, bigint, boolean, text, text, boolean)
  to service_role;

notify pgrst, 'reload schema';

commit;
