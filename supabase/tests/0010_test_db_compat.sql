-- Additive compatibility patch for an ALREADY-SETUP isolated test database (sxmgpbapzmxisbrazxhx).
-- Run this instead of re-running 0009_test_environment_setup.sql if 0009 is already installed.

begin;

alter table public.notifications
  add column if not exists event_id text,
  add column if not exists tier     int;

alter table public.broadcasts
  add column if not exists test boolean not null default false;

commit;
