-- ============================================================================
-- alert_scan_tenants.test.sql
--
-- The nightly alert scan is a machine job: no user session, so it has to decide
-- whose alerts it is raising. It used to decide by hard-coding the demo tenant,
-- which does not exist in production -- the Vercel cron job failed with
-- "no tenant for the current session" while the stock snapshot succeeded.
--
-- These assertions prove the two things that fix must not get wrong:
--   1. every tenant with an active manager gets its own scan, and
--   2. nothing raised for one tenant is visible to, or attributed to, another.
-- ============================================================================

begin;

select plan(12);

-- ── fixtures: two tenants that can be scanned, one that cannot ─────────────────
--
-- The manager profiles are deliberately the only active ones these tenants have:
-- the scan impersonates one manager per tenant, so a tenant without one has to be
-- skipped rather than abort the whole run.

insert into public.tenants (id, slug, name_en, currency_code, vat_rate, timezone)
values
  ('77777777-0000-4000-8000-000000000001', 'scan-tenant-a', 'Scan Tenant A', 'EGP', 0.14, 'Africa/Cairo'),
  ('77777777-0000-4000-8000-000000000002', 'scan-tenant-b', 'Scan Tenant B', 'EGP', 0.14, 'Africa/Cairo'),
  ('77777777-0000-4000-8000-000000000003', 'scan-tenant-c', 'Scan Tenant C', 'EGP', 0.14, 'Africa/Cairo');

insert into auth.users (id, email, aud, role)
values
  ('77777777-0000-4000-8000-000000000011', 'manager-a@scan-test.local', 'authenticated', 'authenticated'),
  ('77777777-0000-4000-8000-000000000012', 'manager-b@scan-test.local', 'authenticated', 'authenticated');

insert into public.profiles (id, tenant_id, full_name, role, is_active)
values
  ('77777777-0000-4000-8000-000000000011', '77777777-0000-4000-8000-000000000001', 'Manager A', 'WAREHOUSE_MANAGER', true),
  ('77777777-0000-4000-8000-000000000012', '77777777-0000-4000-8000-000000000002', 'Manager B', 'WAREHOUSE_MANAGER', true);

insert into public.facilities (id, tenant_id, code, name_en, name_ar, kind, is_active)
values
  ('77777777-0000-4000-8000-000000000021', '77777777-0000-4000-8000-000000000001', 'WH', 'Warehouse A', 'مستودع أ', 'WAREHOUSE', true),
  ('77777777-0000-4000-8000-000000000022', '77777777-0000-4000-8000-000000000002', 'WH', 'Warehouse B', 'مستودع ب', 'WAREHOUSE', true);

insert into public.storage_locations (id, tenant_id, facility_id, code, name_en, name_ar, kind)
values
  ('77777777-0000-4000-8000-000000000031', '77777777-0000-4000-8000-000000000001', '77777777-0000-4000-8000-000000000021', 'A1', 'Ambient A1', 'محيط A1', 'AMBIENT'),
  ('77777777-0000-4000-8000-000000000032', '77777777-0000-4000-8000-000000000002', '77777777-0000-4000-8000-000000000022', 'B1', 'Ambient B1', 'محيط B1', 'AMBIENT');

insert into public.products (id, tenant_id, sku, name_en, name_ar, form, strength, pack_size, uom, shelf_life_months, is_active)
values
  ('77777777-0000-4000-8000-000000000041', '77777777-0000-4000-8000-000000000001', 'SCAN-A', 'Scan A', 'أقراص أ', 'TABLET', '500', 20, 'BOX', 24, true),
  ('77777777-0000-4000-8000-000000000042', '77777777-0000-4000-8000-000000000002', 'SCAN-B', 'Scan B', 'أقراص ب', 'TABLET', '500', 20, 'BOX', 24, true);

-- Expired yesterday and still holding stock: one guaranteed EXPIRED alert each.
insert into public.batches (id, tenant_id, product_id, lot_number, mfg_date, expiry_date, unit_cost_minor, status)
values
  ('77777777-0000-4000-8000-000000000051', '77777777-0000-4000-8000-000000000001', '77777777-0000-4000-8000-000000000041', 'LOT-A', current_date - 400, current_date - 1, 1000, 'RELEASED'),
  ('77777777-0000-4000-8000-000000000052', '77777777-0000-4000-8000-000000000002', '77777777-0000-4000-8000-000000000042', 'LOT-B', current_date - 400, current_date - 1, 1000, 'RELEASED');

