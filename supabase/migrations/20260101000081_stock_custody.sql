-- ============================================================================
-- 0081_stock_custody.sql
--
-- The stock follows the goods.
--
-- Until now the requisition, delivery and stock modules each worked and the
-- joins between them did not exist: allocation reserved quantity on a balance
-- but recorded no batch, dispatch changed a trip's status but moved nothing, and
-- a proof of delivery recorded a signature while the warehouse balance stayed
-- exactly where it was. "Delivered" was a word on a stop, not a fact about
-- stock.
--
-- The custody chain, approved by the owner on 2026-12-15:
--
--   warehouse --(physical handoff)--> in transit --(proof)--> issued
--
--   * A reservation is recorded per balance: line, location, batch, quantity.
--     Without that row a partial allocation, a release or a handoff can only
--     guess which units it meant.
--   * The warehouse handoff is its own event, before the van moves. A planned or
--     dispatched run is not proof that anybody put boxes in a driver's hands.
--   * The proof settles what was handed over. It does not create a delivery from
--     nothing, and it does not settle twice.
--   * A failed delivery leaves the stock in transit. A physical return is a
--     separate recorded event with its own reason, and a run cannot be closed
--     while it still holds stock.
--
-- What is deliberately not here: a quantity on the proof. The schema has none,
-- and inventing one would mean the driver's phone has to count what a signed
-- piece of paper already says. A short delivery is recorded as a shortage at
-- allocation time; a retry is a new requisition. That is a definition, not an
-- omission.
-- ============================================================================

-- ── the reservation, per balance ────────────────────────────────────────────
--
-- stock_balances.qty_reserved says HOW MUCH is reserved. It does not say for
-- whom, and the previous release function had to subtract a line total from
-- every balance of that product in the tenant -- correct only while one request
-- exists. This table is the missing answer.
create table public.requisition_allocations (
  id                  uuid primary key default gen_random_uuid(),
  tenant_id           uuid not null references public.tenants (id) on delete cascade,
  requisition_id      uuid not null references public.requisitions (id) on delete cascade,
  requisition_line_id uuid not null references public.requisition_lines (id) on delete cascade,
  -- The warehouse balance this reservation lives on.
  location_id         uuid not null references public.storage_locations (id),
  product_id          uuid not null references public.products (id),
  batch_id            uuid not null references public.batches (id),
  -- What was reserved. Reduced to qty_dispatched when an undispatched request is
  -- released.
  qty_allocated       bigint not null check (qty_allocated > 0),
  -- What the warehouse physically handed over, and where it went.
  qty_dispatched      bigint not null default 0
                        check (qty_dispatched >= 0 and qty_dispatched <= qty_allocated),
  transit_location_id uuid references public.storage_locations (id),
  trip_id             uuid references public.trips (id),
  -- What the proof settled, and what came back separately.
  qty_settled         bigint not null default 0 check (qty_settled >= 0),
  qty_returned        bigint not null default 0 check (qty_returned >= 0),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),

  -- One row per balance on a line. Allocation runs once per requisition, so a
  -- second row for the same batch or location would mean the reservation was
  -- counted twice.
  constraint requisition_allocations_row_key
    unique (requisition_line_id, location_id, batch_id),
  -- Settled and returned cannot exceed what actually left the warehouse, and
  -- dispatched cannot exceed what was reserved. Both directions, so a row cannot
  -- describe stock that never existed.
  constraint requisition_allocations_settled_within_dispatched
    check (qty_settled + qty_returned <= qty_dispatched),
  -- Dispatch is the moment the row gains a transit location. A dispatched row
  -- without one is stock in a van that the database cannot find again.
  constraint requisition_allocations_transit_when_dispatched
    check (qty_dispatched = 0 or transit_location_id is not null)
);
comment on table public.requisition_allocations is
  'The exact batch and location behind every reserved unit. Written by api.allocate_requisition, moved by api.handoff_trip, settled by api.complete_stop and returned by api.return_stop. Read-only to clients.';
