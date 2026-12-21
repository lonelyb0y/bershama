# App Layer Changes (Phase C-change)

Executed against the audit branch (`perf-audit-20261221`) with the dev server
Phase A left on `http://localhost:3000`, on branch `dev`. Raw evidence is under
`$TMPDIR/bershama-perf/app/` (`$TMPDIR` = `$HOME/second-brain/scratch`); this
document keeps only the summarized numbers and the commands that produced them.

Measurement method (exact commands, run from `apps/web` with the audit-branch
env; raw logs stay in `$TMPDIR/bershama-perf/app/`):

```bash
export TMPDIR="$HOME/second-brain/scratch" TMP="$TMPDIR" TEMP="$TMPDIR"
cd apps/web
set -a; . "$TMPDIR/bershama-perf/audit.env"; set +a
psql "$DIRECT_URL" -qAtc "select extensions.pg_stat_statements_reset()"
PERF_PATH=/en/admin/inventory/batches E2E_BASE_URL=http://localhost:3000 \
  npx playwright test e2e/perf-one.spec.ts --reporter=line
psql "$DIRECT_URL" -qAtc "select calls || ' | ' || round(total_exec_time::numeric,1) || 'ms | ' || left(regexp_replace(query, '\s+', ' ', 'g'), 160) from extensions.pg_stat_statements where query not ilike '%pg_stat_statements%' order by calls desc limit 40"
```

`PERF_PATH` was `/en/admin/inventory/batches`, `/en/admin/inventory/stocktake`
and `/en/admin` for the before/after runs; the second psql dump was narrowed
with `where query ilike '%from batches%'` (or the equivalent) to read one
route's statements. The probe also signs in and loads the post-sign-in
dashboard, which is constant across runs. Calls, not wall time, are the metric
for round-trip changes: the dev server's render cost dominates TTFB (C1: srt ≈
ttfb), so TTFB differences of a few hundred ms are noise and are not claimed
as wins.

## Kept

| # | task | route / file | metric before | metric after | verdict | evidence | test added |
|---|---|---|---|---|---|---|---|
| 1 | C6 | `/en/admin/inventory/batches` — `batches/page.tsx` | 2 page-owned `withSession` blocks and 5 batches reads per load (list + 4 counts): 25 batches calls + 120 plumbing calls over 5 loads | 1 page-owned block and 2 batches reads (list + 1 aggregate): 10 batches calls + 90 plumbing calls over 5 loads | kept | `c6-batches-before.log`, `c6-batches-after.log`, `c6-after-batches-stats.txt` | `pages.integration.test.ts`: the four `StatTile` figures equal the canonical four counts under RLS |
| 2 | C10 | `/en/admin/inventory/stocktake` — `stocktake/page.tsx` | 2 page-owned `withSession` blocks and 4 page queries per load (locations; balances; batches IN; products IN): 20 page calls + 120 plumbing over 5 loads | 1 page-owned block and 2 page queries (locations + one join): 10 page calls + 90 plumbing over 5 loads | kept | `c10-stocktake-before.log`, `c10-stocktake-after.log`, `c10-before-stocktake-stats.txt` | `pages.integration.test.ts`: the `CountSheet` rows equal the old three-query composition (multiset; no ORDER BY existed before); `e2e/stocktake.spec.ts` 2/2 |
| 3 | C9 | `/en/admin/inventory/products` — `products/page.tsx` | footer and subtitle printed the capped list length as the total: 200 of 1002 rows for the fixture tenant; `page` param ignored | footer/subtitle print `count(*) over ()`: 1002; `?page=N` offsets by 200, prev/next links, `order by name_en, id` | kept | psql window proof above; `page.test.tsx` | `page.test.tsx`: 250 fixtures -> page 1 shows 200 with total 250, page 2 shows 50 starting at the 201st, no overlap |
| 4 | C9 | `/en/admin/alerts` — `alerts/page.tsx` | badges counted only the 200 capped rows (`rows.filter(...).length`) | `count(*) filter (where status = ...) over ()` counts the whole set before LIMIT; `order by first_seen_at desc, id` | kept | statement semantics (window aggregates run before LIMIT); only 1 alert row exists, so no runtime delta is claimed | e2e `list-surfaces` visits the page (green) |
| 5 | C9 | capped lists in `admin/page.tsx`, `distributor/page.tsx`, `admin/deliveries/page.tsx`, `admin/inventory/requisitions/page.tsx`, `pharmacy/page.tsx`, `driver/page.tsx` | `order by <non-unique column>` under a LIMIT (ties could drop/duplicate a row between pages) | `order by <column>, id` (unique tiebreaker) | kept | code diff; no numeric metric (ordering only) | covered by the existing page/e2e suites |

C6/C10 statement counts come from the snapshot block of each log
(`sum(calls)` excluding `pg_stat_statements` self-queries) plus the per-query
dump; the Neon monitoring statements are the bulk of the raw total and are
excluded from these figures.

C9 products total, proved in SQL (fixture tenant):

```sql
with t as (select id from public.tenants where slug='ci-fixture')
select 'real total', count(*) from public.products where tenant_id = (select id from t)
union all select 'capped list (old total)', count(*) from (select id from public.products where tenant_id=(select id from t) order by name_en, id limit 200) capped
union all select 'window total (new total)', max(total) from (select count(*) over () as total from public.products where tenant_id=(select id from t) order by name_en, id limit 200) w;
-- real total          | 1002
-- capped list (old)   | 200
-- window total (new)  | 1002
```

