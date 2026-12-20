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
- [x] CI browser job replaced: `ci.yml` `e2e` now creates an ephemeral Neon
      branch of `dev` and runs Playwright against it (`scripts/ci-neon.sh`);
      `ci-fixture.sh`/`ci-fixture.test.sh` are deleted. Design:
      `docs/auth-rewrite/ci-neon-branches.md`.
- [x] Final production dump and old deployment URL archived outside the repo:
      - dump: `$HOME/second-brain/scratch/bershama-cutover/prod-final-20261219-233230.dump`
        (sha256 `874749e2592a2d19d45bc980d56ae33a68add04bdc46d98035a7396e9285718f`)
      - old URL `https://getbershama.vercel.app`; rollback deployment
        `dpl_8kQjEZbnageMBNTwJosqzU9ebpEW` (main @ `c5dda46`), post-cutover
        production `dpl_8h7BX44bsue7GAtVWddnj7ibufbK`
- [x] `worker/` no longer consumes Supabase REST: it connects to
      `DATABASE_URL` with `pg` and calls `api.run_alert_scan_for_tenant()` /
      `api.snapshot_stock()` directly.
- [x] Alert scan is multi-tenant (migration
      `0002_multi_tenant_alert_scan.sql`): `api.run_alert_scan_for_tenant()`
      iterates every tenant with an active manager instead of hard-coding demo
      tenant `1111...0001`, so production no longer depends on a demo account.
      `alert_scan_tenants.test.sql` proves two tenants each get their alerts and
      that nothing crosses tenants.
- [x] Vercel Cron is the only scheduler. `/api/cron/nightly` run locally on
      2026-12-20 against a throwaway Postgres: 401 without a bearer and with a
      wrong one; with the bearer both `alert-scan` and `stock-snapshot` returned
      200. `worker/render.yaml` is deleted; `worker/` stays as the reference
      implementation.
- [x] Production cron cutover (2026-12-20): `0002_multi_tenant_alert_scan.sql`
      validated on a throwaway branch of `production` (12/12 pgTAP assertions)
      and applied to the Neon `production` branch - `api.run_alert_scan_for_tenant()`
      exists and is executable by `service_role` only. `CRON_SECRET` is set in
      Vercel production; `/api/cron/nightly` returns 401 without a bearer and
      200 for both jobs with one on `getbershama.vercel.app` and `bershama.org`,
      on deployment `dpl_BQd41En8ajRJYHRu4hTNBWgn6Ngf` (`main` @ `f638e73`,
      READY). PR #107 (dev -> main) merged.

## Remaining

- [ ] Preview deployments on `dev` build (owner sets the Vercel env; the project
      currently has them for `production` only). The build fails collecting
      `/api/demo/rearm` with `Missing environment variable DATABASE_URL`.
      Missing for the `preview` target:
      - the build needs `DATABASE_URL` (point it at the `rehearsal`/`dev` Neon
        branch, never production)
      - runtime also needs `BETTER_AUTH_SECRET`, `BETTER_AUTH_URL` (the preview
        origin), `NEXT_PUBLIC_SITE_URL`
      - needed for a fully working preview: `RECAPTCHA_SECRET_KEY`,
        `NEXT_PUBLIC_RECAPTCHA_SITE_KEY`, `RESEND_API_KEY`, `EMAIL_FROM`
      - `RESEND_API_KEY` / `EMAIL_FROM` are not set in any Vercel environment
        yet (production included), so verification and reset emails are
        skipped there until they are
      - absent from Vercel entirely (production too): `R2_*`
- [ ] Remove `advisors.yml` and `hosted-schemas.yml` (Supabase-hosted checks)
      once the rollback window closes.
- [ ] Remove the transitional Vercel env vars (`NEXT_PUBLIC_SUPABASE_*`,
      `SUPABASE_*`, `POSTGRES_*`) once the rollback window closes; then delete the
      GitHub secrets (`STAGING_*`, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`,
      `HOSTED_*`).
- [ ] Keep the Supabase project read-only for 90 days (frozen 2026-12-19, so not
      before 2027-03-19), then delete it.
- [ ] Disable the old Render cron service in its dashboard (owner; no Render
      API key is available here). `worker/render.yaml` is already deleted.
