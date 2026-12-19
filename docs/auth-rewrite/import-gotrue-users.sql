-- Import GoTrue users into Better Auth's tables, keeping their UUIDs.
--
-- Why preserve ids: profiles.id, tenants, audit rows and the RLS policies all
-- key off the auth user id. Re-keying would rewrite the whole domain schema for
-- no gain; Better Auth accepts the same UUID as its user id.
--
-- Safe to re-run: users are skipped on any conflict, accounts are skipped when
-- the (user_id, provider_id) pair already exists.
--
-- The three auth users without a profile (demo admin/pharmacy/driver) are
-- imported too. They keep the exact reach they had before - they can sign in,
-- but api.whoami() returns no row, so getSession() treats them as signed out.
-- Dropping them would be a destructive decision that needs the owner's approval.
--
-- Nothing here reads or deletes from the old `auth` schema beyond the import;
-- it stays as a frozen archive.

-- public."user".id is uuid (better-auth-schema.sql creates it that way), and
-- account/session/two_factor user ids are uuid too; text casts would fail.
insert into public."user" (id, name, email, email_verified, image, created_at, updated_at)
select
  u.id,
  coalesce(
    nullif(btrim(p.full_name), ''),
    nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
    nullif(btrim(u.raw_user_meta_data ->> 'name'), ''),
    split_part(u.email, '@', 1)
  ),
  u.email,
  u.email_confirmed_at is not null,
  coalesce(
    nullif(u.raw_user_meta_data ->> 'avatar_url', ''),
    nullif(u.raw_user_meta_data ->> 'picture', '')
  ),
  coalesce(u.created_at, now()),
  coalesce(u.updated_at, u.created_at, now())
from auth.users u
left join public.profiles p on p.id = u.id
where u.email is not null
  and u.deleted_at is null
on conflict do nothing;

-- The password account. GoTrue's encrypted_password is bcrypt, and auth.ts is
-- configured to verify (and create) bcrypt, so these hashes keep working.
insert into public.account (id, account_id, provider_id, user_id, password, created_at, updated_at)
select
  gen_random_uuid()::text,
  u.id::text,
  'credential',
  u.id,
  u.encrypted_password,
  coalesce(u.created_at, now()),
  coalesce(u.updated_at, u.created_at, now())
from auth.users u
join public."user" bu on bu.id = u.id
where u.encrypted_password is not null
  and u.deleted_at is null
  and not exists (
    select 1 from public.account a
    where a.user_id = u.id and a.provider_id = 'credential'
  );

-- OAuth identities (the one Google user). The provider subject is the account id.
insert into public.account (id, account_id, provider_id, user_id, created_at, updated_at)
select
  gen_random_uuid()::text,
  i.provider_id,
  i.provider,
  i.user_id,
  now(),
  now()
from auth.identities i
join public."user" bu on bu.id = i.user_id
where i.provider <> 'email'
  and not exists (
    select 1 from public.account a
    where a.user_id = i.user_id and a.provider_id = i.provider
  );
