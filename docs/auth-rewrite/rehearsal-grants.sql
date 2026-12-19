-- Runtime role grants on the rehearsal branch.
--
-- A Supabase deployment ships with `grant all on all tables in schema public
-- to anon, authenticated, service_role` (RLS is what restricts access). The
-- restored Neon branch has owner-only ACLs on most relations, so every query
-- through withSession failed with `42501 permission denied for table ...`.
--
-- Applied to the Neon rehearsal branch on 2026-12-19. The cutover restore must
-- end with the same grants (or the dump must carry its ACLs).

grant usage on schema public to authenticated, service_role;
grant all on all tables in schema public to authenticated, service_role;
grant all on all sequences in schema public to authenticated, service_role;

-- The app calls domain functions (api.*) and RLS helpers (private.*) as the
-- authenticated role. Without USAGE on the schemas every call fails 42501.
grant usage on schema api, private to authenticated, service_role;
grant execute on all functions in schema api to authenticated, service_role;
grant execute on all functions in schema private to authenticated, service_role;
