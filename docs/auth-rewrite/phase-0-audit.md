# Phase 0 audit: Supabase touchpoints

Read-only audit, 2026-12-18, branch `dev`. Scope: every Supabase touchpoint in
`apps/web`, plus the CI, scripts and SQL that serve it. No app code was changed,
no production database or deployment was contacted, no migration was run.

Method: `grep` over `apps/web/src`, `apps/web/e2e`, `scripts`, `.github`,
`supabase/` and the env files (names only, never values), plus read-only MCP
calls to the Vercel and Cloudflare accounts. `rg` is not installed on this
machine, so plain `grep -r` was used.

## Summary

| Area | Finding |
|---|---|
| Files mentioning Supabase in `apps/web/src` | 62 (47 runtime, 15 test files) |
| Files importing `@supabase/*` | 4 (`lib/supabase/server.ts`, `lib/supabase/client.ts`, `lib/api/inventory.ts`, `components/auth/admin-mfa-panel.tsx`) |
| Postgres tables read/written via PostgREST | 17 distinct |
| `api.*` RPCs called by the app | 32 distinct (55 `api.*` functions exist in migrations) |
| Supabase Auth features used | password sign-in/up, Google OAuth, TOTP MFA, sessions, admin sign-out |
| Supabase Storage API calls in `apps/web/src` | **0** |
| Supabase Realtime / Edge Functions | **0** |
| Migrations referencing the `auth` schema | 37 of 88 |
| pgTAP suites | 20 |
| Demo/seed auth users | 3 (`admin@`, `pharmacy@`, `driver@demo.local`) + 3 CI fixture users |

The app is a Next.js 16 App Router monorepo on Supabase (Postgres + GoTrue +
PostgREST + RLS). The `worker/` alert scanner is a separate Supabase REST
consumer outside this audit's scope (it uses `SUPABASE_URL` +
`SUPABASE_SECRET_KEY`/service key, `worker/src/index.mjs`).

## 1. Supabase client modules

All Supabase access funnels through three files:

| File | Exports | Role |
|---|---|---|
| `apps/web/src/lib/supabase/server.ts` (184 lines) | `createSupabaseServerClient()`, `getSupabase` (request-cached), `getSupabaseApi` (request-cached) | Cookie-bound server clients. `getSupabase` = `public` schema as the signed-in user (RLS applies). `getSupabaseApi` = `api` schema, reached with `db.schema`, not headers. There is deliberately **no** admin client. |
| `apps/web/src/lib/supabase/client.ts` (84 lines) | `getSupabaseBrowserClient()`, `getSupabaseApiClient()` | Browser clients with the publishable key. The api client sets `isSingleton: false` because `createBrowserClient` caches one instance and would ignore the `db.schema` option. |
| `apps/web/src/lib/supabase/api-schema.ts` (107 lines) | `API_SCHEMA`, `API_PROFILE_HEADERS`, `API_DB_OPTION`, `ApiSchemaClient<>` | Documents why `.schema('api')` 404s here and why `db: { schema: 'api' }` is the only working route. |

`SUPABASE_SECRET_KEY` is required by no code path (comment at
`server.ts:180`: "a credential that no code path can reach"). The `worker/`
still uses a service key.

## 2. Auth touchpoints (GoTrue)