create index requisition_allocations_requisition_idx
  on public.requisition_allocations (tenant_id, requisition_id);
create index requisition_allocations_trip_idx
  on public.requisition_allocations (trip_id)
  where trip_id is not null;
create trigger requisition_allocations_enforce_tenant
  before insert or update of tenant_id on public.requisition_allocations
  for each row execute function private.assert_single_tenant();
create trigger requisition_allocations_touch_updated_at
  before update on public.requisition_allocations
  for each row execute function private.touch_updated_at();
alter table public.requisition_allocations enable row level security;
create policy "read tenant allocations"
  on public.requisition_allocations for select
  to authenticated
  using (tenant_id = (select private.current_tenant_id()));
revoke all on table public.requisition_allocations from anon, authenticated;
grant select on table public.requisition_allocations to authenticated, service_role;
grant insert, update, delete on table public.requisition_allocations to service_role;

-- ── the return, as its own event ────────────────────────────────────────────
--
-- A failed stop keeps FAILED: its failure_reason is evidence of why nobody
-- received anything, and overwriting the status with RETURNED would erase the
-- answer. The return is what happened to the stock afterwards.
create table public.delivery_returns (
  id          uuid primary key default gen_random_uuid(),
  tenant_id   uuid not null references public.tenants (id) on delete cascade,
  -- One return per stop. The unique key is also the idempotency guard: a replay
  -- finds the row and returns it instead of moving stock again.
  stop_id     uuid not null unique references public.delivery_stops (id) on delete cascade,
  qty         bigint not null check (qty > 0),
  reason      text not null check (btrim(reason) <> ''),
  recorded_by uuid references public.profiles (id),
  returned_at timestamptz not null default now()
);
comment on table public.delivery_returns is
  'Physical stock returned to the warehouse after a failed delivery. Separate from the stop, whose FAILED status and reason remain intact.';
create trigger delivery_returns_enforce_tenant
  before insert or update of tenant_id on public.delivery_returns
  for each row execute function private.assert_single_tenant();
alter table public.delivery_returns enable row level security;
create policy "read tenant returns"
  on public.delivery_returns for select
  to authenticated
  using (tenant_id = (select private.current_tenant_id()));
revoke all on table public.delivery_returns from anon, authenticated;
grant select on table public.delivery_returns to authenticated, service_role;
grant insert, update, delete on table public.delivery_returns to service_role;

