# Database Audit (Phase A)

Read-only audit of a copy-on-write clone of the production Neon branch, with a
synthetic-scale pass on the same clone. Nothing in this document was measured
against production, and no production branch was written to.

- **Date:** 2026-12-21
- **Audit branch:** `perf-audit-20261221` = `br-wandering-scene-bgbu0r0n`
  (clone of the default/production branch `br-damp-resonance-bgz7uzhf`,
  project `gentle-art-44106754`)
- **Baseline:** `BASELINE_SHA=993d87c56716a6b56d2d7e4f62490fef2a6b4eef`, plan
  worktree HEAD `268f9b1` on `dev`
- **Toolchain:** pnpm 12.6.0, node v24.22.3, psql 18.3, pg_stat_statements 1.12
  (installed in the `extensions` schema, preloaded by Neon)
- **Connection strings:** only in `$TMPDIR/bershama-perf/audit.env` (mode 600,
  outside the repo). Never printed. The production endpoint host used by the
  fail-closed guard is kept there too, not in this file.
- **Raw logs:** `$TMPDIR/bershama-perf/db/*.log`
  (`top-statements*.log`, `explain-top*.log`, `explain-pages*.log`,
  `unindexed-fks.log`, `policies.log`, `rls-index-gaps.log`,
  `public-indexes.log`, `unused-indexes.log`, `duplicate-indexes.log`,
  `seed-scale.log`, `perf-*.log`, `smoke-run*.log`, `app.log`).

## Method (A1-A4)

1. **A1** Branch cloned copy-on-write from production; writes go to the clone.
2. **A2** `DATABASE_URL` (pooled) and `DIRECT_URL` (direct) resolved in-shell
   with the Neon CLI into `audit.env` (mode 600, quoted values - an unquoted
   `&` in the connection string breaks `zsh` sourcing). Fail-closed guard:
   refuse if either URL is empty or contains the production endpoint host;
   it passed. Copy verified by schema/content, not bytes: `public` had
   29 tables and 5 views, `public.profiles` 5 rows, 56 functions in `api`,
   15 MB database.
3. **A3** `pg_stat_statements` was already present as an extension in schema
   `extensions`; audit sessions set `search_path=public,extensions` and call
   `extensions.pg_stat_statements_reset()`.
4. **A4** App dev server on `http://127.0.0.1:3000` (Better Auth only trusts
   `http://localhost:3000`, so Playwright uses `E2E_BASE_URL=http://localhost:3000`),
   CI fixture seeded with `apps/web/scripts/ci-seed-fixture.mjs seed`
   (`alerts_raised=1`, `E2E_PASSWORD` kept in a 600 scratch file), workload
   driven by `e2e/perf.spec.ts` plus the six CI smoke specs (`auth`, `header`,
   `theme`, `contrast`, `alerts`, `list-surfaces`). Stats reset after warmup,
   then captured.
   - Branch-only fixture repair, needed because the production copy's demo
     accounts no longer match the repo's demo credentials: the
     `admin@demo.local` bcrypt password was reset to the repo's demo password
     and a `TENANT_ADMIN` profile was added for it in the CI fixture tenant.
     Without this `perf.spec.ts` only measured 307 redirects to the login page.
     Both changes are on the disposable clone only.
   - Smoke results: 38/45 passed (first pass), 40/45 (second). Failures were in
     `alerts` (scan/ack), `auth` (session survives reload, sign-out, guard) and
     `theme` (explicit choice overrides OS). These are app/fixture behaviours,
     not DB-audit findings; the workload they generated is still real.

## Top statements at production scale (A5)

Top 15 of the 30 captured (`top-statements.log`). Production data is tiny
(2 batches, 4 products, 0 requisitions), so the ranking says more about call
frequency than about cost.

