-- ============================================================================
-- perf_indexes.test.sql
--
-- One assertion per index kept by Phase B, each naming the audit evidence
-- that justified it. The indexes are additive and defined in
-- supabase/migrations/0003_backend_perf.sql; this suite is the regression
-- guard that they still reach the schema after the migrations run.
--
-- Kept:
--   requisitions_tenant_requested_idx - requisitions list/dashboard sorted by
--     requested_at desc per tenant: Seq Scan + Sort (34 buffers, 0.306 ms)
--     became an Index Scan (5 buffers, 0.124 ms) on the seeded audit branch.
--     Evidence: docs/backend-optimization/db-changes.md#idx-requisitions-tenant-requested
-- ============================================================================

begin;

select plan(1);

select ok(
  to_regclass('public.requisitions_tenant_requested_idx') is not null,
  'requisitions_tenant_requested_idx exists: removes the seq scan + sort on the tenant requisitions list (db-changes.md#idx-requisitions-tenant-requested)'
);

select * from finish();

rollback;
