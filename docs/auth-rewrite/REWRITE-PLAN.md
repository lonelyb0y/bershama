# Bershama rewrite: Supabase → Better Auth + Neon + Drizzle + R2

Owner-approved direction, 2026-12-18. Execution plan; keep it current as phases land.

## Goal

Run on Next.js (Vercel) + Better Auth (email/password, TOTP 2FA) + Drizzle over Neon Postgres + Cloudflare R2, keeping the domain logic (ledger, FEFO, custody, requisition lifecycle) and tenant isolation.

**Done when:** no Supabase runtime dependency; all users sign in via Better Auth; admin writes require aal2; RLS + server scoping proven by tests; proofs stored in R2; cutover done from a verified backup with a tested rollback; domain SQL suites and web tests green.

## Target shape

- **Identity**: Better Auth in-app. Tables `user`, `session`, `account`, `verification`, `twoFactor` (SQL can stay snake_case; the Drizzle adapter resolves models by schema key, so keep the JS exports named exactly as the models).
- **DB**: Neon PG 17. App uses the **pooled** URL with `drizzle-orm/node-postgres` (supports transactions; do NOT use `neon-http`, it has no transactions). Migrations use the direct URL.
- **Data access**: Drizzle only, server-side. No PostgREST, no Supabase JS in the app. Domain RPCs via Drizzle `sql`.
- **Authz**: Better Auth session verified server-side → transaction sets `request.jwt.claims` (`sub`, `role`, `aal`) with `set_config(..., true)` + `set local role authenticated`. An `auth` compatibility schema provides `auth.uid()`/`auth.jwt()` (same pattern as `supabase/tests/0000_supabase_compat.sql`). RLS stays as defence in depth.
- **Files**: private R2 bucket, presigned PUT/GET (`@aws-sdk/client-s3` + `@aws-sdk/s3-request-presigner`); DB stores keys.

## Invariants

Tenant isolation · ledger↔balance consistency · FEFO skips quarantine/in-transit · draft owner-only edits, no self-approval · audit/immutability triggers on · admin MFA aal2 for writes · en/ar parity · browser never holds DB credentials.

## Phases

**0 - Audit (read-only).** Inventory every touchpoint: `supabase.auth.*`, `from(`, `.rpc(`, Storage, `auth.users` refs, seed/demo users, E2E sign-in helpers, CI. Verify Neon/R2/Vercel/Cloudflare access and regions (current DB pooler is eu-central-1). Record prod sizes: DB 16 MB; 3 tenants / 5 profiles / 2 products. Output `docs/auth-rewrite/phase-0-audit.md`.

**1 - Rehearsal copy.** Create Neon project/branch (PG 17) + R2 bucket. Restore the production dump into a Neon branch; keep the old `auth` schema as a frozen archive. Verify per-table counts and that `api.*` functions exist. Keep a second branch for the auth rehearsal.
*Accept:* counts match production; restored functions list matches.

**2 - Drizzle foundation.** `lib/db.ts` (pooled client), `lib/db-session.ts` (`withSession` transaction setting claims, resetting on exit; never session-level on a pooled connection), compatibility SQL (roles + `auth.uid/jwt`), `drizzle-kit pull` into `lib/schema/`, baseline history.
*Accept:* one RLS-protected read and write through Drizzle with a fake session, proven by a test that cross-tenant rows stay invisible.

**2.5 - Schema consolidation and hardening (proof-driven).** Not a blind rewrite: the invariants are the product. Sequence:
1. **Baseline squash**: generate one `0001_baseline.sql` (`pg_dump --schema-only` of public/api/private minus `schema_migrations` history) and archive the 93-file chain under `supabase/migrations-archive/`. A new database is then one file, not 93.
2. **Static proof on the baseline**: run every SQL suite against it (`scripts/verify-db.sh`), plus `check-advisors.py`, `check-api-types.py`, `check-error-codes.py`, `rls_coverage.test.sql`. Nothing is accepted unless all green.
3. **Structural audit** (report first): RLS enabled on every tenant table and no `using (true)`; command-scoped policies (no lazy `FOR ALL`); every FK indexed; duplicate/unused indexes; NOT NULL gaps; CHECK constraints for the invariants (qty ≥ 0, expiry > mfg, reserved ≤ on_hand, money bigint everywhere, timestamptz everywhere); `security definer` functions with `search_path=''` and no `anon` execute.
4. **Integrity assertions**: a new suite proving ledger sum = balances, reservations ≤ on_hand, no orphan lines/stops/allocations, custody conservation. Run it on a restored production copy.
5. **Performance proof**: seed a realistic synthetic dataset (e.g. 50k ledger rows, 5k products), `EXPLAIN (ANALYZE, BUFFERS)` the app's heaviest queries before/after each index or query change; keep only changes with measured wins.
6. **Apply only measured, test-backed changes**; each gets an assertion and a before/after number in the report.
*Accept:* baseline passes all suites + advisors; the audit report lists every change with its proof; no invariant test removed.

