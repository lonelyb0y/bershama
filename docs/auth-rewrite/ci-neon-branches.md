# CI on Neon branches (phase 7 follow-up)

Owner decision (2026-12-20): the hosted e2e CI must not be local-only. Use Neon branches that mirror the repo, so dev/staging/PRs are testable in the pipeline.

## Mapping

- `main` -> Neon **production** branch (primary)
- `staging` -> Neon **staging** branch (reset from production on demand)
- `dev` -> Neon **dev** branch
- each CI run -> ephemeral `pr-<number>` (or `ci-<run_id>`) branch created from `dev`

## CI job (replaces the Supabase staging e2e job)

1. Create the branch from `dev` (Neon API/CLI; `NEON_API_KEY` + `NEON_PROJECT_ID` from secrets).
2. If the parent branch has no schema/seed, apply `supabase/migrations/0001_baseline.sql` then `supabase/seed.sql`; otherwise rely on copy-on-write.
3. Start the app against that branch: `DATABASE_URL` (branch pooled URL), `DIRECT_URL`, a per-run `BETTER_AUTH_SECRET`, `BETTER_AUTH_URL=http://127.0.0.1:3000`, and R2 test vars with a `_ci/` key prefix.
4. Run Playwright (1 worker, traces/screenshots off or sanitized).
5. Always delete the branch and the app process (`if: always()`).

## Secrets

`NEON_API_KEY`, `NEON_PROJECT_ID` (add to GitHub). Keep app secrets out of logs and mask per-run values.

## Acceptance

- A PR runs the browser suite against a fresh Neon branch and the branch is gone afterwards.
- The job fails loudly when the branch or DB is unreachable; no silent local fallback.
- Free-plan branch/storage limits respected (delete ephemeral branches reliably).

## Cautions

- Real network dependency: retries must be bounded and the branch deleted in `always()`.
- Never point CI at the production or staging branch; only ephemeral branches.
- Do not print connection strings.

## Implementation (2026-12-20)

- `ci.yml` `e2e`: creates `ci-<run_id>-<attempt>` from `dev`, prepares the database,
  starts the app on loopback, runs the smoke set, then always stops the app and deletes
  the branch.
- `scripts/ci-neon.sh [create|delete]`: Neon API v2. Refuses production/staging/main/
  primary and the project default branch, fetches the direct and pooled URIs through
  `/connection_uri`, masks both before writing them to `GITHUB_ENV`, and refuses to
  delete any branch whose name does not start with `ci-`.
- `scripts/ci-neon.test.sh`: fake-curl contract tests plus a `bash -n` pass over every
  workflow shell block.
- `apps/web/scripts/ci-seed-fixture.mjs`: writes the three ci-* Better Auth users with a
  per-run bcrypt password, then calls `api.ci_seed_fixture()`. `supabase/seed.sql` is not
  applied: it still targets GoTrue's `auth.users`, and the fixture owns the accounts it
  needs.
- Only `dev` is an allowed parent, so that branch must exist in the project. `staging`
  is a deploy target, not a CI source; CI never touches it.
