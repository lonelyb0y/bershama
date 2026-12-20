# Phase 7 checklist: decommission

Working checklist for phase 7. The authoritative plan is REWRITE-PLAN.md.

## Done (2026-12-20)

- [x] `@supabase/ssr` and `@supabase/supabase-js` removed from `apps/web`
      (zero imports since phase 4; lockfile updated).
- [x] `.env.example` rewritten for the new stack - no Supabase names left.
- [x] CI web build uses new-stack placeholders (`DATABASE_URL`,
      `BETTER_AUTH_SECRET`, `BETTER_AUTH_URL`, `NEXT_PUBLIC_SITE_URL`) instead of
      Supabase ones.
- [x] Unit suite green after the removal (412 passed / 7 skipped).

## Remaining

- [ ] Replace the staging Supabase e2e CI job (`ci.yml` `e2e` + `scripts/ci-fixture.sh`)
      with Playwright against a local Better Auth app on a local Postgres.
- [ ] Remove `advisors.yml` and `hosted-schemas.yml` (Supabase-hosted checks)
      once the rollback window closes.
- [ ] Remove the transitional Vercel env vars (`NEXT_PUBLIC_SUPABASE_*`,
      `SUPABASE_*`, `POSTGRES_*`) once the rollback window closes; then delete the
      GitHub secrets (`STAGING_*`, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`,
      `HOSTED_*`).
- [ ] Archive the final production dump (`prod-final-20261219-233230.dump`) and the
      old deployment URL outside the repo.
- [ ] Keep the Supabase project read-only for 90 days, then delete it.
- [ ] `worker/` still consumes Supabase REST - it needs its own cutover before
      the Supabase project can go.