-- ── writing a ledger row for a location in transit ──────────────────────────
--
-- post_stock_movement() refuses IN_TRANSIT locations on purpose: a client path
-- that could post stock into a virtual location would hide it from allocation,
-- which excludes transit by design. The custody flow nevertheless has to record
-- movements that start and end there, so it gets a writer that only accepts an
-- in-transit location. Same ledger, same balance trigger, opposite validation.
--
-- Validation that still applies: tenant ownership, batch/product agreement, and
-- the released/expired rules for an outbound movement. Validation that cannot
-- apply: "available stock" means on_hand - reserved, and transit rows are never
-- reserved -- the reservation was released at handoff. The check is still made
-- so an over-decrement produces a sentence rather than a constraint violation.
create or replace function private.post_transit_movement(
  p_location_id    uuid,
  p_product_id     uuid,
  p_batch_id       uuid,
  p_qty_delta      bigint,
  p_txn_type       private.movement_type,
  p_reference_type text,
  p_reference_id   text,
  p_notes          text default null
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant    uuid := private.current_tenant_id();
  v_facility  uuid;
  v_batch     public.batches%rowtype;
  v_available bigint;
  v_ledger_id bigint;
begin
  if v_tenant is null then
    raise exception using errcode = '42501',
      message = 'not_authenticated',
      detail  = json_build_object('hint', 'no tenant in session')::text;
  end if;
  if p_qty_delta = 0 then
    raise exception 'a movement of zero changes nothing' using errcode = 'P0001';
  end if;
  select l.facility_id into v_facility
  from public.storage_locations l
  where l.id = p_location_id
    and l.tenant_id = v_tenant
    and l.is_active
    and l.kind = 'IN_TRANSIT';
  if v_facility is null then
    raise exception 'not an in-transit location in this tenant' using errcode = 'P0001';
  end if;
  select b.* into v_batch
  from public.batches b
  where b.id = p_batch_id and b.tenant_id = v_tenant and b.deleted_at is null;
  if not found then
    raise exception 'batch % not found in this tenant', p_batch_id using errcode = 'P0001';
  end if;
  if v_batch.product_id <> p_product_id then
    raise exception 'batch % does not hold product %', p_batch_id, p_product_id
      using errcode = 'P0001';
  end if;
  if p_qty_delta < 0 and v_batch.status <> 'RELEASED' then
    raise exception 'batch % is %, it cannot be issued', p_batch_id, v_batch.status
      using errcode = 'P0001';
  end if;
  if p_qty_delta < 0 and v_batch.expiry_date <= current_date then
    raise exception 'batch % expired on %, it cannot be issued', p_batch_id, v_batch.expiry_date
      using errcode = 'P0001';
  end if;
  if p_qty_delta < 0 then
    select coalesce(b.qty_on_hand, 0) - coalesce(b.qty_reserved, 0) into v_available
    from public.stock_balances b
    where b.tenant_id = v_tenant
      and b.location_id = p_location_id
      and b.product_id = p_product_id
      and b.batch_id = p_batch_id;
    if coalesce(v_available, 0) + p_qty_delta < 0 then
      raise exception 'only % units of batch % are in transit at that location',
        coalesce(v_available, 0), p_batch_id
        using errcode = 'P0001';
    end if;
  end if;
  insert into public.stock_ledger (
    tenant_id, facility_id, location_id, product_id, batch_id,
    qty_delta, txn_type, reference_type, reference_id, notes, actor_user_id
  )
  values (
    v_tenant, v_facility, p_location_id, p_product_id, p_batch_id,
    p_qty_delta, p_txn_type, p_reference_type, p_reference_id, p_notes,
    (select auth.uid())
  )
  returning id into v_ledger_id;
  return v_ledger_id;
end
$$;
comment on function private.post_transit_movement is
  'The only writer of a movement against an IN_TRANSIT location. Used by handoff, settlement and return; refuses every other location so it cannot become a way around the transit exclusion in post_stock_movement().';

-- ── allocation records the exact balances ───────────────────────────────────
--
-- This is 20260101000022 with one addition: after reserving a balance, the
-- requester's own conflict-of-interest and role are checked (the previous
-- version had no role gate at all, so a pharmacy could approve its own request),
-- and the reserved row is written down.
create or replace function api.allocate_requisition(p_requisition_id uuid)
returns table (
  requisition_id uuid,
  line_product   uuid,
  requested      integer,
  allocated      integer,
  shortage       integer
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_requisition public.requisitions;
  v_line        record;
  v_remaining   integer;
  v_take        integer;
  v_pick        record;
  v_allocated   integer;
begin
  select r.* into v_requisition
  from public.requisitions r
  where r.id = p_requisition_id
    and r.tenant_id = (select private.current_tenant_id())
  for update;
  if not found then
    raise exception 'requisition not found in this tenant'
      using errcode = 'P0002';
  end if;
  -- Status first, so an ineligible request reports that rather than a role
  -- message that would be true but less useful.
  if v_requisition.status <> 'SUBMITTED' then
    raise exception 'requisition is %, only a SUBMITTED one can be allocated', v_requisition.status
      using errcode = '22023';
  end if;
  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may approve a requisition'
      using errcode = '42501';
  end if;
  if v_requisition.requested_by = (select auth.uid()) then
    raise exception 'you cannot approve your own requisition' using errcode = '42501';
  end if;
  for v_line in
    select l.id, l.product_id, l.qty_requested
    from public.requisition_lines l
    where l.requisition_id = p_requisition_id
      and l.tenant_id = (select private.current_tenant_id())
    order by l.product_id
    for update of l
  loop
    v_remaining := v_line.qty_requested;
    v_allocated := 0;
    for v_pick in
      select b.location_id, b.batch_id, (b.qty_on_hand - b.qty_reserved) as free
      from public.stock_balances b
      join public.batches bt on bt.id = b.batch_id
      join public.storage_locations sl on sl.id = b.location_id
      where b.tenant_id = (select private.current_tenant_id())
        and b.product_id = v_line.product_id
        and b.qty_on_hand - b.qty_reserved > 0
        and sl.kind <> 'IN_TRANSIT'
        and bt.status = 'RELEASED'
        and bt.deleted_at is null
      order by bt.expiry_date asc, bt.lot_number asc
      for update of b
    loop
      exit when v_remaining <= 0;
      v_take := least(v_remaining, v_pick.free);
      update public.stock_balances b
      set qty_reserved = b.qty_reserved + v_take,
          updated_at  = now()
      where b.location_id = v_pick.location_id
        and b.batch_id = v_pick.batch_id
        and b.tenant_id = (select private.current_tenant_id());
      if not found then
        raise exception 'balance for batch % at location % disappeared during allocation',
          v_pick.batch_id, v_pick.location_id
          using errcode = '40001';
      end if;
      -- The row that says which batch this promise is made from. Without it,
      -- dispatch has to re-run FEFO and may pick different units than the ones
      -- the approver reserved.
      insert into public.requisition_allocations (
        tenant_id, requisition_id, requisition_line_id,
        location_id, product_id, batch_id, qty_allocated
      )
      values (
        (select private.current_tenant_id()), p_requisition_id, v_line.id,
        v_pick.location_id, v_line.product_id, v_pick.batch_id, v_take
      )
      on conflict on constraint requisition_allocations_row_key
      do update set
        qty_allocated = public.requisition_allocations.qty_allocated + excluded.qty_allocated,
        updated_at    = now();
      v_remaining := v_remaining - v_take;
      v_allocated := v_allocated + v_take;
    end loop;
    update public.requisition_lines l
    set qty_allocated = v_allocated,
        shortage_qty  = v_remaining
    where l.id = v_line.id;
    requisition_id := p_requisition_id;
    line_product   := v_line.product_id;
    requested      := v_line.qty_requested;
    allocated      := v_allocated;
    shortage       := v_remaining;
    return next;
  end loop;
  update public.requisitions r
  set status       = 'ALLOCATED',
      decided_by   = (select auth.uid()),
      decided_at   = now(),
      updated_at   = now()
  where r.id = p_requisition_id;
  return;
end
$$;
comment on function api.allocate_requisition(uuid) is
  'Approve a SUBMITTED requisition, reserving stock FEFO and recording the exact batch and location of every reserved unit. Partial allocations keep their shortage. A requester cannot approve their own request.';

-- ── release returns exactly the rows it took ────────────────────────────────
create or replace function api.release_requisition(p_requisition_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_alloc  record;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;
  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may release a reservation'
      using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.requisitions r
    where r.id = p_requisition_id and r.tenant_id = v_tenant
  ) then
    raise exception 'no requisition % in this tenant', p_requisition_id
      using errcode = 'P0002';
  end if;
  -- Once stock has left the warehouse, releasing the reservation would make the
  -- ledger and the boxes disagree. The return path is the way back.
  if exists (
    select 1 from public.requisition_allocations a
    where a.requisition_id = p_requisition_id and a.qty_dispatched > 0
  ) then
    raise exception 'this request has already been handed over; record a return instead'
      using errcode = '22023';
  end if;
  for v_alloc in
    select * from public.requisition_allocations
    where requisition_id = p_requisition_id and tenant_id = v_tenant
    for update
  loop
    update public.stock_balances b
    set qty_reserved = b.qty_reserved - v_alloc.qty_allocated,
        updated_at   = now()
    where b.tenant_id   = v_tenant
      and b.location_id = v_alloc.location_id
      and b.product_id  = v_alloc.product_id
      and b.batch_id    = v_alloc.batch_id
      and b.qty_reserved >= v_alloc.qty_allocated;
    if not found then
      raise exception 'the reservation for batch % at location % is no longer there',
        v_alloc.batch_id, v_alloc.location_id
        using errcode = '40001';
    end if;
    delete from public.requisition_allocations where id = v_alloc.id;
  end loop;
  update public.requisition_lines l
  set qty_allocated = 0
  where l.requisition_id = p_requisition_id
    and l.tenant_id = v_tenant
    and l.qty_allocated is not null;
end
$$;
comment on function api.release_requisition(uuid) is
  'Return the reservation to the exact balances that hold it. Refuses once stock has been handed over: that is a return, not a release. Idempotent, because the allocation rows it acts on are deleted as it releases them.';

-- ── physical handoff ────────────────────────────────────────────────────────
--
-- Called by the warehouse when the boxes change hands, before the driver starts
-- the run. It moves every reserved unit for the trip's stops from its warehouse
-- location to a transit location belonging to that trip, releases the warehouse
-- reservation, and records both ledger movements.
create or replace function api.handoff_trip(p_trip_id uuid)
returns public.trips
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant   uuid := (select private.current_tenant_id());
  v_trip     public.trips;
  v_stop     record;
  v_alloc    record;
  v_facility uuid;
  v_transit  uuid;
  v_qty      bigint;
  v_moved    bigint := 0;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;
  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'DISPATCHER')) then
    raise exception 'your role cannot hand stock over' using errcode = '42501';
  end if;
  select * into v_trip from public.trips t
  where t.id = p_trip_id and t.tenant_id = v_tenant
  for update;
  if not found then
    raise exception 'no trip % in this tenant', p_trip_id using errcode = 'P0002';
  end if;
  -- After dispatch and before the van moves. Handing stock over for a run that
  -- was never dispatched, or for one already on the road, is a record of an
  -- event that did not happen.
  if v_trip.status <> 'DISPATCHED' then
    raise exception 'this run is %, stock is handed over only after dispatch and before it starts',
      v_trip.status
      using errcode = '22023';
  end if;
  for v_stop in
    select * from public.delivery_stops s
    where s.trip_id = p_trip_id
    order by s.sequence
  loop
    if v_stop.requisition_id is null then
      continue;
    end if;
    if not exists (
      select 1 from public.requisition_allocations a
      where a.requisition_id = v_stop.requisition_id
    ) then
      raise exception 'stop % references a requisition with no reserved stock', v_stop.id
        using errcode = '22023';
    end if;
    for v_alloc in
      select * from public.requisition_allocations a
      where a.requisition_id = v_stop.requisition_id
      order by a.created_at, a.id
      for update
    loop
      -- One requisition, one handoff. A second run claiming the same request
      -- would need a second reservation, and there is not one.
      if v_alloc.trip_id is not null and v_alloc.trip_id <> p_trip_id then
        raise exception 'requisition % was already handed over on another run',
          v_alloc.requisition_id
          using errcode = '22023';
      end if;
      v_qty := v_alloc.qty_allocated - v_alloc.qty_dispatched;
      if v_qty <= 0 then
        continue;
      end if;
      select l.facility_id into v_facility
      from public.storage_locations l
      where l.id = v_alloc.location_id;
      -- One transit location per trip and source facility. Reusing it on a
      -- replay is why this is a conflict target rather than a plain insert.
      insert into public.storage_locations (
        tenant_id, facility_id, kind, code, name_en, name_ar
      )
      values (
        v_tenant, v_facility, 'IN_TRANSIT',
        'TR.' || upper(left(replace(p_trip_id::text, '-', ''), 8)),
        'In transit', 'في الطريق'
      )
      on conflict (facility_id, code) do update set is_active = true
      returning id into v_transit;
      -- Release the warehouse reservation before the balance decreases: the
      -- reserved-within-on-hand check would otherwise refuse a full takeover of
      -- a balance that was completely reserved.
      update public.stock_balances b
      set qty_reserved = b.qty_reserved - v_qty,
          updated_at   = now()
      where b.tenant_id   = v_tenant
        and b.location_id = v_alloc.location_id
        and b.product_id  = v_alloc.product_id
        and b.batch_id    = v_alloc.batch_id
        and b.qty_reserved >= v_qty;
      if not found then
        raise exception 'the reservation for batch % at location % is no longer there',
          v_alloc.batch_id, v_alloc.location_id
          using errcode = '40001';
      end if;
      perform private.post_stock_movement(
        v_alloc.location_id, v_alloc.product_id, v_alloc.batch_id,
        -v_qty, 'TRANSFER_OUT', 'trip', p_trip_id::text,
        null, null, 'custody handoff to driver'
      );
      perform private.post_transit_movement(
        v_transit, v_alloc.product_id, v_alloc.batch_id,
        v_qty, 'TRANSFER_IN', 'trip', p_trip_id::text,
        'custody handoff from warehouse'
      );
      update public.requisition_allocations a
      set qty_dispatched      = a.qty_allocated,
          transit_location_id = v_transit,
          trip_id             = p_trip_id,
          updated_at          = now()
      where a.id = v_alloc.id;
      v_moved := v_moved + v_qty;
    end loop;
  end loop;
  return v_trip;
