# Phase 4 checklist: data-access port to Drizzle

Working checklist for phase 4. The authoritative plan is REWRITE-PLAN.md.

Strategy: every data call runs inside `withSession` (transaction-local claims +
`SET LOCAL role authenticated`, so RLS still scopes tenants). RPCs stay SQL
(`select * from api.fn(...)`) through Drizzle `sql`; table reads are Drizzle
`sql` returning the existing `Database` row types. `lib/supabase/*` is deleted.

## Shared infrastructure

- [x] `db-session.ts`: export the transaction type
- [x] `lib/api/rpc.ts`: `getApiClient()` (`rpc` = first row, `rows` = all rows) over `withSession`
- [x] `lib/data.ts`: `withUserSession(fn)` + `queryRows(tx, sql)`
- [x] `session.ts`: cached `getSessionClaims()` (sub, role, aal from the Better Auth session)

## Modules

- [x] session/admin layout (phase 3 already ported it; unchanged here)
- [x] inventory: hub, batches (join), products (page/actions/tests), `lib/api/inventory.ts` + test
- [x] requisitions: admin queue (page/actions/tests), pharmacy detail (page/test)
- [x] deliveries: admin deliveries (page/actions), driver (page/actions + position server action),
      distributor dashboard
- [x] stocktake/alerts/analytics/dashboard: stocktake (page/action), alerts (page/actions),
      analytics, admin dashboard
- [x] settings/invitations/signup: settings actions, pharmacy dashboard, demo rearm route,
      audit-labels

## Verification

- [x] no `@supabase` import left in `apps/web/src` (`lib/supabase/` deleted)
- [x] `pnpm --filter @bershama/web typecheck`
- [x] `pnpm --filter @bershama/web lint`
- [x] `pnpm --filter @bershama/web test` - 382 passed / 7 skipped (37 files)
- [x] DB-backed tests from `apps/web` with `node --env-file=../../.env.local node_modules/vitest/vitest.mjs run`:
      auth.integration, db-session, api/rpc.integration (new), app/pages.integration (new) - 4 files / 7 tests

## Rehearsal-branch changes made while verifying (not app code)

- Applied `grant usage on schema auth` (`auth-schema-grants.sql`) - no USAGE meant `auth.uid()`
  failed inside `api.whoami()` for every real user.
- Applied Supabase-equivalent public grants (`rehearsal-grants.sql`) - most relations had
  owner-only ACLs, so every ported read failed with 42501.
- Applied migrations `0081_stock_custody` and `0082_revoke_platform_default_writes` (the dump was
  behind the repo: `delivery_returns`, `dosage_forms`, `products.dosage_form_id` were missing).
  `0083` and the four 2026-12 migrations cannot apply yet - the branch lacks
  `private.tenant_admin_requires_mfa()` and later objects. The rehearsal is production's schema,
  not the repo's; phase 2.5's baseline is what closes that gap.
- The page smoke caught two stale-column bugs in the app itself, now fixed:
  `audit_logs.created_at`/`user_id` (the real columns are `occurred_at`/`actor_user_id`) in the
  admin dashboard and distributor activity list.

## Known leftovers

- `lib/audit-labels.ts` is ported but has no caller in the app.
- `Promise.all` inside one `withSession` transaction queues on one connection; pg 9 removes
  that pattern, so a future pass should make those reads sequential.