| File:line | Call | Purpose | Port target |
|---|---|---|---|
| `lib/session.ts:41` | `auth.getUser()` | Who is signed in | Better Auth `getSession` |
| `lib/session.ts:51` | `rpc('whoami')` via api client | Role/tenant/profile for the session | Drizzle query or replacement RPC |
| `proxy.ts:43` | `auth.getUser()` | Refresh session cookie on every non-static route | Better Auth session check |
| `proxy.ts:62` | `rpc('touch')` | Update `profiles.last_seen_at` | RPC / Drizzle |
| `app/auth/callback/route.ts:63` | `auth.exchangeCodeForSession(code)` | OAuth / email callback | Better Auth callback |
| `app/auth/callback/route.ts:77` | `auth.getUser()` | Callback identity check | Better Auth |
| `app/auth/callback/route.ts:82` | `from('profiles')` | Does the user have a profile yet | Drizzle |
| `app/auth/sign-out/route.ts:21` | `auth.signOut()` | Sign out | Better Auth |
| `components/login-form.tsx:124` | `auth.signInWithPassword()` | Password sign-in | Better Auth |
| `components/login-form.tsx:137` | `rpc('whoami')` | Route by role after sign-in | Replacement |
| `components/login-form.tsx:150` | `auth.getUser()` | Fallback role lookup | Better Auth |
| `components/signup-form.tsx:89` | `auth.signUp()` | Self-serve sign-up | Better Auth |
| `components/signup-form.tsx:154` | `rpc('provision_tenant')` | Create tenant + profile | RPC / server action |
| `components/setup-form.tsx:48` | `auth.getUser()` | OAuth user with no profile | Better Auth |
| `components/setup-form.tsx:61` | `rpc('provision_tenant')` | Complete tenant setup | RPC / server action |
| `components/google-signin-button.tsx:37` | `auth.signInWithOAuth({ provider: 'google' })` | Google sign-in | Better Auth `socialProviders.google` |
| `components/auth/admin-mfa-panel.tsx:60` | `auth.mfa.enroll()` | Enroll TOTP | Better Auth `twoFactor` |
| `components/auth/admin-mfa-panel.tsx:84` | `auth.mfa.unenroll()` | Remove factor | Better Auth `twoFactor` |
| `components/auth/admin-mfa-panel.tsx:108` | `mfa.challengeAndVerify()` | Verify TOTP | Better Auth `twoFactor` |
| `app/[locale]/admin/layout.tsx:22` | `auth.mfa.getAuthenticatorAssuranceLevel()` | Gate admin UI on aal2 | Better Auth session `aal` |
| `app/[locale]/settings/actions.ts:92` | `auth.signOut({ scope: 'others' })` | Sign out other devices | Better Auth session revoke |

Auth-adjacent but not Supabase: reCAPTCHA runs in `components/login-form.tsx`,
`components/signup-form.tsx`, `app/api/recaptcha/verify/route.ts`,
`lib/recaptcha*.ts`. It protects the sign-in/sign-up flows and stays after the
rewrite.

The Next 16 middleware is `apps/web/src/proxy.ts` (91 lines; matcher excludes
`/api`, `/_next`, `/_vercel`, `/auth/*` and file paths).

## 3. Data access

### Tables reached with `.from()` (17)

`batches` (16), `products` (11), `facilities` (8), `stock_balances` (5),
`requisitions` (5), `delivery_stops` (5), `trips` (4), `storage_locations` (3),
`requisition_lines` (2), `profiles` (2), `dosage_forms` (2), `audit_logs` (2),
`vehicles` (1), `stock_ledger` (1), `proofs_of_delivery` (1),
`delivery_returns` (1), `alert_events` (1).

Heaviest call sites: `admin/inventory/page.tsx` (8), `distributor/page.tsx` (7),
`admin/page.tsx` (7), `admin/deliveries/page.tsx` (7),
`admin/inventory/batches/page.tsx` (5), and `lib/api/inventory.ts` (the shared
data module, 517 lines, 41 Supabase mentions).

### RPCs called by the app (32 distinct)

`ack_alert`, `add_requisition_line`, `add_trip_stop`, `allocate_requisition`,
`arrive_at_stop`, `complete_stop`, `complete_trip`, `create_location`,
`create_product`, `create_requisition`, `create_trip`, `create_vehicle`,
`dispatch_trip`, `fail_stop`, `handoff_trip`, `provision_tenant`,
`reject_requisition`, `remove_requisition_line`, `report_position`,
`reset_demo_run`, `resolve_alert`, `return_stop`, `run_alert_scan`,
`start_trip`, `stock_take`, `submit_requisition`, `touch`, `update_location`,
`update_my_notifications`, `update_my_profile`, `update_product`, `whoami`.

55 distinct `api.*` functions are defined in `supabase/migrations`; the app
calls 32 of them directly. Domain logic stays in SQL per the plan, so these are
ported by Drizzle `sql` calls, not rewritten.

## 4. Storage