end
$$;
comment on function api.handoff_trip(uuid) is
  'Record the physical handoff: move every reserved unit for the run from its warehouse location to that trip''s in-transit location, releasing the warehouse reservation. Repeat-safe; a replay finds nothing left to move.';

-- ── the run cannot start before the stock is on board ───────────────────────
create or replace function api.start_trip(p_trip_id uuid)
returns public.trips
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.trips;
begin
  if not exists (select 1 from public.trips t
                 where t.id = p_trip_id and t.tenant_id = v_tenant
                   and t.driver_id = (select auth.uid())) then
    raise exception 'this run is not assigned to you' using errcode = 'P0002';
  end if;
  select * into v_row from public.trips t where t.id = p_trip_id for update;
  if v_row.status <> 'DISPATCHED' then
    raise exception 'this run is %, only a dispatched one can be started', v_row.status
      using errcode = '22023';
  end if;
  -- The signature at the pharmacy is evidence only if the stock actually left
  -- the warehouse. Starting the van is the last moment that can be recorded as
  -- one event instead of reconstructed later.
  if exists (
    select 1
    from public.delivery_stops s
    join public.requisition_allocations a on a.requisition_id = s.requisition_id
    where s.trip_id = p_trip_id
      and a.qty_dispatched = 0
  ) then
    raise exception 'the warehouse has not handed this stock over yet'
      using errcode = '22023';
  end if;
  update public.trips t
  set status = 'IN_TRANSIT', started_at = now(), updated_at = now()
  where t.id = p_trip_id
  returning * into v_row;
  return v_row;
