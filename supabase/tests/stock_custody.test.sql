-- Stock custody: the stock follows the goods.
--
-- ── what this suite is for ──────────────────────────────────────────────────
--
-- Before this, allocation reserved units and a proof of delivery recorded a
-- signature, and nothing joined the two: the warehouse balance never moved, the
-- van held nothing, and "delivered" was a status on a stop rather than a fact
-- about stock. This suite pins the chain the owner approved on 2026-12-15:
--
--   warehouse --(physical handoff)--> in transit --(proof)--> issued
--
-- and, separately, a failed delivery keeps its stock in transit until somebody
-- records a physical return. A failed stop is not a return and does not invent
-- one.
--
-- Every assertion is made through the api.* functions a client can call, except
-- where the fixture has to place stock that a receipt would have placed. A test
-- that writes the rows it then reads proves only that it can write.
-- The shim lives in its own schema on a hosted project; locally psql sets this
-- path. Setting it here keeps the suite runnable by the plain SQL runner too.
set search_path = public, pgtap_shim;
begin;
select plan(44);
-- ── fixtures ────────────────────────────────────────────────────────────────
insert into public.tenants (id, slug, name_en, currency_code, vat_rate, timezone)
values
  ('66666666-0000-4000-8000-000000000001', 'custody-test', 'Custody Test Co', 'EGP', 0.14, 'Africa/Cairo'),
  ('66666666-0000-4000-8000-000000000002', 'custody-other', 'Other Co', 'EGP', 0.14, 'Africa/Cairo');
insert into auth.users (id, email, aud, role)
values
  ('66666666-0000-4000-8000-000000000011', 'manager@custody-test.local',  'authenticated', 'authenticated'),
  ('66666666-0000-4000-8000-000000000012', 'driver@custody-test.local',   'authenticated', 'authenticated'),
  ('66666666-0000-4000-8000-000000000013', 'pharmacy@custody-test.local', 'authenticated', 'authenticated'),
  ('66666666-0000-4000-8000-000000000014', 'dispatch@custody-test.local', 'authenticated', 'authenticated'),
  ('66666666-0000-4000-8000-000000000015', 'driver2@custody-test.local',  'authenticated', 'authenticated'),
  ('66666666-0000-4000-8000-000000000021', 'other@custody-other.local',   'authenticated', 'authenticated');
insert into public.profiles (id, tenant_id, full_name, role, is_active)
values
  ('66666666-0000-4000-8000-000000000011', '66666666-0000-4000-8000-000000000001', 'Manager',    'WAREHOUSE_MANAGER', true),
  ('66666666-0000-4000-8000-000000000012', '66666666-0000-4000-8000-000000000001', 'Driver',     'DRIVER',            true),
  ('66666666-0000-4000-8000-000000000013', '66666666-0000-4000-8000-000000000001', 'Pharmacy',   'PHARMACY_MANAGER',  true),
  ('66666666-0000-4000-8000-000000000014', '66666666-0000-4000-8000-000000000001', 'Dispatcher', 'DISPATCHER',        true),
  ('66666666-0000-4000-8000-000000000015', '66666666-0000-4000-8000-000000000001', 'Driver Two', 'DRIVER',            true),
  ('66666666-0000-4000-8000-000000000021', '66666666-0000-4000-8000-000000000002', 'Other',      'WAREHOUSE_MANAGER', true);
insert into public.facilities (id, tenant_id, code, name_en, name_ar, kind, is_active)
values
  ('66666666-0000-4000-8000-000000000031', '66666666-0000-4000-8000-000000000001', 'WH', 'Warehouse', 'المستودع', 'WAREHOUSE', true),
  ('66666666-0000-4000-8000-000000000032', '66666666-0000-4000-8000-000000000001', 'PH', 'Pharmacy',  'صيدلية',   'PHARMACY',  true),
  ('66666666-0000-4000-8000-000000000033', '66666666-0000-4000-8000-000000000002', 'WH', 'Other Warehouse', 'مستودع آخر', 'WAREHOUSE', true);
insert into public.storage_locations (id, tenant_id, facility_id, code, name_en, name_ar, kind)
values
  ('66666666-0000-4000-8000-000000000041', '66666666-0000-4000-8000-000000000001',
   '66666666-0000-4000-8000-000000000031', 'AMB-1', 'Ambient', 'محيط', 'AMBIENT');
insert into public.products (id, tenant_id, sku, name_en, name_ar, form, strength, pack_size, uom, shelf_life_months, is_active)
values
  ('66666666-0000-4000-8000-000000000051', '66666666-0000-4000-8000-000000000001', 'CUS-1', 'Custody Tablet', 'أقراص', 'TABLET', '500', 20, 'BOX', 24, true);