insert into public.stock_balances (tenant_id, location_id, product_id, batch_id, qty_on_hand, qty_reserved)
values
  ('77777777-0000-4000-8000-000000000001', '77777777-0000-4000-8000-000000000031', '77777777-0000-4000-8000-000000000041', '77777777-0000-4000-8000-000000000051', 10, 0),
  ('77777777-0000-4000-8000-000000000002', '77777777-0000-4000-8000-000000000032', '77777777-0000-4000-8000-000000000042', '77777777-0000-4000-8000-000000000052', 10, 0);

-- ── first run ──────────────────────────────────────────────────────────────────
--
-- The seed's demo tenant is present too, so the exact total is not asserted;
-- what matters is that both fixture tenants were scanned.

create temp table first_scan as select * from api.run_alert_scan_for_tenant();

select ok(
  (select raised from first_scan) >= 2,
  'the scan raises alerts for at least the two fixture tenants'
);

select is(
  (select count(*) from public.alert_events
    where tenant_id = '77777777-0000-4000-8000-000000000001'
      and type = 'EXPIRED'
      and entity_id = '77777777-0000-4000-8000-000000000051'),
  1::bigint,
  'tenant A got its own expired-batch alert'
);

select is(
  (select count(*) from public.alert_events
    where tenant_id = '77777777-0000-4000-8000-000000000002'
      and type = 'EXPIRED'
      and entity_id = '77777777-0000-4000-8000-000000000052'),
  1::bigint,
  'tenant B got its own expired-batch alert'
);

select is(
  (select count(*) from public.alert_events
    where tenant_id = '77777777-0000-4000-8000-000000000001'
      and entity_id = '77777777-0000-4000-8000-000000000052'),
  0::bigint,
  'tenant A has no alert for tenant B''s batch'
);

select is(
  (select count(*) from public.alert_events
    where tenant_id = '77777777-0000-4000-8000-000000000002'
      and entity_id = '77777777-0000-4000-8000-000000000051'),
  0::bigint,
  'tenant B has no alert for tenant A''s batch'
);

select is(
  (select count(*) from public.alert_events
    where entity_id in ('77777777-0000-4000-8000-000000000051',
                        '77777777-0000-4000-8000-000000000052')
      and tenant_id not in ('77777777-0000-4000-8000-000000000001',
                            '77777777-0000-4000-8000-000000000002')),
  0::bigint,
  'neither batch is attributed to another tenant'
);

-- ── second run: idempotent ─────────────────────────────────────────────────────

create temp table second_scan as select * from api.run_alert_scan_for_tenant();

select is(
  (select raised from second_scan),
  0,
  'a re-run raises nothing new'
);

select is(
  (select skipped from second_scan),
  (select raised + skipped from first_scan),
  'a re-run bumps every open alert once'
);

select is(
  (select occurrences from public.alert_events
    where tenant_id = '77777777-0000-4000-8000-000000000001'
      and entity_id = '77777777-0000-4000-8000-000000000051'),
  2,
  'tenant A''s alert was bumped rather than duplicated'
);

-- ── a tenant with no manager does not abort the run ───────────────────────────

create temp table third_scan as select * from api.run_alert_scan_for_tenant();

select is(
  (select count(*) from public.alert_events
    where tenant_id = '77777777-0000-4000-8000-000000000003'),
  0::bigint,
  'a tenant with no active manager is skipped without aborting the scan'
);

-- ── the grant is the security boundary ────────────────────────────────────────

select ok(
  has_function_privilege('service_role', 'api.run_alert_scan_for_tenant()', 'execute'),
  'service_role may run the nightly scan'
);

select ok(
  not has_function_privilege('authenticated', 'api.run_alert_scan_for_tenant()', 'execute'),
  'a signed-in user may not run the nightly scan'
);

select * from finish();

rollback;