end
$$;

-- ── the proof settles the stock it evidences ────────────────────────────────
--
-- Same function as 20260101000040 with one addition: before the proof is stored,
-- the handed-over allocation is issued out of transit. The proof and the
-- settlement are one transaction, so a signature cannot exist without its stock
-- movement and the movement cannot exist without the signature.
create or replace function api.complete_stop(
  p_stop_id uuid,
  p_recipient_name text,
  p_meaning text,
  p_signature_data text default null,
  p_photo_url text default null,
  p_device_id text default null,
  p_unsigned_reason text default null,
  p_latitude numeric default null,
  p_longitude numeric default null
)
returns public.delivery_stops
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_stop    public.delivery_stops;
  v_alloc   record;
  v_qty     bigint;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.delivery_stops s
    join public.trips t on t.id = s.trip_id
    where s.id = p_stop_id and s.tenant_id = v_tenant and t.driver_id = (select auth.uid())
  ) then
    raise exception 'this stop is not on your run' using errcode = 'P0002';
  end if;
  select * into v_stop from public.delivery_stops s where s.id = p_stop_id for update;
  if v_stop.status <> 'ARRIVED' then
    raise exception 'this stop is %, arrive before signing for it', v_stop.status
      using errcode = '22023';
  end if;
  if btrim(coalesce(p_recipient_name, '')) = '' then
    raise exception 'record who took the delivery' using errcode = '22023';
  end if;
  if btrim(coalesce(p_meaning, '')) = '' then
    raise exception 'state what the signature means' using errcode = '22023';
  end if;
  if p_signature_data is null and btrim(coalesce(p_unsigned_reason, '')) = '' then
    raise exception 'sign, or say why the delivery was not signed' using errcode = '22023';
  end if;
  if v_stop.requisition_id is not null then
    if not exists (
      select 1 from public.requisition_allocations a
      where a.requisition_id = v_stop.requisition_id
        and a.trip_id = v_stop.trip_id
        and a.qty_dispatched > 0
    ) then
      raise exception 'the warehouse has not handed this stock over yet'
        using errcode = '22023';
    end if;
    for v_alloc in
      select * from public.requisition_allocations a
      where a.requisition_id = v_stop.requisition_id
        and a.trip_id = v_stop.trip_id
        and a.qty_settled < a.qty_dispatched
      order by a.created_at, a.id
      for update
    loop
      v_qty := v_alloc.qty_dispatched - v_alloc.qty_settled;
      if v_alloc.transit_location_id is null then
        raise exception 'stock for stop % has no in-transit location to settle from', p_stop_id
          using errcode = '22023';
      end if;
      perform private.post_transit_movement(
        v_alloc.transit_location_id, v_alloc.product_id, v_alloc.batch_id,
        -v_qty, 'ISSUE', 'stop', p_stop_id::text, 'proof of delivery'
      );
      update public.requisition_allocations a
      set qty_settled = a.qty_settled + v_qty,
          updated_at  = now()
      where a.id = v_alloc.id;
    end loop;
  end if;
  insert into public.proofs_of_delivery (
    tenant_id, stop_id, recipient_name, signature_data, photo_url, signed_at, device_id, meaning, unsigned_reason
  )
  values (
    v_tenant, p_stop_id, btrim(p_recipient_name),
    p_signature_data, nullif(btrim(coalesce(p_photo_url, '')), ''),
    now(), nullif(btrim(coalesce(p_device_id, '')), ''),
    btrim(p_meaning), nullif(btrim(coalesce(p_unsigned_reason, '')), '')
  );
  update public.delivery_stops s
  set status = 'DELIVERED',
      delivered_at = now(),
      closed_at = now(),
      latitude = coalesce(p_latitude, s.latitude),
      longitude = coalesce(p_longitude, s.longitude),
      updated_at = now()
  where s.id = p_stop_id
  returning * into v_stop;
  return v_stop;