-- Two released lots, sooner expiry first: 10 then 5. Twelve requested, so the
-- second lot is partially reserved and the shortage is zero.
insert into public.batches (id, tenant_id, product_id, lot_number, mfg_date, expiry_date, unit_cost_minor, status)
values
  ('66666666-0000-4000-8000-000000000061', '66666666-0000-4000-8000-000000000001', '66666666-0000-4000-8000-000000000051', 'LOT-EARLY', '2025-06-01', '2027-01-01', 1000, 'RELEASED'),
  ('66666666-0000-4000-8000-000000000062', '66666666-0000-4000-8000-000000000001', '66666666-0000-4000-8000-000000000051', 'LOT-LATE',  '2025-06-01', '2028-01-01', 1000, 'RELEASED');
insert into public.stock_balances (tenant_id, location_id, product_id, batch_id, qty_on_hand, qty_reserved)
values
  ('66666666-0000-4000-8000-000000000001', '66666666-0000-4000-8000-000000000041',
   '66666666-0000-4000-8000-000000000051', '66666666-0000-4000-8000-000000000061', 10, 0),
  ('66666666-0000-4000-8000-000000000001', '66666666-0000-4000-8000-000000000041',
   '66666666-0000-4000-8000-000000000051', '66666666-0000-4000-8000-000000000062', 5, 0);
