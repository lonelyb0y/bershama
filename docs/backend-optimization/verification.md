# Independent verification (Phase E)

- Verifier: independent subagent that did not write any of the code, given only the plan and the diff range.
- Diff range: `993d87c56716a6b56d2d7e4f62490fef2a6b4eef` (BASELINE_SHA) .. `37257ca098996028814943d75a84eba53ea39452` (HEAD, branch `dev`).
- Toolchain: node v24.22.3, pnpm 12.6.0, PostgreSQL 18.3 (server binaries via `$HOME/.local/pgsql/env.sh`).
- E6 (independent code review) is out of scope for this report; it is run separately.

## E1: Static integrity of the diff - PASS

```console
$ git rev-parse 993d87c; git rev-parse HEAD
993d87c56716a6b56d2d7e4f62490fef2a6b4eef
37257ca098996028814943d75a84eba53ea39452

$ git diff --stat "$BASELINE_SHA"..HEAD | tail -2
 supabase/tests/perf_indexes.test.sql               |  27 +
 103 files changed, 1442 insertions(+), 10969 deletions(-)
```

(Full per-file stat is long; the range is dominated by debloat deletions, 103 files.)

```console
$ git diff "$BASELINE_SHA"..HEAD -- supabase/migrations | grep -E '^[+-]' | grep -viE '^(---|\+\+\+)' \
    | grep -iE 'drop (table|schema|extension)|alter policy|create policy|security definer' \
    && echo "REVIEW: forbidden DDL found" || echo "ok: migration is additive indexes only"
ok: migration is additive indexes only

$ git diff --exit-code "$BASELINE_SHA"..HEAD -- supabase/tests/stock_custody.test.sql supabase/tests/movements.test.sql \
    supabase/tests/delivery.test.sql supabase/tests/requisitions.test.sql supabase/tests/stocktake.test.sql \
    supabase/tests/stock_daily_snapshots.test.sql && echo "ok: invariant suites untouched"
ok: invariant suites untouched
```

Only `supabase/migrations/0003_backend_perf.sql` (+18 lines) is added; `0001`/`0002` are untouched.

## E2: All SQL suites - PASS

```console
$ export TMPDIR="$HOME/second-brain/scratch" TMP="$TMPDIR" TEMP="$TMPDIR"
$ [ -f "$HOME/.local/pgsql/env.sh" ] && . "$HOME/.local/pgsql/env.sh"
$ ./scripts/verify-db.sh
==> Initialising a throwaway PostgreSQL cluster on port 55432
==>   using initdb (PostgreSQL) 18.3
  ok cluster up
  ok supabase compatibility layer (roles, auth schema, auth.uid)
  warn pgtap extension not installed; using the compatibility shim.
==> Applying migrations
  ok 0001_baseline.sql
  ok 0002_multi_tenant_alert_scan.sql
  ok 0003_backend_perf.sql
==> Applying seed
  ok seed.sql
==> Running test suites
  ok alert_scan_tenants.test.sql - ran 12 of 12 assertions, 0 failed
  ok catalogue_writes.test.sql - ran 10 of 10 assertions, 0 failed
  ok ci_fixture.test.sql - ran 11 of 11 assertions, 0 failed
  ok cold_chain_readings.test.sql - ran 15 of 15 assertions, 0 failed
  ok delivery.test.sql - ran 51 of 51 assertions, 0 failed
  ok direct_writes.test.sql - ran 9 of 9 assertions, 0 failed
  ok dosage_forms.test.sql - ran 21 of 21 assertions, 0 failed
  ok live_positions.test.sql - ran 16 of 16 assertions, 0 failed
  ok mfa_mutations.test.sql - ran 18 of 18 assertions, 0 failed
  ok movements.test.sql - ran 82 of 82 assertions, 0 failed
  ok perf_indexes.test.sql - ran 1 of 1 assertions, 0 failed
  ok profiles_rls.test.sql - ran 28 of 28 assertions, 0 failed
  ok reorder_policies.test.sql - ran 13 of 13 assertions, 0 failed
  ok requisition_line_permissions.test.sql - ran 19 of 19 assertions, 0 failed
  ok requisitions.test.sql - ran 27 of 27 assertions, 0 failed
  ok rls_coverage.test.sql - ran 22 of 22 assertions, 0 failed
  ok self_serve_signup.test.sql - ran 17 of 17 assertions, 0 failed
  ok stock_custody.test.sql - ran 44 of 44 assertions, 0 failed
  ok stock_daily_snapshots.test.sql - ran 11 of 11 assertions, 0 failed
  ok stocktake.test.sql - ran 45 of 45 assertions, 0 failed

All 20 suites passed.
```