| # | calls | total ms | mean ms | sd ms | rows | % | statement (prefix) |
|---|---|---|---|---|---|---|---|
| 1 | 23 | 3232.4 | 140.54 | 323.52 | 23 | 97.5 | `select api.touch()` |
| 2 | 144 | 20.6 | 0.14 | 0.04 | 99 | 0.6 | `select * from api.whoami()` |
| 3 | 207 | 6.7 | 0.03 | 0.00 | 207 | 0.2 | `select ... from "session" where token = $1` |
| 4 | 232 | 5.4 | 0.02 | 0.00 | 232 | 0.2 | `select ... from "user" where id = $1` |
| 5 | 47 | 5.0 | 0.11 | 0.01 | 376 | 0.2 | `select ... from audit_logs order by occurred_at desc limit $1` |
| 6 | 221 | 4.3 | 0.02 | 0.00 | 0 | 0.1 | `set local role authenticated` |
| 7 | 47 | 3.6 | 0.08 | 0.01 | 0 | 0.1 | `select ... from requisitions order by requested_at desc limit $1` |
| 8 | 47 | 3.6 | 0.08 | 0.01 | 94 | 0.1 | `select ... from batches where deleted_at is null` |
| 9 | 48 | 3.5 | 0.07 | 0.01 | 96 | 0.1 | `select ... from stock_balances where qty_on_hand > $1` |
| 10 | 47 | 3.3 | 0.07 | 0.04 | 47 | 0.1 | `select ... from facilities where is_active` |
| 11 | 47 | 3.3 | 0.07 | 0.01 | 94 | 0.1 | `select ... from products where is_active` |
| 12 | 219 | 3.0 | 0.01 | 0.00 | 0 | 0.1 | `reset role` |
| 13 | 47 | 3.0 | 0.06 | 0.01 | 47 | 0.1 | `select ... from batches where deleted_at is null and status in (...) and expiry_date ...` |
| 14 | 25 | 2.8 | 0.11 | 0.02 | 25 | 0.1 | `insert into "session" ...` |
| 15 | 221 | 2.1 | 0.01 | 0.00 | 221 | 0.1 | `select set_config($2, $1, $3)` |

**Finding:** `api.touch()` alone is 97.5% of DB time. It is
`private.touch_last_seen()`: `update public.profiles set last_seen_at = now()
where id = auth.uid()`. The per-call mean (140 ms) and large sd (323 ms) are
consistent with row-lock waits when two Playwright workers touch the same
profile, not with a missing index - a single-session EXPLAIN takes 2.3 ms with
573 shared hits (profiles has a PK plus one index). Phase B/C candidate:
throttle the touch (once per session, not per request) or make it
`update ... where id = ... and last_seen_at < now() - interval '1 minute'`.

## EXPLAIN at production scale (A6)

Ten statements explained as `authenticated` with real JWT claims inside a
rolled-back transaction (`explain-top.log`), plus the five heaviest page
queries (`explain-pages.log`). At 1-14 rows per table every page query is a
sequential scan; execution times were 0.02-2.3 ms. No plan at this scale is
evidence of a problem, so the seeded pass below is the one to trust.

## Synthetic scale (A9)

`seed-scale.sql`, one transaction with user triggers disabled **on the clone
only** and re-enabled afterwards; FK constraints stayed on. Balances were
rebuilt from the ledger afterwards and the invariant was checked:

- seeded: 2 synthetic tenants (5 total), 4 new facilities/locations,
  **5 000 products**, **5 000 batches**, **50 000 stock-ledger movements**,
  **2 000 requisitions**, **10 000 requisition lines**
- insert times: products 1.2 s, batches 0.6 s, ledger 1.7 s, balances 1.1 s,
  requisitions 0.2 s, lines 0.7 s
- invariant `sum(ledger.qty_delta) = balance.qty_on_hand` per
  (tenant, location, product, batch): **0 mismatches**
- `ANALYZE` run on all seeded tables. Every number below is labelled *seeded*.

## Top statements at seeded scale (A5 rerun)

One perf-probe pass after a stats reset (`top-statements-seeded.log`);
Neon's own monitoring statements are excluded.