-- A vehicle is tenant-scoped by a trigger that reads the session, so the claim
-- goes on before the row does.
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000014';
insert into public.vehicles (id, tenant_id, code, description, plate_number)
values ('66666666-0000-4000-8000-000000000071', '66666666-0000-4000-8000-000000000001', 'VAN-C', 'Custody van', 'CUS 123');
-- ── request and reserve ─────────────────────────────────────────────────────
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000013';
insert into public.requisitions (id, tenant_id, code, facility_id, status)
values ('66666666-0000-4000-8000-000000000081', '66666666-0000-4000-8000-000000000001', 'REQ-C1', '66666666-0000-4000-8000-000000000032', 'DRAFT');
insert into public.requisition_lines (tenant_id, requisition_id, product_id, qty_requested)
values ('66666666-0000-4000-8000-000000000001', '66666666-0000-4000-8000-000000000081', '66666666-0000-4000-8000-000000000051', 12);
select api.submit_requisition('66666666-0000-4000-8000-000000000081');
-- Approval is not the requester's: a pharmacy manager who could approve their
-- own order makes the approval a formality.
select throws_ok(
  $$ select api.allocate_requisition('66666666-0000-4000-8000-000000000081') $$,
  '42501',
  'only a warehouse manager may approve a requisition',
  'the requester cannot approve its own order'
);
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000011';
select api.allocate_requisition('66666666-0000-4000-8000-000000000081');
-- The allocation is recorded per balance, not as one line total: without the
-- rows there is nothing to hand over exact batches from later.
select is(
  (select qty_reserved::integer from public.stock_balances where batch_id = '66666666-0000-4000-8000-000000000061' and location_id = '66666666-0000-4000-8000-000000000041'),
  10,
  'the sooner lot is reserved first'
);
select is(
  (select qty_reserved::integer from public.stock_balances where batch_id = '66666666-0000-4000-8000-000000000062' and location_id = '66666666-0000-4000-8000-000000000041'),
  2,
  'the remainder is reserved from the later lot'
);
select is(
  (select count(*) from public.requisition_allocations where requisition_id = '66666666-0000-4000-8000-000000000081'),
  2::bigint,
  'one allocation row per reserved batch and location'
);
select is(
  (select qty_allocated from public.requisition_lines where requisition_id = '66666666-0000-4000-8000-000000000081'),
  12,
  'the line records what was allocated'
);
select is(
  (select shortage_qty from public.requisition_lines where requisition_id = '66666666-0000-4000-8000-000000000081'),
  0,
  'nothing is short when both lots cover the request'
);
-- ── plan the run ────────────────────────────────────────────────────────────
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000014';
select lives_ok(
  $$ select api.create_trip('2026-03-10'::date, '66666666-0000-4000-8000-000000000071'::uuid, 'custody run') $$,
  'a run is planned'
);
select lives_ok(
  $$ select api.add_trip_stop(
       (select id from public.trips where notes = 'custody run'),
       '66666666-0000-4000-8000-000000000032'::uuid,
       '66666666-0000-4000-8000-000000000081'::uuid
     ) $$,
  'the allocated request is placed on the run as a stop'
);
select lives_ok(
  $$ select api.dispatch_trip((select id from public.trips where notes = 'custody run'), '66666666-0000-4000-8000-000000000012'::uuid) $$,
  'the run is dispatched to the driver'
);
-- A dispensed run is not a handoff. The driver cannot start the van until the
-- warehouse has recorded that the stock changed hands.
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000012';
select throws_ok(
  $$ select api.start_trip((select id from public.trips where notes = 'custody run')) $$,
  '22023',
  'the warehouse has not handed this stock over yet',
  'a run cannot start before the physical handoff is recorded'
);
-- ── physical handoff ────────────────────────────────────────────────────────
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000011';
select lives_ok(
  $$ select api.handoff_trip((select id from public.trips where notes = 'custody run')) $$,
  'the warehouse hands the stock to the driver'
);
select is(
  (select qty_on_hand::integer from public.stock_balances where batch_id = '66666666-0000-4000-8000-000000000061' and location_id = '66666666-0000-4000-8000-000000000041'),
  0,
  'the sooner lot leaves the warehouse in full'
);
select is(
  (select qty_on_hand::integer from public.stock_balances where batch_id = '66666666-0000-4000-8000-000000000062' and location_id = '66666666-0000-4000-8000-000000000041'),
  3,
  'only the allocated part of the later lot leaves'
);
select is(
  (select coalesce(sum(qty_reserved), 0)::integer from public.stock_balances
    where location_id = '66666666-0000-4000-8000-000000000041'),
  0,
  'the warehouse release clears the reservation'
);
select is(
  (select coalesce(sum(b.qty_on_hand), 0)::integer
     from public.stock_balances b
     join public.storage_locations l on l.id = b.location_id
    where l.kind = 'IN_TRANSIT'),
  12,
  'the same twelve units are now held in transit'
);
select is(
  (select coalesce(sum(qty_dispatched), 0)::integer from public.requisition_allocations
    where requisition_id = '66666666-0000-4000-8000-000000000081'),
  12,
  'every allocation row records what left the warehouse'
);
-- A lost response must not move the stock twice. The trip is still DISPATCHED,
-- so a retry re-enters the function and must find nothing left to move.
select lives_ok(
  $$ select api.handoff_trip((select id from public.trips where notes = 'custody run')) $$,
  'replaying the handoff is accepted'
);
select is(
  (select count(*) from public.stock_ledger
    where reference_type = 'trip'
      and reference_id = (select id::text from public.trips where notes = 'custody run')),
  4::bigint,
  'replaying the handoff writes no second set of movements'
);
-- ── proof settles exactly once ──────────────────────────────────────────────
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000012';
select is(
  (select status::text from api.start_trip((select id from public.trips where notes = 'custody run'))),
  'IN_TRANSIT',
  'the run starts once the stock is on board'
);
select is(
  (select status::text from api.arrive_at_stop((select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'custody run')))),
  'ARRIVED',
  'the driver arrives at the stop'
);
select lives_ok(
  $$ select api.complete_stop(
       (select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'custody run')),
       'Dr. Recipient',
       'received in good condition',
       'signed'
     ) $$,
  'the recipient signs for the delivery'
);
select is(
  (select count(*) from public.proofs_of_delivery
    where stop_id = (select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'custody run'))),
  1::bigint,
  'one proof is stored'
);
select is(
  (select status::text from public.delivery_stops
    where trip_id = (select id from public.trips where notes = 'custody run')),
  'DELIVERED'::text,
  'the stop is delivered'
);
select is(
  (select coalesce(sum(b.qty_on_hand), 0)::integer
     from public.stock_balances b
     join public.storage_locations l on l.id = b.location_id
    where l.kind = 'IN_TRANSIT'),
  0,
  'the proof issues the stock out of transit'
);
select is(
  (select coalesce(sum(qty_settled), 0)::integer from public.requisition_allocations
    where requisition_id = '66666666-0000-4000-8000-000000000081'),
  12,
  'every allocation row records what was delivered'
);
-- Signing twice is a stale phone, not a second delivery.
select throws_ok(
  $$ select api.complete_stop(
       (select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'custody run')),
       'Someone Else',
       'received again',
       'signed'
     ) $$,
  '22023',
  'this stop is DELIVERED, arrive before signing for it',
  'a second signature is refused rather than appended'
);
select is(
  (select count(*) from public.proofs_of_delivery
    where stop_id = (select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'custody run'))),
  1::bigint,
  'the refused retry added no proof'
);
select is(
  (select status::text from api.complete_trip((select id from public.trips where notes = 'custody run'))),
  'COMPLETED'::text,
  'the run completes once its stops are closed'
);
-- ── a failed delivery is not a return ───────────────────────────────────────
-- Three units are left on the later lot. A second request takes all three, which
-- makes the return path exact rather than approximate.
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000013';
insert into public.requisitions (id, tenant_id, code, facility_id, status)
values ('66666666-0000-4000-8000-000000000082', '66666666-0000-4000-8000-000000000001', 'REQ-C2', '66666666-0000-4000-8000-000000000032', 'DRAFT');
insert into public.requisition_lines (tenant_id, requisition_id, product_id, qty_requested)
values ('66666666-0000-4000-8000-000000000001', '66666666-0000-4000-8000-000000000082', '66666666-0000-4000-8000-000000000051', 3);
select api.submit_requisition('66666666-0000-4000-8000-000000000082');
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000011';
select api.allocate_requisition('66666666-0000-4000-8000-000000000082');
select is(
  (select qty_reserved::integer from public.stock_balances where batch_id = '66666666-0000-4000-8000-000000000062' and location_id = '66666666-0000-4000-8000-000000000041'),
  3,
  'the last three units are reserved for the second request'
);
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000014';
select api.create_trip('2026-03-11'::date, '66666666-0000-4000-8000-000000000071'::uuid, 'return run');
select api.add_trip_stop(
  (select id from public.trips where notes = 'return run'),
  '66666666-0000-4000-8000-000000000032'::uuid,
  '66666666-0000-4000-8000-000000000082'::uuid
);
select api.dispatch_trip((select id from public.trips where notes = 'return run'), '66666666-0000-4000-8000-000000000012'::uuid);
-- A different driver, same tenant: identity is the gate, not the role.
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000015';
select throws_ok(
  $$ select api.start_trip((select id from public.trips where notes = 'return run')) $$,
  'P0002',
  'this run is not assigned to you',
  'another driver cannot start somebody else''s run'
);
-- A different tenant, same role: the trip is not found rather than found and
-- refused, so its existence is not disclosed.
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000021';
select throws_ok(
  $$ select api.handoff_trip((select id from public.trips where notes = 'return run')) $$,
  'P0002',
  'no trip ' || (select id from public.trips where notes = 'return run') || ' in this tenant',
  'another tenant cannot hand off this run'
);
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000011';
select lives_ok(
  $$ select api.handoff_trip((select id from public.trips where notes = 'return run')) $$,
  'the second handoff records three units in transit'
);
set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000012';
select api.start_trip((select id from public.trips where notes = 'return run'));
select api.arrive_at_stop((select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'return run')));
select api.fail_stop(
  (select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'return run')),
  'pharmacy closed'
);
select is(
  (select coalesce(sum(b.qty_on_hand), 0)::integer
     from public.stock_balances b
     join public.storage_locations l on l.id = b.location_id
    where l.kind = 'IN_TRANSIT'),
  3,
  'a failed delivery leaves the stock in transit, still accounted for'
);
select is(
  (select count(*) from public.delivery_returns),
  0::bigint,
  'a failed delivery does not invent a return'
);
select throws_ok(
  $$ select api.complete_trip((select id from public.trips where notes = 'return run')) $$,
  '22023',
  'stock from this run is still in transit; record its return first',
  'a run cannot be closed while it still holds stock'
);
select lives_ok(
  $$ select api.return_stop(
       (select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'return run')),
       'brought back to the warehouse'
     ) $$,
  'the physical return is recorded as its own event'
);
select is(
  (select qty_on_hand::integer from public.stock_balances where batch_id = '66666666-0000-4000-8000-000000000062' and location_id = '66666666-0000-4000-8000-000000000041'),
  3,
  'the returned units are back on the warehouse balance'
);
select is(
  (select coalesce(sum(b.qty_on_hand), 0)::integer
     from public.stock_balances b
     join public.storage_locations l on l.id = b.location_id
    where l.kind = 'IN_TRANSIT'),
  0,
  'nothing is left in transit after the return'
);
select is(
  (select count(*) from public.delivery_returns
    where stop_id = (select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'return run'))),
  1::bigint,
  'the return event is stored against the stop'
);
select is(
  (select coalesce(sum(qty_returned), 0)::integer from public.requisition_allocations
    where requisition_id = '66666666-0000-4000-8000-000000000082'),
  3,
  'every allocation row records what came back'
);
select lives_ok(
  $$ select api.return_stop(
       (select id from public.delivery_stops where trip_id = (select id from public.trips where notes = 'return run')),
       'a retry of the same return'
     ) $$,
  'replaying the return is accepted'
);
select is(
  (select count(*) from public.delivery_returns),
  1::bigint,
  'the replay stored no second return'
);
select is(
  (select qty_on_hand::integer from public.stock_balances where batch_id = '66666666-0000-4000-8000-000000000062' and location_id = '66666666-0000-4000-8000-000000000041'),
  3,
  'the replay moved no stock'
);
select is(
  (select status::text from api.complete_trip((select id from public.trips where notes = 'return run'))),
  'COMPLETED'::text,
  'the run completes once its stock is accounted for'
);
select * from finish();
rollback;