- **Zero** `.storage.` calls in `apps/web/src`.
- Proof-of-delivery signatures are stored inline on the row as base64
  (`components/delivery/signature-pad.tsx`, `lib/types.ts:317-322`: "Kept inline
  rather than in Storage").
- No `storage.buckets`/`storage.objects` references in any migration (0 files).
- `supabase/config.toml` declares no buckets.
- The R2 phase therefore has no app-code upload/download call sites to replace.
  Whether the hosted project holds any objects could not be checked (no
  production connection in phase 0) and should be confirmed from a dump or the
  dashboard before phase 5.

## 5. `auth.users` and `auth` schema references

- The structural link: `supabase/migrations/20260101000001_foundation.sql:91` -
  `profiles.id uuid primary key references auth.users (id) on delete cascade`.
- 37 of 88 migrations reference `auth.users`, `auth.uid()`, `auth.jwt()` or
  `auth.role()`. These become the compatibility `auth` schema in phase 2.
- `supabase/tests/0000_supabase_compat.sql` already provides the pattern the
  plan reuses: `auth` schema, `auth.uid()`, `auth.jwt()`, roles `anon`,
  `authenticated`, `service_role`, `authenticator`.
- App code references are comments only: `app/[locale]/setup/page.tsx:15`,
  `components/setup-form.tsx:21`, `components/signup-form.tsx:18`.
- `scripts/gen-types.sh:68` creates a stub `auth.users` table for type
  generation.
- Seed/test/script fixtures: `supabase/seed.sql`, the 20 pgTAP suites,
  `scripts/ci-fixture.sh`.

## 6. Session and authorization surfaces

- `apps/web/src/lib/session.ts` (83 lines) defines the `SessionInfo` shape the
  plan says to preserve while swapping the implementation.
- `proxy.ts` refreshes the Supabase cookie and touches presence.
- Admin AAL2 gate: `app/[locale]/admin/layout.tsx`.
- MFA management UI: `components/auth/admin-mfa-panel.tsx` (+ tests
  `admin-mfa-panel.test.tsx`, `admin-mfa-entry-points.test.tsx`).
- Sign-out everywhere: `app/[locale]/settings/actions.ts:92`.

## 7. Packages

Present today (to be removed in phase 7): `@supabase/ssr` 0.12.7,
`@supabase/supabase-js` 2.117.2.

Already installed in the uncommitted scaffold (`apps/web/package.json`,
`pnpm-lock.yaml` modified): `better-auth` ^1.7.30, `@better-auth/infra`
^0.4.36, `drizzle-orm` ^0.45.4, `pg` ^8.23.1, `@types/pg` ^8.23.1.

## 8. Tests and fixtures

- **Unit tests mocking Supabase (9):**
  `app/[locale]/admin/inventory/products/actions.test.ts`,
  `app/[locale]/admin/inventory/products/page.test.tsx`,
  `app/[locale]/admin/inventory/requisitions/actions.test.ts`,
  `app/[locale]/pharmacy/requisitions/page.test.tsx`,
  `app/[locale]/pharmacy/page.test.tsx`,
  `app/auth/callback/route.test.ts`,
  `components/auth/admin-mfa-panel.test.tsx`,
  `components/auth/admin-mfa-entry-points.test.tsx`,
  `components/google-signin-button.test.tsx`.
- **E2E sign-in helpers:** `apps/web/e2e/helpers/session.ts` (253 lines; caches
  sessions per worker/account, retries the sign-in click until hydration, banks
  `storageState` only when an `auth-token` cookie exists),
  `apps/web/e2e/helpers/accounts.ts` (emails/password from `E2E_*` env with demo
  defaults), plus inline `signIn` copies in `auth.spec.ts`,
  `catalogue-writes.spec.ts`, `deliveries.spec.ts` and direct password fills in
  `alerts.spec.ts`. `zz-signup-live.spec.ts` is manual-only (`testIgnore`).
- **Demo accounts:** `admin@demo.local` (TENANT_ADMIN, "Ahmed Hassan"),
  `pharmacy@demo.local` (PHARMACY_MANAGER), `driver@demo.local` (DRIVER);
  password in `supabase/seed.sql` and README (not a secret).
- **CI fixture accounts:** `ci-admin@bershama.test`, `ci-pharmacy@bershama.test`,
  `ci-driver@bershama.test`, created through the Supabase Admin API by
  `scripts/ci-fixture.sh` (it refuses any project URL other than
  `https://hhtxotmbtviwapraesuc.supabase.co` before networking).
- **pgTAP:** 20 suites under `supabase/tests/` - these are the RLS proof and stay.

## 9. CI/CD and tooling touchpoints

| Workflow/job | Supabase dependency | Fate after rewrite |
|---|---|---|
| `.github/workflows/ci.yml` `web` | Build needs placeholder `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY` | Replace with new placeholder env (e.g. `DATABASE_URL`, `BETTER_AUTH_SECRET`) |
| `ci.yml` `e2e` | Hosted staging Supabase project; secrets `STAGING_SUPABASE_URL`, `STAGING_SUPABASE_PUBLISHABLE_KEY`, `STAGING_SUPABASE_SERVICE_ROLE_KEY`; fixture seed/teardown via Admin API | Phase 7: Playwright against a local Better Auth app + local PG |
| `ci.yml` `database` | None - `scripts/verify-db.sh` starts its own throwaway local PG and runs all migrations + pgTAP | Keep (now includes Better Auth tables) |
| `ci.yml` `mutation` | Mutates a policy in `supabase/migrations/20260101000002_identity.sql` and proves the suite fails | Keep - RLS stays as defence in depth |
| `.github/workflows/advisors.yml` | Hosted security advisor via `SUPABASE_ACCESS_TOKEN` + `SUPABASE_PROJECT_REF` (project `kswdttkwtqqlabcjsgcy`) | Remove at decommission |
| `.github/workflows/hosted-schemas.yml` | Hosted PostgREST schema check via `HOSTED_SUPABASE_URL`, `HOSTED_SUPABASE_PUBLISHABLE_KEY` | Remove at decommission |
| `Makefile` | `supabase start/stop`, `db reset`, `db diff`, `config push`, `link`, `db push`; `api-types` generation | Replace with Drizzle/Neon equivalents in phases 2-3 |
| `scripts/ci-fixture.sh` | Hard-coded staging URL; Admin API users; RPC seeding; teardown | Replace with Better Auth fixture |
| `scripts/gen-types.sh`, `scripts/check-api-types.py`, `scripts/check-hosted-schemas.sh`, `scripts/fix-hosted-auth.sh`, `scripts/expose-api-schema.sql` | Supabase CLI / PostgREST / GoTrue config | Remove or replace in phases 3-4 |
| `apps/web/vercel.json` | Not Supabase, but pins functions to `fra1` (Frankfurt) | Keep - matches the current DB region |

Local tooling present: `supabase` CLI (`~/.local/bin/supabase`), `psql` and
`pg_dump` (PostgreSQL 18). Missing locally: `vercel`, `wrangler`, `cf`,
`neonctl`, `drizzle-kit`.

## 10. Environment variables and secrets

Names only. "present" means the name exists in an env file; values were never
read or printed.

### Runtime, today

| Name | Where | Notes |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | `.env.example`, `.env.local`, `.env.secrets.local`, CI build/e2e | Browser + server client |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | same | Public by design, RLS enforces |
| `SUPABASE_SECRET_KEY` | same | Unused by app code; worker uses it |
| `NEXT_PUBLIC_SITE_URL` | `.env.example`, `.env.local` | Redirect base |
| `NEXT_PUBLIC_RECAPTCHA_SITE_KEY` | code | Sign-in/sign-up captcha |
| `RECAPTCHA_SECRET_KEY` | code | Server verification |
| `RECAPTCHA_VERIFY_RPM`, `RECAPTCHA_LOGIN_MIN_SCORE`, `RECAPTCHA_LOGIN_HARD_FLOOR` | code | Captcha tuning |
| `NEXT_PUBLIC_GOOGLE_MAPS_API_KEY`, `NEXT_PUBLIC_MAP_TILES` | code | Maps, not auth |

Local-only extras in `.env.secrets.local`: `SUPABASE_JWKS_URL`, `DATABASE_PASSWORD`,
`DIRECT_CONNECTION`, `SUPABASE_CLI_SETUP`, `SUPABASE_URL`,
`SUPABASE_PUBLISHABLE_KEY` (the file also repeats the runtime names).

### CI secrets, today

| Name | Used by |
|---|---|
| `STAGING_SUPABASE_URL`, `STAGING_SUPABASE_PUBLISHABLE_KEY`, `STAGING_SUPABASE_SERVICE_ROLE_KEY` | `ci.yml` e2e job |
| `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF` | `advisors.yml` |
| `HOSTED_SUPABASE_URL`, `HOSTED_SUPABASE_PUBLISHABLE_KEY` | `hosted-schemas.yml` |
| `E2E_BYPASS_TOKEN` (optional), `E2E_*` overrides | Playwright |

### New runtime, after the rewrite

| Name | Purpose | Status |
|---|---|---|
| `DATABASE_URL` | Neon **pooled** connection (app; Drizzle `node-postgres`) | **missing** - needed |
| `DIRECT_URL` | Neon direct connection (migrations) | **missing** - needed |
| `BETTER_AUTH_SECRET` | Better Auth signing secret | **missing** - needed |
| `BETTER_AUTH_URL` | Public app origin | **missing** - needed |
| `R2_ACCOUNT_ID` | Cloudflare account for R2 | **missing** - needed |
| `R2_ACCESS_KEY_ID` | R2 S3 credentials | **missing** - needed |
| `R2_SECRET_ACCESS_KEY` | R2 S3 credentials | **missing** - needed |
| `R2_BUCKET` | Private bucket name | **missing** - needed |
| `NEON_API_KEY` | Neon management (optional) | **missing** - optional |
| `R2_PUBLIC_BASE_URL` | Only if a public domain is added | **missing** - optional |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | **Not in the plan's list, but required if Google sign-in is kept** (`google-signin-button.tsx` is a live feature) | **missing** - decision needed |

### Transitional, removed at decommission

`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`,
`SUPABASE_SECRET_KEY`, `DATABASE_PASSWORD`, and the CI `STAGING_*` /
`SUPABASE_ACCESS_TOKEN` / `SUPABASE_PROJECT_REF` / `HOSTED_*` secrets.

## 11. Service access and regions (verified this run, read-only)

| Service | Access | Region | Evidence |
|---|---|---|---|
| Vercel | **Verified** via MCP | Functions pinned to `fra1` (Frankfurt) | Team `S1mpll3's` (`team_mx8QVTtGt8HvIRUmLj13OouJ`), project `bershama` (`prj_1jzVWyHBgYvlVG2jQ5Dp4dBvMAkh`); `apps/web/vercel.json` sets `regions: ["fra1"]`. The project list call does not expose a project default region. |
| Cloudflare | **Verified** via MCP | Account-level; no zone inspected | One account: `6oy.taha@gmail.com's Account` (`48ce0d1c655c90c1c979a5dfb6a1ad50`). |
| Cloudflare R2 | **Blocked** | - | `r2_buckets_list` returned HTTP 403, code 10042: "Please enable R2 through the Cloudflare Dashboard." No bucket exists/is reachable yet. |
| Neon | **Not verified** | Recommended: AWS `eu-central-1` (Frankfurt) to match Vercel `fra1` and the current Supabase pooler | No Neon MCP connector, no `neonctl`, no `NEON_API_KEY` or `DATABASE_URL` in the env. Needs a Neon project/API key or connection strings. |
| Supabase (current) | Read-only local files only | `eu-central-1` (Frankfurt) | Per the plan and `docs/architecture.md:273`; not re-measured. Project ref `kswdttkwtqqlabcjsgcy` appears in `advisors.yml`; the staging project is `hhtxotmbtviwapraesuc`. |

R2 jurisdiction: none set (default). Cloudflare offers an EU jurisdiction if
data residency requires it.

## 12. Production baseline (supplied by the plan, not verified)

Database size 16 MB; 3 tenants, 5 profiles, 2 products. Not checked in this
phase: phase 0 forbids connecting to production. Re-verify at the start of
phase 1 from the dump.

## 13. Existing Better Auth scaffold (reconciled, not duplicated)

| File | State |
|---|---|
| `apps/web/src/lib/auth.ts` | `betterAuth` with `appName`, `secret`, `baseURL`, `database: new Pool({ connectionString: requireEnv('DATABASE_URL') })`, `emailAndPassword.enabled`, plugins `[twoFactor(), nextCookies()]` (nextCookies last, as required). |
| `apps/web/src/lib/auth-schema.ts` | Drizzle `pg-core` models: `user`, `session`, `account`, `verification`, `twoFactor` (with `failedVerificationCount`, `lockedUntil`), relations and indexes. |
| `apps/web/src/app/api/auth/[...all]/route.ts` | `toNextJsHandler(auth)` exporting `GET`/`POST`. |
| `docs/auth-rewrite/better-auth-schema.sql` | Generated draft (75 lines), **not applied**. |

Gaps against the plan's phase 3 (to fill later, not in phase 0): UUID id
generation (`advanced.database.generateId`), trusted origins, secure cookie
settings, pointing `profiles` at the Better Auth user table, GoTrue user import
(UUID-preserving, bcrypt verify-then-rehash), TOTP re-enrollment for all 5 users,
old-session invalidation, and the `SessionInfo`-preserving replacement of
`lib/session.ts`.

## 14. Notes and risks for later phases

1. **Storage scope is smaller than the plan assumes.** There are no Supabase
   Storage call sites. Confirm bucket contents before phase 5 and drop the
   migration script if empty.
2. **Google OAuth needs credentials the plan does not list.** If Google sign-in
   stays, Better Auth needs `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET` and a
   redirect URI registered in Google Cloud Console.
3. **`whoami` is load-bearing.** The login form routes by its result and the
   admin layout depends on the session; its replacement must land with the
   Better Auth integration, not after it.
4. **The api-client split disappears with Drizzle.** `getSupabaseApi` and
   `getSupabaseApiClient` exist only because PostgREST needs the schema routed;
   the Drizzle port should not recreate that indirection.
5. **RLS stays.** 37 migrations and 20 pgTAP suites encode tenant isolation;
   the compatibility `auth` schema in `supabase/tests/0000_supabase_compat.sql`
   is the proven starting point for phase 2.
6. **R2 must be enabled on the Cloudflare account** before phase 1 can create a
   bucket; this is an account setting, not a code change.
7. **Neon access is the one missing service credential.** The plan already
   notes the Neon MCP is not configured.
8. **`worker/`** is another Supabase consumer outside `apps/web`; it will need
   its own cutover to Neon or it keeps the Supabase deployment alive past phase
   7.
9. **Next 16 specifics:** middleware lives in `proxy.ts`; the scaffold's route
   handler and `nextCookies()` placement already match this Next version.

## Appendix: files mentioning Supabase in `apps/web/src`

```text
   6 app/api/demo/rearm/route.ts
   3 app/api/recaptcha/verify/route.ts
   3 app/auth/callback/route.test.ts
  10 app/auth/callback/route.ts
   4 app/auth/sign-out/route.ts
   4 app/[locale]/admin/alerts/actions.ts
   3 app/[locale]/admin/alerts/page.tsx
   6 app/[locale]/admin/analytics/page.tsx
   6 app/[locale]/admin/deliveries/actions.ts
   9 app/[locale]/admin/deliveries/page.tsx
   8 app/[locale]/admin/inventory/batches/page.tsx
  10 app/[locale]/admin/inventory/page.tsx
   3 app/[locale]/admin/inventory/products/actions.test.ts
   9 app/[locale]/admin/inventory/products/actions.ts
   3 app/[locale]/admin/inventory/products/page.test.tsx
   6 app/[locale]/admin/inventory/products/page.tsx
   3 app/[locale]/admin/inventory/requisitions/actions.test.ts
   9 app/[locale]/admin/inventory/requisitions/actions.ts
   6 app/[locale]/admin/inventory/requisitions/page.tsx
   3 app/[locale]/admin/inventory/stocktake/actions.ts
   6 app/[locale]/admin/inventory/stocktake/page.tsx
   3 app/[locale]/admin/layout.tsx
   9 app/[locale]/admin/page.tsx
   9 app/[locale]/distributor/page.tsx
   8 app/[locale]/driver/actions.ts
   5 app/[locale]/driver/page.tsx
   1 app/[locale]/pharmacy/page.test.tsx
   6 app/[locale]/pharmacy/page.tsx
   1 app/[locale]/pharmacy/requisitions/page.test.tsx
   6 app/[locale]/pharmacy/requisitions/page.tsx
   6 app/[locale]/settings/actions.ts
   3 app/[locale]/setup/page.tsx
   1 components/app-nav.tsx
   4 components/auth/admin-mfa-entry-points.test.tsx
   3 components/auth/admin-mfa-panel.test.tsx
   6 components/auth/admin-mfa-panel.tsx
   3 components/google-signin-button.test.tsx
   4 components/google-signin-button.tsx
  11 components/login-form.tsx
   4 components/setup-form.tsx
   8 components/signup-form.tsx
   3 lib/api/inventory.test.ts
  41 lib/api/inventory.ts
   1 lib/api/result.ts
   1 lib/api/stocktake-sheet.test.ts
   1 lib/api/stocktake-sheet.ts
   5 lib/audit-labels.ts
   1 lib/auth.ts
   1 lib/database.types.ts
   4 lib/delivery/use-live-position.ts
   1 lib/errors.test.ts
   1 lib/errors.ts
   3 lib/expiry-bands.test.ts
   2 lib/mappers.ts
   1 lib/password.test.ts
   2 lib/password.ts
   4 lib/session.test.ts
   4 lib/session.ts
   7 lib/supabase/api-schema.ts
  13 lib/supabase/client.ts
  23 lib/supabase/server.ts
   6 proxy.ts
```