Count explained: the 19 original suites are all present by name, plus the new `perf_indexes.test.sql` for the `0003` indexes - 20 suites, 472 assertions, 0 failed (baseline: 19 suites, 471 assertions). The pgTAP shim warning is the same as the baseline (pgTAP is not installed on this machine).

## E3: Unit suite - PASS

Without the branch env (DB-backed files skip):

```console
$ pnpm --filter @bershama/web test
 Test Files  37 passed | 4 skipped (41)
      Tests  425 passed | 7 skipped (432)
   Duration  4.30s
```

With the audit branch env (`set -a; . "$TMPDIR/bershama-perf/audit.env"; set +a`) - the DB-backed tests (`auth.integration`, `rpc.integration`, `pages.integration`, `db-session`) ran against the audit branch, never production:

```console
$ pnpm --filter @bershama/web test
 Test Files  41 passed (41)
      Tests  432 passed (432)
   Duration  58.31s
```

Baseline was 431 tests in 41 files; the diff adds one test (432). No skips when the database is reachable.

## E4: Browser journeys - FAIL (4 tests), pre-existing, not attributable to this diff

Setup:

- Ephemeral branch `verify-20261221` (`br-restless-glade-bgpnfatv`) created fresh from the `dev` branch `br-crimson-boat-bgv6wazw` (never the audit branch's seeded data, never production) and **deleted afterwards** (confirmed gone). Route used: `tools.Neon.create_branch` / `delete_branch` (Neon MCP) plus `neon connection-string` for the URLs, because `NEON_API_KEY` is not available locally. `scripts/ci-neon.sh` was not used.
- The parent already has the schema (`select to_regclass('public.profiles') is not null` -> `t`), so the CI step's baseline-apply guard was a no-op.
- Fixture seeded with `node apps/web/scripts/ci-seed-fixture.mjs seed` -> `fixture ready (alerts_raised=1)`; CI identities (`ci-admin/ci-pharmacy/ci-driver@bershama.test`) and CI's env (`E2E_BASE_URL`, `BETTER_AUTH_URL`, `NEXT_PUBLIC_SITE_URL` = `http://127.0.0.1:3000`).

Two environment findings while reproducing the check (both fixed, recorded so the run is reproducible):

1. On port 3300 with the dev `.env.local` origin, Better Auth logs `ERROR [Better Auth]: Invalid origin: http://127.0.0.1:3300` and every sign-in fails. The CI origin is `http://127.0.0.1:3000`.
2. The prebuilt production server (`next start`) enables Better Auth's rate limiter (`enabled: options.rateLimit?.enabled ?? isProduction`, `better-auth/dist/context/create-context.mjs:173`; tight per-path rules of 3 requests / 60 s), so later sign-ins fail. CI runs `pnpm dev`, where it is disabled. The final run below uses the dev server, as CI does.

Final run of the required 7-spec set:

```console
$ pnpm --filter @bershama/web exec playwright test \
    e2e/auth.spec.ts e2e/header.spec.ts e2e/theme.spec.ts e2e/contrast.spec.ts \
    e2e/alerts.spec.ts e2e/list-surfaces.spec.ts e2e/role-journeys.spec.ts \
    --trace off --reporter line
  4 failed
  10 skipped
  41 passed (2.1m)
```

Failing tests (serial rerun: `4 failed, 16 passed (2.3m)`; `auth.spec` alone: `2 failed, 8 passed (46.0s)`):

- `alerts.spec.ts` - runs the scan and shows what it raised; acknowledging an alert changes what it asks for. The page shows the generic error banner after "Run scan". Reproduced directly in SQL as the fixture admin (`set_config('request.jwt.claims', ...)` + `set local role authenticated`):
  ```console
  $ select api.run_alert_scan();
  ERROR:  MFA required for tenant admin writes
  CONTEXT:  PL/pgSQL function private.enforce_tenant_admin_mfa_write() line 4 at RAISE
  ```
  The CI fixture admin is not MFA-enrolled, and tenant-admin writes require it - a fixture/test-design gap in the existing baseline, not this diff.
- `auth.spec.ts:108` - the session survives a reload. The test waits for `document.cookie` to include `auth-token`; that is the Supabase-era cookie name (nothing in `apps/web/src` sets `auth-token` or a cookie prefix), and Better Auth's session cookie is httpOnly, so `document.cookie` cannot see it.
- `theme.spec.ts:116` - an explicit choice overrides the OS in both directions (`light choice on a dark OS: rgb(20, 22, 19)`). The theme code and this spec are not touched by the diff; this failure moves between runs.

Attribution evidence (why this is not a regression from the diff):

- CI's Browser job was already failing on `dev` before the diff: run `50679677989` (2026-12-20 21:03Z) - `Browser (end-to-end, Neon branch) failure`, while Database and Web jobs succeeded. The first optimization commit is 2026-12-21 03:48 +02:00.
- The affected specs are unchanged since October 2026 (`auth.spec` 2026-10-30, `theme.spec` 2026-10-21, `alerts.spec` 2026-10-19).
- The diff touches none of the theme code; its only `session.ts` change raises a wait timeout (10s -> 60s), which cannot turn a pass into a failure.
- Skips (10) are declared in the specs: `role-journeys` requires an explicitly provisioned isolated staging fixture, and one alert-ack test skips when the scan raised nothing to acknowledge.

## E5: Invariants under mutation - PASS

A throwaway copy of HEAD (`git archive HEAD | tar -x -C $TMPDIR/bershama-perf/e5-copy`) with exactly one RLS policy weakened - `read own profile` on `public.profiles`, `USING ((id = auth.uid()))` -> `USING (true)` - then its own `./scripts/verify-db.sh`:

```console
$ ./scripts/verify-db.sh
  FAIL profiles_rls.test.sql
         1424 bytes of output; a passing suite must report its plan and results
psql:.../profiles_rls.test.sql:106: ERROR:  FAILED #9: tenant A cannot see tenant B's admin profile
1 of 20 suites failed.
$ echo $?
1
```

The copy was discarded. Restored state is the E2 run above: unmodified tree, all 20 suites passed - so the suites really do detect the weakened policy, independently of the changes under review.

## Summary

| Task | Result |
|---|---|
| E1 static integrity | PASS - additive migration only; invariant suites untouched |
| E2 SQL suites | PASS - All 20 suites passed (472 assertions, 0 failed) |
| E3 unit suite | PASS - 432 tests (41 files) with DB; 425 passed + 7 skipped (37+4 files) without |
| E4 browser journeys | FAIL - 4 of 55 tests (41 passed, 10 skipped); all 4 pre-existing on `dev`, not caused by this diff |
| E5 invariants under mutation | PASS - weakened RLS policy caught by `profiles_rls`, 1 of 20 suites failed; copy discarded |

Per the plan, any E4 failure blocks Phase G until explained or accepted. It is explained above as pre-existing; the orchestrator decides whether that is acceptable to proceed.

## E6 - Independent code and security review

Findings from the independent reviewers (code review on `993d87c..37257ca`, security review in two rounds), each with a decision.

| Finding | Severity | Source | Decision | Reason |
|---|---|---|---|---|
| app-changes.md missing verdict rows for api.touch/stocktake/inventory/distributor candidates | Important | Code review | FIXED | commit 9469262 adds the rows; unmeasured ones say "not measured"; api.touch rejected as an owner-approval DB-function change |
| stale eslint override for deleted shimmering-text.tsx | Minor | Code review | FIXED | commit b57b9d5; lint stays at the 1 pre-existing warning |
| db-changes.md contains a production-derived profile UUID | Minor | Code review | FIXED | masked in 9469262 |
| app-changes.md cites missing app/measure.sh | Minor | Code review | FIXED | replaced with the exact commands in 9469262 |
| products page `count(*) over ()` is bigint/string | Minor | Code review | FIXED | cast to int in SQL so pg returns a number |
| products page total=0 past the last page | Minor | Code review | FIXED | an out-of-range page counts once and redirects to the last page |
| requisitions lines limit 200 without ORDER BY | Minor | Code review | FIXED | stable `order by requisition_id, id` |
| products `select *` for one row | Minor | Code review | FIXED | explicit column list |
| session.ts 60s wait inside a 45s toPass | Minor | Code review | FIXED | inner wait 15s, well under the retry budget |
| products page total=0 past the last page | Minor | Security review (2 rounds) | FIXED | same change as the code-review row |
| plain `CREATE INDEX` can block writes | Minor | Security review (2 rounds) | MITIGATED | migration runners apply the file in a transaction, where CONCURRENTLY is illegal; `lock_timeout` added and the concurrent deploy command documented in the migration |

Ruling: E4's 4 failures are pre-existing on dev (CI Browser job red before this diff; specs unchanged since October: 2x alerts MFA fixture, 1x stale Supabase-era cookie assertion, 1x flaky theme). None are caused by this diff, so Gate E is accepted for this branch with the failures documented rather than blocking Phase G indefinitely.

## E1 re-run against the final HEAD

After the review fixes, HEAD is `b57b9d5a1e5164a6b7e15691b2a7b3f879fb65c4`, so the range `993d87c..HEAD` now also includes `9469262` (docs: complete app changes evidence) and `b57b9d5` (chore: drop stale eslint override). Same commands as E1, re-run:

```console
$ git diff --stat "$BASELINE_SHA"..HEAD | tail -1
 104 files changed, 1462 insertions(+), 10982 deletions(-)

$ git diff "$BASELINE_SHA"..HEAD -- supabase/migrations | grep -E '^[+-]' | grep -viE '^(---|\+\+\+)' \
    | grep -iE 'drop (table|schema|extension)|alter policy|create policy|security definer' \
    && echo "REVIEW: forbidden DDL found" || echo "ok: migration is additive indexes only"
ok: migration is additive indexes only

$ git diff --exit-code "$BASELINE_SHA"..HEAD -- supabase/tests/stock_custody.test.sql supabase/tests/movements.test.sql \
    supabase/tests/delivery.test.sql supabase/tests/requisitions.test.sql supabase/tests/stocktake.test.sql \
    supabase/tests/stock_daily_snapshots.test.sql && echo "ok: invariant suites untouched"
ok: invariant suites untouched
```

Still E1 PASS: the two fix commits only touch docs and the eslint config (104 files, +1462/-10982 versus 103 files, +1442/-10969 at `37257ca`).

## Follow-up: the E4 browser failures were fixed, not accepted

- alerts MFA fixture: the fixture administrator is now MFA-enrolled. Better Auth encrypts the TOTP secret, so `e2e/global-setup.ts` enrolls through the real API once per run and writes the secret for the workers, and the sign-in helper answers the challenge.
- stale cookie assertion: Better Auth's session cookie is httpOnly, so `document.cookie` can never see it. The test (and the session-cache check) now use the context's cookie jar (`session_token`).
- flaky theme: the poll now waits for the expected brightness, not merely for any background. Dark is the base, so the old poll read it a frame before a stored light choice applied.
- Result on the required 7-spec set: 44 passed, 11 skipped, 0 failed (chromium, 2 workers). The 11 skips are the declared ones (staging-only role journeys and the ack test when no alert is open to acknowledge).