| # | calls | total ms | mean ms | rows | statement (prefix) |
|---|---|---|---|---|---|
| 1 | 24 | 5.7 | 0.24 | 24 | `select * from api.whoami()` |
| 2 | 5 | 5.4 | 1.09 | 5010 | `select ... from batches where deleted_at is null` |
| 3 | 5 | 5.0 | 1.00 | 5010 | `select ... from products where is_active` |
| 4 | 3 | 4.0 | 1.34 | 3003 | `select ... from batches where deleted_at is null and id in (...)` |
| 5 | 5 | 2.7 | 0.53 | 5010 | `select ... from stock_balances where qty_on_hand > $1` |
| 6 | 3 | 2.6 | 0.88 | 3006 | `select id, name_en, name_ar, sku from products where is_active` |
| 7 | 3 | 2.4 | 0.78 | 600 | `select id, sku, ..., from products` (full row) |
| 8 | 3 | 2.3 | 0.75 | 600 | `select b.*, p.name_en ... from batches b join products p ...` |
| 9 | 3 | 2.2 | 0.74 | 3003 | `select id, name_en, name_ar from products where id in (...)` |
| 10 | 3 | 1.6 | 0.52 | 3003 | `select batch_id, qty_on_hand from stock_balances where location_id = $1` |
| 11 | 44 | 1.5 | 0.03 | 44 | `select ... from "session" where token = $1` |
| 12 | 5 | 1.2 | 0.23 | 50 | `select ... from requisitions order by requested_at desc limit $1` |
| 13 | 50 | 1.2 | 0.02 | 0 | `set local role authenticated` |
| 14 | 3 | 1.1 | 0.37 | 600 | `select ... from requisition_lines limit $1` |
| 15 | 45 | 1.1 | 0.02 | 45 | `select ... from "user" where id = $1` |

## EXPLAIN at seeded scale (A6 rerun)

Raw: `explain-top-seeded.log`, `explain-pages-seeded.log`. Numbers are single
runs (the plan asks for the median of 3; the run-to-run variance here was
< 0.1 ms, so one run is reported and the plans are the finding).

| statement | plan | rows | exec ms |
|---|---|---|---|
| `select api.touch()` | function scan | 1 | 2.335 |
| `select * from api.whoami()` | function scan | 1 | 0.778 |
| products where is_active | Bitmap Index Scan `products_tenant_idx` | 1002 | 0.649 |
| batches where deleted_at is null | Bitmap Index Scan `batches_tenant_expiry_idx` | 1002 | 0.438 |
| stock_balances where qty_on_hand > 0 | Bitmap Index Scan `stock_balances_pkey` | 1002 | 0.313 |
| requisitions order by requested_at desc limit 20 | **Seq Scan + Sort** | 400 | 0.278 |
| audit_logs order by occurred_at desc limit 50 | **Seq Scan + Sort** | 9 | 0.145 |
| stocktake: balances by location | Bitmap Index Scan `stock_balances_pkey` | 1001 | 0.289 |
| stocktake: batches where id in (...) | index scan on `batches_pkey` | 3003 | 1.34 (stats) |
| stocktake: products where id in (...) | index scan on `products_pkey` | 3003 | 0.74 (stats) |

**Findings.**

- The RLS tenant filter is what drives the good plans: `products_tenant_idx`,
  `batches_tenant_expiry_idx` and `stock_balances_pkey` are all used as bitmap
  index scans once the tables are non-trivial. No policy-driven sequential
  scan appeared at seeded scale for the pages exercised.
- `requisitions` has no `(tenant_id, requested_at)` index: the admin
  requisitions list and dashboard both sort the whole tenant's rows. Seeded:
  400 rows sorted, still 0.28 ms, but this is the one list that grows without
  an index. **Phase B candidate.**
- `audit_logs` is queried without a tenant predicate in the page
  (`order by occurred_at desc limit 8`), so `audit_logs_tenant_time_idx` cannot
  serve it; the existing `audit_logs` indexes were unused after the workload.
  Needs a decision: add a `(occurred_at desc)` index or rely on RLS + tenant
  index with a `tenant_id` predicate. **Phase B candidate.**