**3 - Better Auth.** Finish `auth.ts` (Postgres adapter, email/password, `twoFactor()`, `nextCookies()` last, UUID ids via `advanced.database.generateId`, trusted origins, secure cookies). Apply auth tables to the rehearsal branch. `/api/auth/[...all]` route (scaffolded). Import GoTrue users keeping UUIDs; import bcrypt hashes and accept bcrypt on verify, rehash on success. Point `profiles` at the Better Auth user table. No factor migration: all 5 users re-enroll TOTP; rewrite the admin MFA panel to the two-factor API. Invalidate old sessions. Replace `lib/session.ts` keeping the `SessionInfo` shape.
*Accept:* sign-in/out, persistence, TOTP enroll/verify, aal2 gating, non-admin tenant check on the rehearsal DB.

**4 - Port data access**, module by module, each with tests: session/admin layout → inventory → requisitions → deliveries → stocktake/alerts/analytics/dashboard → settings/invitations/signup. Reads always tenant-scoped; writes via Drizzle+RLS or existing RPCs; never trust client tenant ids.
*Accept:* no `@supabase/supabase-js` import left in `apps/web/src`; unit suite green.

**5 - Storage → R2.** `lib/r2.ts` (presign put/get, delete). Replace proof upload/download and product images. One-off copy script for existing objects (Supabase read-only service key).
*Accept:* a proof uploads, is readable only by the right tenant/role, and downloads after reload.

**6 - Cutover.** Runbook: `docs/auth-rewrite/cutover-runbook.md` (prepared and rehearsed 2026-12-19; owner go-ahead pending). Freeze writes → final dump → restore to the Neon production branch → import users created since rehearsal → switch Vercel env → deploy → smoke → re-open writes. Rollback: keep Supabase untouched and the previous Vercel deployment; revert env and redeploy.
*Accept:* all seven roles sign in; one allowed and one denied write per role; stock reconciliation unchanged.

**7 - Decommission.** Checklist: `docs/auth-rewrite/phase-7-checklist.md`. Remove Supabase packages/env/code/tests and the old staging CI job; CI = local PG (`verify-db`) + Playwright against an ephemeral Neon branch (`docs/auth-rewrite/ci-neon-branches.md`); archive the final dump and old deployment URL; keep Supabase read-only 90 days.

## Secrets (names only)

New: `DATABASE_URL` (Neon pooled), `DIRECT_URL`, `BETTER_AUTH_SECRET`, `BETTER_AUTH_URL`, `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`. Optional: `NEON_API_KEY`, `R2_PUBLIC_BASE_URL` (only with a public domain).
Transitional, removed at decommission: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, old `DATABASE_PASSWORD`.

## Tools

**Need:** MCP - Neon (add it; not configured yet), Cloudflare (available), Vercel (available), Better Auth docs (available), Context7, Supabase (export only), Playwright/Chrome DevTools. Local - `pg_dump`/`pg_restore` 18, `drizzle-kit`, `@aws-sdk/client-s3`, `@aws-sdk/s3-request-presigner`, `better-auth` CLI, `pnpm`, Chromium.
**Skills:** `supabase-postgres-best-practices`, `nextjs-developer`, `typescript-pro`, `security-reviewer`, `test-master`, `verification-before-completion`, `systematic-debugging`.
**Not needed:** web search/Firecrawl, Stitch/Figma design tools, image/video generation, marketing skills, Oracle free tier.

## Risks

- RLS bypass while porting → all DB calls via `withSession`; cross-tenant deny tests.
- Claim leakage on pooled connections → transaction-local only; test reset.
- Bcrypt import mismatch → verify-then-rehash, fixture user test.
- MFA lockout → panel ships in the same deploy; service-role recovery path.
- Data loss at cutover → rehearsal restore + final dump + env rollback.
- Two writers in one worktree → one writer session at a time.
- Vercel env mixups → old values kept until smoke passes.

## Start prompt for the session

"Read docs/auth-rewrite/REWRITE-PLAN.md. Execute Phase 0 only: audit every Supabase touchpoint, verify Neon/R2/Vercel/Cloudflare access and regions, and write docs/auth-rewrite/phase-0-audit.md. Do not modify app code, connect to production, or run migrations. Report the audit and the exact secrets still needed."