end
$$;

-- ── a physical return is its own event ──────────────────────────────────────
create or replace function api.return_stop(p_stop_id uuid, p_reason text)
returns public.delivery_returns
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_stop   public.delivery_stops;
  v_row    public.delivery_returns;
  v_alloc  record;
  v_qty    bigint;
  v_total  bigint := 0;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    raise exception 'a return needs a reason' using errcode = '22023';
  end if;
  select * into v_stop from public.delivery_stops s
  where s.id = p_stop_id and s.tenant_id = v_tenant
  for update;
  if not found then
    raise exception 'no stop % in this tenant', p_stop_id using errcode = 'P0002';
  end if;
  if not exists (
    select 1 from public.trips t
    where t.id = v_stop.trip_id and t.driver_id = (select auth.uid())
  ) and not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only the driver or the warehouse may record a return'
      using errcode = '42501';
  end if;
  if v_stop.status <> 'FAILED' then
    raise exception 'this stop is %, only a failed delivery can be returned', v_stop.status
      using errcode = '22023';
  end if;
  -- The unique stop_id is the idempotency key: a retry after a lost response
  -- gets the recorded event back instead of a second movement.
  select * into v_row from public.delivery_returns r where r.stop_id = p_stop_id;
  if found then
    return v_row;
  end if;
  if v_stop.requisition_id is null then
    raise exception 'this stop has no stock to return' using errcode = '22023';
  end if;
  for v_alloc in
    select * from public.requisition_allocations a
    where a.requisition_id = v_stop.requisition_id
      and a.trip_id = v_stop.trip_id
      and a.qty_dispatched > a.qty_settled + a.qty_returned
    order by a.created_at, a.id
    for update
  loop
    v_qty := v_alloc.qty_dispatched - v_alloc.qty_settled - v_alloc.qty_returned;
    if v_alloc.transit_location_id is null then
      raise exception 'stock for stop % never left the warehouse', p_stop_id
        using errcode = '22023';
    end if;
    perform private.post_transit_movement(
      v_alloc.transit_location_id, v_alloc.product_id, v_alloc.batch_id,
      -v_qty, 'TRANSFER_OUT', 'stop', p_stop_id::text, 'returned to warehouse'
    );
    perform private.post_stock_movement(
      v_alloc.location_id, v_alloc.product_id, v_alloc.batch_id,
      v_qty, 'TRANSFER_IN', 'stop', p_stop_id::text,
      null, null, 'returned from failed delivery'
    );
    update public.requisition_allocations a
    set qty_returned = a.qty_returned + v_qty,
        updated_at   = now()
    where a.id = v_alloc.id;
    v_total := v_total + v_qty;
  end loop;
  if v_total = 0 then
    raise exception 'there is no stock left on this stop to return'
      using errcode = '22023';
  end if;
  insert into public.delivery_returns (tenant_id, stop_id, qty, reason, recorded_by)
  values (v_tenant, p_stop_id, v_total, btrim(p_reason), (select auth.uid()))
  returning * into v_row;
  return v_row;