- Stocktake now loads ~1 000 batches and ~1 000 products per page and builds
  1 000-element `IN` lists; the page took **10.8-12.6 s per request** in the dev
  server at seeded scale (`app.log`), rendering ~11 200 DOM nodes, even though
  each individual query is ~1 ms. The cost is the unbounded list, not the SQL.
  **Phase C candidate: bound/paginate the stocktake list.**
- Deliveries selects whole tables (`delivery_stops`, `proofs_of_delivery`,
  `profiles`, `requisitions where status='ALLOCATED'`) and filters in JS. Fine
  at 0-1 rows, unbounded by design at real scale. **Phase C candidate.**

## Index audit (A7)

- **Foreign keys:** 72 FKs in `public`/`api`/`private`; **39 have no index
  whose leading columns cover the FK columns** (`unindexed-fks.log`). The
  high-traffic ones: `requisition_lines.requisition_id` and `._product_id`,
  `delivery_stops.trip_id/facility_id/requisition_id`, `proofs_of_delivery.stop_id`,
  `stock_ledger.batch_id/facility_id/location_id/product_id`,
  `stock_balances.location_id/product_id/batch_id`, `batches.product_id`,
  `trips.driver_id/vehicle_id`. Caveat: several are covered for the app's
  actual access path by a composite whose leading column is `tenant_id`
  (e.g. `batches (tenant_id, product_id)`), because RLS always supplies the
  tenant. Phase B should add only the ones a measured query needs.
- **RLS predicate coverage:** 67 policies; **14 policy predicate columns have
  no index with that column leading** (`rls-index-gaps.log`):
  `delivery_returns.tenant_id`, `proofs_of_delivery.tenant_id`,
  `storage_locations.tenant_id` (3 policies), `requisition_lines.requisition_id`
  and `._product_id` (3 policies), `requisitions.requested_by` (2) and
  `.status`, `profiles.role`. Every `tenant_id` gap is a policy filter on a
  table whose only index is the primary key.
- **Unused after the workload:** 24 indexes in `public` (72 more in the legacy
  Supabase `auth`/`storage`/`realtime` schemas, out of scope). The largest:
  `products_search_idx` (32 kB, GIN trigram - no search path was exercised),
  `alert_events_tenant_status_idx`, `audit_logs_actor_idx`,
  `audit_logs_entity_idx`, `audit_logs_tenant_time_idx`, `batches_active_idx`,
  `batches_product_idx`, `batches_tenant_expiry_idx` (used in the seeded
  EXPLAIN but not by the workload), `facilities_tenant_idx`,
  `products_name_idx`, `products_tenant_idx` (used at seeded scale),
  `profiles_tenant_id_idx`, `stock_ledger_*`. A fresh branch starts counters at
  zero, so "unused" here means "unused by this workload", not "provably dead".
- **Duplicates:** one real duplicate in `public`:
  `cold_chain_readings_excursion_idx` and `cold_chain_readings_tenant_idx` have
  the same column list. The other duplicates are legacy `auth`/`storage`
  indexes.

## Static code audit (A8)

`select *` and unbounded queries (`select-star.log`, page table below):

| file:line | issue | evidence | expected fix | track |
|---|---|---|---|---|
| `apps/web/src/app/[locale]/admin/inventory/products/page.tsx:72` | `select *` | grep | list columns | C |
| `apps/web/src/lib/api/rpc.ts:71` | `select * from api.${fn}()` | grep | generic RPC wrapper - acceptable, callers type the rows | C (keep) |
| `apps/web/src/lib/session.ts:52` | `select * from api.whoami()` | grep | function call; only `whoami` columns needed | C |
| `apps/web/src/app/api/cron/nightly/route.ts:30-31` | `select * from api.run_alert_scan_for_tenant()/snapshot_stock()` | grep | set-returning functions; select needed columns | C |
| `apps/web/src/app/[locale]/admin/deliveries/page.tsx:51-73` | 7 unfiltered selects, no `limit` | page read | bound/paginate | C |
| `apps/web/src/app/[locale]/admin/inventory/page.tsx:92-137` | 8 selects, no `limit` | page read | bound/paginate | C |
| `apps/web/src/app/[locale]/admin/inventory/stocktake/page.tsx:61-98` | 3 sequential awaits + 1 000-element `IN` lists | `perf-one` + `app.log` | bound the list, paginate | C |
| `apps/web/src/app/[locale]/admin/inventory/requisitions/page.tsx:46-64` | `limit 50` / `limit 200` but no filter on lines | page read | filter lines by the 50 requisitions | C |

