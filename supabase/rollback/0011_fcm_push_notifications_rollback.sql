-- Maatram Volunteer Quest · Rollback for 0011_fcm_push_notifications.sql.
-- Preserves existing notifications, broadcasts, broadcast_deliveries,
-- broadcast_fcm_attempts, and device_push_tokens history.
-- Revokes client and service_role access to Part 9 FCM RPCs.

begin;

revoke all on function
  public.register_push_token(text, text),
  public.unregister_push_token(text),
  public.claim_fcm_deliveries(text, int, int),
  public.verify_fcm_attempt_ready(bigint, uuid),
  public.record_fcm_delivery_result(bigint, uuid, bigint, bigint, boolean, text, text, boolean)
  from public, anon, authenticated, service_role;

drop function if exists public.record_fcm_delivery_result(bigint, uuid, bigint, bigint, boolean, text, text, boolean);
drop function if exists public.verify_fcm_attempt_ready(bigint, uuid);
drop function if exists public.claim_fcm_deliveries(text, int, int);
drop function if exists public.unregister_push_token(text);
drop function if exists public.register_push_token(text, text);

notify pgrst, 'reload schema';

commit;
