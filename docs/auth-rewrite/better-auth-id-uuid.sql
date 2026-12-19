-- Align Better Auth's user id with the domain: our ids are UUIDs.
--
-- Better Auth generates UUID strings (advanced.database.generateId) and every
-- domain table keys users by uuid (profiles.id, stock_ledger.actor_user_id, ...).
-- Keeping Better Auth's id columns as text would make profiles.id unable to
-- reference the user table at all - Postgres refuses a foreign key between uuid
-- and text. So the Better Auth tables use uuid for user ids and text for the
-- opaque ids Better Auth itself defines (session/account/two_factor row ids).
--
-- Safe to re-run: constraint drops are guarded and the column retype is a no-op
-- once the column is already uuid.

begin;

alter table public.account drop constraint if exists account_user_id_user_id_fk;
alter table public.session drop constraint if exists session_user_id_user_id_fk;
alter table public.two_factor drop constraint if exists two_factor_user_id_user_id_fk;

alter table public."user" alter column id type uuid using id::uuid;
alter table public.account alter column user_id type uuid using user_id::uuid;
alter table public.session alter column user_id type uuid using user_id::uuid;
alter table public.two_factor alter column user_id type uuid using user_id::uuid;

alter table public.account
  add constraint account_user_id_user_id_fk
  foreign key (user_id) references public."user"(id) on delete cascade;
alter table public.session
  add constraint session_user_id_user_id_fk
  foreign key (user_id) references public."user"(id) on delete cascade;
alter table public.two_factor
  add constraint two_factor_user_id_user_id_fk
  foreign key (user_id) references public."user"(id) on delete cascade;

commit;
