# Acceptance Table (Phase F)

- Branch `dev`, worktree `201e83/bershama-stabilization`, written after Phase E at HEAD `7183cd2`.
- `BASELINE_SHA=993d87c56716a6b56d2d7e4f62490fef2a6b4eef`; sources are the evidence docs in this folder: `baseline.md`, `db-audit.md`, `db-changes.md`, `app-audit.md`, `app-changes.md`, `debloat.md`, `verification.md`.
- Rule: a row is complete only when Before and After are both a number copied from an evidence file, with the command that produced it. A missing cell says `not measured` with the reason and the row is excluded from any claim. No ranges were estimated by hand.

| Metric | Before | After | How measured |
|---|---|---|---|
| Top-10 statements total exec time (ms, prod-copy workload) | `not measured` - A5 kept per-statement totals, no top-10 aggregate | `not measured` - no A5 rerun after the changes | A5 SQL, same workload (`db-audit.md`, `top-statements.log`); there is no aggregate figure to copy |
| Slowest statement mean time (ms) | 2.335 (`select api.touch()`, seeded A6, single run) | `not measured` - no A6 rerun of the slowest statement | `EXPLAIN (ANALYZE, BUFFERS)` as `authenticated` (`db-audit.md` A6 rerun, `explain-top-seeded.log`) |
| Unindexed FKs (count) | 39 | `not measured` - no A7 recount after Phase B | A7 Step 1 query (`unindexed-fks.log`; `db-audit.md`) |
| Unused non-unique indexes (count) | 24 (all unused `public` indexes; db-audit did not split unique/non-unique) | `not measured` - the recount was deferred to after Phase C and never run | A7 Step 2 query (`unused-indexes.log`; `db-changes.md` `deferred-unused-indexes`) |
| RLS predicate columns without leading index (count) | 14 | `not measured` - no A7 recount; the three tenant-leading candidates were rejected as noise | A7 Step 3 query (`rls-index-gaps.log`; `db-changes.md` `idx-rls-tenant-gaps`) |
| Route TTFB p50 / p95 per surface (ms, 7 surfaces) | dashboard 4132/5787; catalogue 1672/2221; batches 1758/2361; requisitions 1771/3285; stocktake 3493/5069; deliveries 2509/3508; driver 1614/3619 | `not measured` - no post-change 20-run probe (only batches 1581->1630 and stocktake 1800->1776 ms p50 exist, inside noise and not claimed as wins) | C1 perf probe, 20 runs + 2 discarded warmups, `ttfb = responseStart` (`app-audit.md` C1, `perf-p50p95.log`) |
| Route FCP p50 / p95 per surface (ms) | dashboard 4192/5844; catalogue 1712/2260; batches 1800/2408; requisitions 1808/3324; stocktake 3536/5112; deliveries 2568/3544; driver 1744/3736 | `not measured` - same, no post-change 20-run probe | C1 perf probe, `fcp = first-contentful-paint.startTime` (`app-audit.md` C1) |
| DB statements per route load (median of 3) | 37 statements / 206 calls (stocktake, median of 3 runs) | `not measured` - no median-of-3 recount; calls were re-measured instead: stocktake 20 page + 120 plumbing -> 10 page + 90 plumbing over 5 loads | A8 Step 4 (`perf-one.spec.ts`, 5 loads + 1 sign-in per run, pg_stat_statements reset before each; `db-audit.md`; `app-changes.md` C10) |
| Pages with >1 `withSession` or repeated query | `not measured` - C2 lists them per route but no count was recorded | `not measured` - no full recount after C6/C10 | C2 table (`app-audit.md`): batches page 2 txs / 5 batches reads, stocktake 2 txs, inventory 4 batches + 2 products reads, dashboard and distributor batches x2 |
| Unpaginated list queries (count) | `not measured` - C5 lists each list but no count was recorded | `not measured` - no recount; products and alerts now show a real total | C5 table (`app-audit.md`); `app-changes.md` C9 rows |
| SQL suites passing | 19 | 20 | `./scripts/verify-db.sh` (`baseline.md`: 19 suites / 471 assertions; `verification.md` E2: All 20 suites passed, 472 assertions, 0 failed - adds `perf_indexes.test.sql`) |
| Unit tests passed / skipped | 431 passed (41 files; skipped not reported) | 432 passed / 0 skipped with the audit DB (41 files); 425 passed / 7 skipped without it (37 + 4 files) | `pnpm --filter @bershama/web test` (`baseline.md`; `verification.md` E3) |
| Browser journeys passed | `not measured` - no baseline browser run in the evidence (the CI Browser job was already failing on `dev`) | 41 passed / 4 failed / 10 skipped | E4, the 7-spec Playwright set (`verification.md`; the 4 failures are pre-existing on `dev` and accepted) |
| LOC `apps/web/src` | 70501 | 60026 | `git ls-files -z 'apps/web/src/**' \| xargs -0 wc -l \| tail -1` (`baseline.md`; `debloat.md` D6/D8) |
| Files `apps/web/src` | 300 | 238 | `git ls-files 'apps/web/src/**' \| wc -l` (`baseline.md`; `debloat.md` D6/D8) |
| Direct deps / dev deps | 41 / 20 | 34 / 18 | `node -e "const p=require('./apps/web/package.json');..."` (`baseline.md`; `debloat.md` D6) |
| Unused deps (knip/depcheck) | knip: 7 deps + 3 devDeps; depcheck: 4 deps + 3 devDeps | knip: 0 deps + 1 devDep (kept ambient types); no after depcheck figure was recorded | `pnpm dlx knip --include files,exports,dependencies --reporter compact`; `pnpm dlx depcheck --json` (`debloat.md` D3/D4/D6) |
| `.next` size (MB) | 1.7G | 1.7G | `du -sh apps/web/.next` (`baseline.md`; `debloat.md` D6) - both are `du`'s G figure, no MB value exists |
| First Load JS total (kB) | `not measured` | `not measured` | Next 16.3.6's route table has no Size/First Load JS columns (`debloat.md` D6) - the metric does not exist in this output |
| Build time (s) | 8 s elapsed (compiled 185 ms) | 7 s elapsed (compiled 180 ms) | build logs of `pnpm --filter @bershama/web build` (`debloat.md` D6/D8); warm-cache Turbopack, difference is noise |
| Lint / typecheck | lint: exit 0, 1 warning; typecheck: exit 0, no diagnostics | lint: 1 pre-existing warning, 0 errors; typecheck: clean | `pnpm --filter @bershama/web lint`, `pnpm --filter @bershama/web typecheck` (`baseline.md`; `debloat.md` D7) |

