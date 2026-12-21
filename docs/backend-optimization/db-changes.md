# Database changes (Phase B)

Measured on the disposable audit branch `perf-audit-20261221` =
`br-wandering-scene-bgbu0r0n` (clone of production, never production itself),
after the A9 seeded pass: 5 tenants, 5 000 products, 5 000 batches,
50 000 stock-ledger movements, 2 000 requisitions, 10 000 requisition lines.
Queries and literals are the A6 ones (`explain-top.sql`, `explain-pages.sql`):
`authenticated` role, JWT `sub=842b3427-8f57-4806-8150-b4bffc0eca23`, the
`22222222-…-000000000001` tenant, inside `begin; … rollback;`.

Method: median of 3 `explain (analyze, buffers)` runs per state; the index was
created on the branch, the table `analyze`d, the same command and data state
re-run, and the index dropped again unless it removed a seq scan or cut shared
reads / execution time by ≥ 20 % (`docs/BACKEND-OPTIMIZATION-PLAN.md` Phase B).
Raw logs: `$TMPDIR/bershama-perf/b1/`.

## Summary

| # | Candidate | Before (median) | After (median) | Verdict | Migration line |
|---|---|---|---|---|---|
| 1 | `requisitions (tenant_id, requested_at desc)` | Seq Scan + Sort, 34 buffers, 0.306 ms | Index Scan, 5 buffers, 0.124 ms | **kept** (−59 % time, −85 % buffers, seq scan and sort gone) | `create index if not exists requisitions_tenant_requested_idx on public.requisitions (tenant_id, requested_at desc);` |
| 2 | `audit_logs (occurred_at desc)` | Seq Scan + Sort, 7 buffers, 0.145 ms | Seq Scan + Sort, 7 buffers, 0.133 ms | rejected (−8 %, noise, seq scan stays) | – |
| 3a | `proofs_of_delivery (tenant_id)` | Seq Scan, 1 buffer, 0.040 ms | Seq Scan, 2 buffers, 0.038 ms | rejected (−5 %, noise) | – |
| 3b | `delivery_returns (tenant_id)` | Index Scan `stop_id`, 2 buffers, 0.035 ms | Seq Scan, 3 buffers, 0.031 ms | rejected (−11 %, noise; 0 rows) | – |
| 3c | `storage_locations (tenant_id)` | Seq Scan, 2 buffers, 0.109 ms | Seq Scan, 2 buffers, 0.098 ms | rejected (−10 %, noise; 2 rows visible) | – |
| 4 | `requisition_lines (tenant_id, requisition_id)` | Seq Scan, 16 buffers, 0.188 ms | Seq Scan, 16 buffers, 0.179 ms | rejected (−5 %; prefix of the existing unique index) | – |
| 5 | FK-only gaps | P3 uses `stock_balances_pkey` (tenant_id, location_id, …) | – | no new index | – |
| 6 | duplicate `cold_chain_readings` index | – | – | follow-up only, see below | – |
| 7 | revisit unused indexes | – | – | deferred to after Phase C | – |

## idx-requisitions-tenant-requested

**Kept.** `requisitions_tenant_requested_idx` on
`public.requisitions (tenant_id, requested_at desc)`.

- Query A6 q6 (`limit 20`) and page P5 (`limit 50`), both
  `… from requisitions order by requested_at desc limit $n` under RLS.
- BEFORE: `Seq Scan on requisitions` (400 rows, 1 600 removed by the tenant
  filter) + `top-N heapsort`. 34 shared hit buffers.
  q6 runs 0.796 / 0.279 / 0.306 ms → median **0.306 ms**;
  P5 runs 0.293 / 0.290 / 0.287 → median **0.290 ms**.
- AFTER: `Index Scan using requisitions_tenant_requested_idx`, 5 shared hit
  buffers, no sort.
  q6 runs 0.631 / 0.124 / 0.109 → median **0.124 ms** (−59 %);
  P5 runs 0.133 / 0.128 / 0.130 → median **0.130 ms** (−55 %).
- Write path (`update requisitions set status = status where id = …`,
  rolled back): 3.008 ms before → 1.424 ms after (single warm runs; one extra
  index entry, no plan regression).
- Migration line:
  `create index if not exists requisitions_tenant_requested_idx on public.requisitions (tenant_id, requested_at desc);`

## idx-audit-logs-access-path

**Rejected as an index; decision recorded.** Tested
`audit_logs (occurred_at desc)`:

- BEFORE (q5, `limit 50`): Seq Scan + Sort, 9 rows visible, 7 buffers,
  runs 0.981 / 0.125 / 0.145 → median **0.145 ms**.
- AFTER: still Seq Scan + Sort (all 21 rows fit one page, the limit is larger
  than the table), 7 buffers, runs 1.037 / 0.148 / 0.133 → median **0.133 ms**
  (−8 %, noise). Index dropped on the branch.

Decision: the page query has no tenant predicate
(`order by occurred_at desc limit 8`), so the existing
`audit_logs_tenant_time_idx (tenant_id, occurred_at desc)` cannot serve the
global ordering. Give the page query a `tenant_id` predicate in Phase C (RLS
already scopes it) and the existing index applies; re-evaluate a
`(occurred_at desc)` index only once `audit_logs` is large. All `audit_logs_*`
indexes had `idx_scan = 0` in the workload.

## idx-rls-tenant-gaps

**Rejected.** One `(tenant_id)` index per table, measured on its real page
query, each dropped after measurement:

- `proofs_of_delivery` (P4 select): Seq Scan 1 buffer **0.040 ms** →
  Seq Scan 2 buffers **0.038 ms**. 0 rows.
- `delivery_returns` (driver `stop_id in (…)`): Index Scan
  `delivery_returns_stop_id_key` 2 buffers **0.035 ms** → Seq Scan 3 buffers
  **0.031 ms**. 0 rows; the FK is already unique-indexed.
- `storage_locations` (stocktake list): Seq Scan 2 buffers **0.109 ms** →
  Seq Scan 2 buffers **0.098 ms**. 6 rows, 2 visible.

All within noise, no plan change. The audit calls these RLS gaps, but at the
current data volume the planner stays on a seq scan; adding the indexes now
would be unmeasured storage.

## idx-requisition-lines-tenant-requisition

**Rejected.** `requisition_lines (tenant_id, requisition_id)`:

- BEFORE (P5 `limit 200`): Seq Scan, 16 buffers, runs 0.775 / 0.170 / 0.188 →
  median **0.188 ms**.
- AFTER: Seq Scan, 16 buffers, runs 0.624 / 0.176 / 0.179 → median
  **0.179 ms** (−5 %). The filtered shape (lines of the 50 shown
  requisitions) went 0.293 → 0.308 ms (+5 %, Bitmap Heap Scan).
- The existing unique index `requisition_lines_tenant_product_key`
  `(tenant_id, requisition_id, product_id)` already has `tenant_id` leading,
  so the candidate was a prefix duplicate. Dropped on the branch.

## idx-fk-only-gaps

**Re-checked, no new index.** Against the A6 queries:

- `stock_balances.location_id` (P3, stocktake balances per location):
  `Bitmap Index Scan on stock_balances_pkey (tenant_id, location_id,
  product_id, batch_id)`, runs 0.763 / 0.289 / 0.272 → median **0.289 ms**.
  RLS supplies the leading tenant column, so the pkey already serves it.
- `batches.product_id` is served by `batches_product_idx (tenant_id,
  product_id)`; `delivery_stops.trip_id/facility_id` by `delivery_stops_leg
  (tenant_id, trip_id, facility_id)`; `proofs_of_delivery.stop_id` by its
  unique index.
- `stock_ledger.*`, `trips.driver_id/vehicle_id` have no measured query that
  filters on them (the pages select whole tables; that is Phase C's
  pagination work).

## follow-up-cold-chain-duplicate

**Follow-up, not in 0003** (0003 is additive only). `public.cold_chain_readings`
has `cold_chain_readings_excursion_idx (tenant_id, read_at desc) WHERE
is_excursion` and `cold_chain_readings_tenant_idx (tenant_id, read_at desc)`:
the partial index has the same columns and order, so the full index serves
every query the partial one can, only larger. If production `idx_scan` shows
the partial one adds nothing, drop it in a later migration:

```sql
drop index concurrently if exists public.cold_chain_readings_excursion_idx;
```

Not done here because it is a removal, and because "unused" on a fresh branch
is not evidence (counters start at zero).

## deferred-unused-indexes

**Deferred to after Phase C** (shortlist item 7). 24 public indexes were
unused by the audit workload; a fresh branch starts counters at zero, so they
are not provably dead. Re-run the unused/duplicate query after Phase C changes
the query shapes, then delete by default.

## Guard

`grep -nEi 'drop (table|schema|extension)|alter policy|create policy|security definer|alter table' supabase/migrations/0003_backend_perf.sql` → no match (`ok: indexes only`).