## Reverted / rejected

| # | task | candidate | why not |
|---|---|---|---|
| 6 | C10 | `requisition_lines` filtered by the 50 listed requisitions (db-audit Phase C #4) | Implemented, then reverted: no measured win. `EXPLAIN (ANALYZE, BUFFERS)` under RLS: unfiltered `limit 200` = 0.421 ms / 86 shared hits; filtered = 0.402 ms / 118 shared hits (Hash Semi Join over the Phase B index). It changes which lines are relevant, but costs buffers and saves no time at the audit scale. Evidence: `c9-requisition-lines-explain.log`. |
| 7 | C10 | Bound deliveries whole-table reads (`delivery_stops`, `proofs_of_delivery`, `profiles`, allocated `requisitions`) | Nothing to measure on the audit branch: `delivery_stops` = 1 row, `proofs_of_delivery` = 0, `trips` = 1, allocated `requisitions` = 0, `profiles` = 6. A bound is a scale hypothesis, not a measured win; per the plan's no-unmeasured-claims rule it was not changed. |
| 8 | C7 | Cross-request cache for global reference data (`unstable_cache`/`"use cache"`) | No global reference read exists to cache: every page reference table (`products`, `facilities`, `dosage_forms`, `storage_locations`) has `tenant_id NOT NULL`, and `tenants` is the only global table (audit C3). Caching tenant-scoped rows across requests is the plan's failure mode #1, so no cache was added. |
| 9 | C8 | Suspense-stream a slow panel | No panel passes the measured-win bar. C1 shows srt ≈ ttfb, and A6 explains each page query at 0.3-0.65 ms, so the seconds are dev-server React/RSC render, not one panel's await. Splitting a panel out of the page's single transaction adds a 6-statement `withSession` block per streamed panel, and the current dashboard TTFB baseline (1.6 s, `c11-dashboard-before.log`) is already too noisy to resolve the tens-of-ms a panel boundary could save. No boundary was added rather than keeping an unproven one. |
| 10 | C11 | Fix N+1 loops | A8 found 5 code hits and none is a true N+1; the only per-row lookups left are in-memory `.find()` over lists of ~1 000 (dashboard/distributor/analytics). At the fixture tenant's measured scale (1 002 batches, 1 002 balances, 10 002 ledger rows) that is ~10^6-10^7 comparisons, milliseconds, and a Map refactor showed no TTFB delta to claim. No SQL N+1 remains. |
| 11 | C10 | Bound/paginate the stocktake sheet itself (db-audit Phase C #1: 1 000-row `IN` lists, 10-12 s renders) | Deferred. Row 2 removed the two `IN` lists and one transaction, but the sheet still lists every balance on purpose: it is a count sheet, and hiding lines behind a page param changes what a stocktake is and needs count-sheet UI + validation of its own. Pagination was therefore not added and its 10-12 s render was not re-measured (no page param exists to measure). |
| 12 | C6 | Merge the duplicate batch reads on `/admin/inventory` (batches x4, products x2), `/admin` and `/distributor` (batches x2) | Deferred, not measured. The batches-page merge (row 1) is the same pattern, but on the dashboard/distributor the second read is the expiring subset with a different projection and filter, so it needs the JS-filter merge the audit describes, and the inventory hub has no page-level test of its own. The round-trip saving per route was not re-measured in this session, so no number is claimed. |
| 13 | C10 | Bound the distributor whole-table selects (`products`, `batches`, `stock_balances`, `delivery_stops`) | Rejected as specified. `products`/`batches`/`stock_balances` feed JS aggregates over the whole tenant (a bound would change the figures), and at the audit scale they are ~1 000 rows per tenant, milliseconds (A6). `delivery_stops` is 1 row on the audit branch (row 7). Not measured beyond that; no bound was added. |
| 14 | C11 | Batch the stocktake submission (each counted line is its own server action + `withSession` transaction, up to 500 per sheet) | Deferred. It changes the server-action contract and the count-sheet client flow: a batch action needs its own validation, partial-failure handling and error UI, which is app behaviour beyond this task's brief. Not measured. |
| 15 | session floor | Throttle `api.touch()` (97.5 % of DB time at production scale; per-request update of the same profile row, or move it to a session-level call) | Rejected for this task. `api.touch()` is a `security definer` database function called from `lib/session.ts`; throttling or demoting it is an owner-approved DB-function/auth-behaviour change, not an index or app-page tweak, and this phase's write set is app pages. Not measured here - the 97.5 % figure is Phase A's (`db-audit.md`). |
| 16 | C6 | Reduce `withSession` blocks per page (≈ 6 plumbing statements each) | Partially kept: batches (row 1) and stocktake (row 2) each lost one page-owned block per load (plumbing 120 -> 90 calls over 5 loads on both routes). The remaining blocks on other routes group independent reads and were not merged or measured further; the session block itself is already shared per request. |

## Notes

- TTFB before/after for C6 and C10: batches 1581 -> 1630 ms p50, stocktake
  1800 -> 1776 ms p50. Both are inside the dev-server noise and are recorded
  as *not* wins; the wins are the call counts above.
- The stocktake join keeps every validation and RLS property: it runs in the
  same `withUserSession` claim scope, and each joined table still has its own
  policy applied. The sheet rows match the old composition exactly (tested).