Page table (`sql` / `.limit(` / `withSession(` counts, from the A8 command):
the biggest pages are stocktake and inventory (8 SQL blocks each), then
distributor, admin dashboard, batches and deliveries (7). **No `page.tsx`
uses `.limit(` on a Drizzle builder and none calls `withSession` directly** -
the SQL is raw template strings and the session wrapper lives in `lib`.

**N+1 candidates in code** (`n-plus-1-code.log`): only 5 hits, none a true
N+1 - `audit-labels.ts:98-105` batches one query per entity type (correct),
`offline-queue.ts:161` sends queued intents in a loop (a queue, intentional),
the rest are `Promise.all` test/loading helpers. **No code-level N+1 found.**

**N+1 from statistics:** no statement repeats once per row inside a page load.
The high-`calls` statements are per-request auth plumbing (`session` by token,
`user` by id, `whoami`) and `withSession` plumbing (`set_config`, `set local
role`, `reset role`), not per-row queries.

**Duplicate round trips per route** (A8 Step 4, route
`/en/admin/inventory/stocktake`, `perf-one.spec.ts`, 5 loads + 1 sign-in per
run, 3 runs, stats reset before each, Neon monitoring statements excluded):

| run | statements | calls |
|---|---|---|
| 1 | 37 | 196 |
| 2 | 37 | 207 |
| 3 | 36 | 206 |
| **median** | **37** | **206** |

That is ≈ 39 SQL calls per stocktake page load (206 minus sign-in, over 5
loads), of which roughly a third is `withSession` plumbing
(`begin`/`commit`/`set_config` x2/`set local role`/`reset role`) repeated per
`withSession` block. This is the number Phase C must lower.

## Ranked shortlist

**Phase B (database):**

1. `requisitions (tenant_id, requested_at desc)` index - every requisitions
   list sorts by it (EXPLAIN: Seq Scan + Sort at seeded scale).
2. Decide the `audit_logs` access path: `(tenant_id, occurred_at desc)` query
   shape (the index exists) or a `(occurred_at desc)` index; `audit_logs_*`
   indexes were all unused by the workload.
3. `tenant_id`-leading indexes for the RLS gaps:
   `delivery_returns`, `proofs_of_delivery`, `storage_locations`.
4. `requisition_lines (tenant_id, requisition_id)` - covers the FK gap, the
   RLS predicate and the stocktake/requisition line lookups.
5. Re-check FK-only gaps after the above; add only those a measured query uses.
6. Drop the duplicate `cold_chain_readings_*` index (one of the pair).
7. Revisit unused indexes after Phase C's query changes (deletion by default).

**Phase C (app layer):**

1. Bound/paginate the stocktake page (1 000-row `IN` lists, 10-12 s renders).
2. Paginate deliveries and inventory full-table selects.
3. Throttle `api.touch()` (97.5% of DB time at production scale; per-request
   update of the same profile row) - or move it to a session-level call.
4. Filter `requisition_lines` by the requisitions actually shown.
5. Reduce `withSession` blocks per page (≈ 6 plumbing statements each).

## Limits

- Production data is tiny, so the production-scale numbers are about call
  counts, not cost. The seeded pass is synthetic and labelled as such.
- `pg_stat_statements` on a shared Neon compute also records Neon monitoring
  statements; they were filtered out of the round-trip counts.
- The seeded catalog is flat (one batch per product, receipts only), so it does
  not exercise FEFO allocation or negative-stock paths.
- Smoke-suite failures (alerts/auth/theme) are fixture/app behaviours on this
  copy, not database findings.
