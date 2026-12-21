-- 0003_backend_perf.sql
--
-- Additive indexes kept by Phase B (backend optimization). Each one was
-- measured on the disposable audit branch before/after with
-- explain (analyze, buffers) at the same seeded data state and kept only when
-- it removed a seq scan or cut shared reads / execution time by >= 20%.
-- Rejected candidates, numbers and follow-ups live in
-- docs/backend-optimization/db-changes.md.
--
-- Indexes only: no table, policy, function or column change.
--
-- Plain create index, not concurrently: migration runners (Supabase CLI among
-- them) apply this file inside a transaction, where CREATE INDEX CONCURRENTLY
-- is not allowed. The table is small (16 MB in production), so the build is
-- sub-second. If it grows, apply the concurrent form by hand before deploying
-- and this statement becomes a no-op:
--   create index concurrently if not exists requisitions_tenant_requested_idx
--     on public.requisitions (tenant_id, requested_at desc);
set lock_timeout = '5s';

-- requisitions list and dashboard both sort the tenant's rows by
-- requested_at desc; before this the plan was Seq Scan + top-N Sort over the
-- whole tenant (34 shared buffers, 0.306 ms) and after it is an Index Scan
-- (5 shared buffers, 0.124 ms).
-- proof: docs/backend-optimization/db-changes.md#idx-requisitions-tenant-requested
create index if not exists requisitions_tenant_requested_idx
  on public.requisitions (tenant_id, requested_at desc);
