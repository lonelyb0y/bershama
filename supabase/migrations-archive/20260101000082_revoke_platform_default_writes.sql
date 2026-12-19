-- ============================================================================
-- 0082_revoke_platform_default_writes.sql
--
-- The hosted project gives every new table in `public` full write privileges to
-- anon and authenticated by default. The local harness used by
-- scripts/verify-db.sh has no such default, which is why rls_coverage.test.sql
-- passed locally and failed on the hosted staging project:
--
--   FAILED #2: anon holds no write grant on any public table
--
-- Ten tables created by later migrations had granted SELECT to the client roles
-- without first revoking the platform default, so anon and authenticated still
-- held INSERT/UPDATE/DELETE on them. RLS was the only thing standing between an
-- anonymous request and those writes. RLS is the row gate; the grant is the
-- door. Both have to be shut.
--
-- This migration makes the hosted grant matrix match the one the repository
-- intended, and makes future tables fail closed instead of inheriting a write
-- grant nobody decided to give.
--
-- The catalogue and draft-requisition paths are re-granted explicitly because
-- they are direct writes by design (rls_coverage.test.sql documents the
-- allow-list). Every other write goes through an api.* function, which runs as
-- the owner and needs no client table privilege.
-- ============================================================================

-- ── anon: nothing to write, anywhere ────────────────────────────────────────
revoke insert, update, delete, truncate, references, trigger
  on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;

-- ── authenticated: writes only where the repository grants them ─────────────
revoke insert, update, delete, truncate, references, trigger
  on all tables in schema public from authenticated;

grant insert, update on table public.facilities        to authenticated;
grant insert, update on table public.storage_locations to authenticated;
grant insert, update on table public.products          to authenticated;
grant insert, update on table public.requisitions      to authenticated;
grant insert, update, delete on table public.requisition_lines to authenticated;
grant update on table public.profiles to authenticated;
grant update, delete on table public.invitations to authenticated;

-- ── tables created later inherit the same rule ──────────────────────────────
alter default privileges in schema public
  revoke insert, update, delete, truncate, references, trigger on tables from anon;
alter default privileges in schema public
  revoke insert, update, delete, truncate, references, trigger on tables from authenticated;
alter default privileges in schema public
  revoke all on sequences from anon;