end
$$;
comment on function api.return_stop(uuid, text) is
  'Record the physical return of the undelivered stock from a failed stop: transit back to its warehouse location, with a reason and the actor. Repeat-safe through the unique return per stop.';

-- ── a run does not close while it holds stock ───────────────────────────────
create or replace function api.complete_trip(p_trip_id uuid)
returns public.trips
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.trips;
  v_open   integer;
begin
  if not exists (select 1 from public.trips t
                 where t.id = p_trip_id and t.tenant_id = v_tenant
                   and t.driver_id = (select auth.uid())) then
    raise exception 'this run is not assigned to you' using errcode = 'P0002';
  end if;
  select * into v_row from public.trips t where t.id = p_trip_id for update;
  if v_row.status <> 'IN_TRANSIT' then
    raise exception 'this run is %, only one on the road can be completed', v_row.status
      using errcode = '22023';
  end if;
  select count(*) into v_open from public.delivery_stops s
  where s.trip_id = p_trip_id and s.status in ('PENDING', 'ARRIVED');
  if v_open > 0 then
    raise exception '% stops on this run have not been delivered or failed', v_open
      using errcode = '22023';
  end if;
  -- Closing the run is the moment the van is empty. Stock still in transit at
  -- that point has no location anybody can find it at afterwards.
  if exists (
    select 1 from public.requisition_allocations a
    where a.trip_id = p_trip_id
      and a.qty_dispatched > a.qty_settled + a.qty_returned
  ) then
    raise exception 'stock from this run is still in transit; record its return first'
      using errcode = '22023';
  end if;
  update public.trips t
  set status = 'COMPLETED', ended_at = now(), updated_at = now()
  where t.id = p_trip_id
  returning * into v_row;
  return v_row;
end
$$;

-- ── grants ──────────────────────────────────────────────────────────────────
grant execute on function api.handoff_trip(uuid) to authenticated, service_role;
grant execute on function api.return_stop(uuid, text) to authenticated, service_role;
revoke execute on function api.handoff_trip(uuid) from public, anon;
revoke execute on function api.return_stop(uuid, text) from public, anon;
