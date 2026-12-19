-- USAGE on the auth compatibility schema.
--
-- The auth schema is owner-only by default, so `auth.uid()`/`auth.jwt()` inside
-- an invoker function (api.whoami) or an RLS policy fails with
-- `42501 permission denied for schema auth` for the authenticated role.
-- supabase/tests/0000_supabase_compat.sql grants this for the local test stack;
-- the rehearsal branch restored from the production dump did not have it.
--
-- Applied to the Neon rehearsal branch on 2026-12-19. The baseline migration
-- must carry it for cutover.

grant usage on schema auth to anon, authenticated, service_role;