## What we changed / what we rejected

Database (Phase B, `db-changes.md`):

- **Changed:** one additive index in `supabase/migrations/0003_backend_perf.sql`: `requisitions_tenant_requested_idx on public.requisitions (tenant_id, requested_at desc)`. The requisitions query went from Seq Scan + Sort, 34 buffers, 0.306 ms to Index Scan, 5 buffers, 0.124 ms (-59 %); the page query 0.290 -> 0.130 ms (-55 %); no sort remains.
- **Rejected** (index dropped, no measured win): `audit_logs (occurred_at desc)` (-8 %), `proofs_of_delivery (tenant_id)` (-5 %), `delivery_returns (tenant_id)` (-11 %), `storage_locations (tenant_id)` (-10 %), `requisition_lines (tenant_id, requisition_id)` (-5 %, a prefix of an existing unique index). FK-only gaps: no new index needed (the pkey covers the measured query).
- **Deferred:** dropping the duplicate `cold_chain_readings` index and the 24 unused indexes - a fresh branch starts its counters at zero, so "unused" is not proof.

App layer (Phase C, `app-changes.md`):

- **Kept:** batches page merged 5 batches reads + 2 `withSession` blocks into 2 reads + 1 block (25 -> 10 batches calls, 120 -> 90 plumbing calls over 5 loads); stocktake merged 4 page queries + 2 blocks into 2 queries + 1 block (20 -> 10 page calls, 120 -> 90 plumbing); products page shows the real total (1002, was 200 of 1002) with a working page param; alerts badges count before LIMIT; each capped list in row 5 got a unique `, id` tiebreaker.
- **Rejected / deferred:** filtering requisition lines by the shown requisitions (no win: 0.421 -> 0.402 ms, 86 -> 118 buffers); bounding deliveries/distributor whole-table reads (nothing to measure at the audit scale); cross-request caching (no global reference reads exist, and tenant-scoped rows are never cached); Suspense streaming (no panel passes the measured-win bar; srt ~= ttfb); N+1 fixes (none were true N+1); stocktake sheet pagination (changes count-sheet semantics, deferred); batching the stocktake submission (deferred); throttling `api.touch()` (97.5 % of DB time, but it is an owner-approved DB-function change, rejected for this phase); merging the remaining duplicate reads (deferred, not measured).

## Notes

- Phase D's own matched pair is 70672 lines at `b8a4570` (after B/C) -> 60026; the table's Before uses `BASELINE_SHA`'s 70501 so the row spans the whole plan.
- `baseline.md` recorded `compiled in 5.6s` for the baseline build in a different run; only the matched debloat pair (8 s -> 7 s elapsed) is compared above.
- `.next` is a local build artifact: a later `du -sh` in this worktree shows 1.8G, so the 1.7G figures are the Phase D measurement, not a live invariant.
