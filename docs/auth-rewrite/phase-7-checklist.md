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
      `api.snapshot_stock()` directly. Verified on the rehearsal branch
      (`snapshot_stock` writes; the alert scan there has no demo-tenant
      profiles to impersonate).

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
- [ ] Deploy the `worker/` cutover: set `DATABASE_URL` in the Render dashboard,
      redeploy, and drop `SUPABASE_URL` / `SUPABASE_SECRET_KEY` there (owner; the
      code is already ported).
- [ ] Finish the Vercel Cron cutover into Neon. `CRON_SECRET` is set in Vercel
      for production and preview, and `/api/cron/nightly` is scheduled in
      `apps/web/vercel.json`. Local run 2026-12-20 against the rehearsal branch:
      401 without a bearer and with a wrong one; with the bearer,
      `stock-snapshot` returned 200 rows but `alert-scan` failed with
      `42501 no tenant for the current session`. Cause:
      `api.run_alert_scan_for_tenant()` hard-codes demo tenant
      `11111111-0000-4000-8000-000000000001`, which has no active profile in the
      Neon DB - it is absent from the rehearsal branch and from production
      (tenants there are `verify-hub-co`, `ci-fixture`, `mangodoor`). The same
      failure would happen on Vercel, so `worker/render.yaml` stays until the
      tenant is seeded (or the function is made multi-tenant), then disable the
      Render service in its dashboard (no Render API key is available here).
