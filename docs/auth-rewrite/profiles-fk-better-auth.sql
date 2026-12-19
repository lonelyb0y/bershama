-- profiles.id now references Better Auth's user table instead of GoTrue's.
--
-- The ids are unchanged (the import keeps the GoTrue UUIDs), so this is a
-- constraint swap, not a data migration. auth.users stays as a frozen archive
-- with no live consumers.
--
-- on delete cascade is kept: deleting a user still has to take the profile with
-- it, exactly as before.

alter table public.profiles drop constraint if exists profiles_id_fkey;
alter table public.profiles
  add constraint profiles_id_fkey
  foreign key (id) references public."user"(id) on delete cascade;
