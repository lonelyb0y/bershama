-- Bershama database baseline.
-- Squashed from the 88 incremental migrations (supabase/migrations-archive).
-- Generated 2026-12-19 with pg_dump -s -n public -n api -n private --no-owner.
-- New databases apply this file instead of the full chain.
-- Role-specific default privileges are an environment setting and are not part of this baseline.

-- The public trigram index lives in `extensions`, which a dump of the
-- application schemas does not carry. Recreate it so this file restores into
-- an empty database.
create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;

-- PostgreSQL database dump
--

\restrict rVjDAQvXMYEzTQ5POP7jLHzqAnY772FKHv5D9CuZdOJW3Ih3mmaqpcOxCSfHXJ8

-- Dumped from database version 18.3
-- Dumped by pg_dump version 18.3

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: api; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA api;


--
-- Name: SCHEMA api; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA api IS 'The exposed surface for privileged operations. Reachable over HTTP because PostgREST connects as authenticator, which needs USAGE to build its schema cache. USAGE grants nothing on its own: EXECUTE is per function and RLS decides the rows. The private schema must never be given USAGE for any of these roles.';


--
-- Name: private; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA private;


--
-- Name: SCHEMA private; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA private IS 'Types and functions that no role may name. USAGE is withheld from anon, authenticated, service_role AND the PostgREST authenticator, which rls_coverage.test.sql asserts for each. Every function here is SECURITY DEFINER and is reachable only as a trigger or as the body of an api.* function -- never by name. A grant of USAGE to service_role was added in 0049 and removed in 0050: it lets a maintenance script write an enum-typed column, at the cost of the guarantee this schema exists to provide.';


--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA IF NOT EXISTS public;


--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS 'standard public schema';


--
-- Name: alert_severity; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.alert_severity AS ENUM (
    'INFO',
    'WARN',
    'CRITICAL'
);


--
-- Name: alert_status; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.alert_status AS ENUM (
    'OPEN',
    'ACK',
    'RESOLVED',
    'SNOOZED'
);


--
-- Name: alert_type; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.alert_type AS ENUM (
    'LOW_STOCK',
    'NEAR_EXPIRY',
    'EXPIRED',
    'OVERSTOCK',
    'ORDER_OVERDUE',
    'DELIVERY_FAILED',
    'COLD_CHAIN_BREACH',
    'RECALL',
    'STOCK_DRIFT',
    'NEGATIVE_STOCK'
);


--
-- Name: app_role; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.app_role AS ENUM (
    'TENANT_ADMIN',
    'WAREHOUSE_MANAGER',
    'DISPATCHER',
    'DRIVER',
    'PHARMACY_MANAGER',
    'DISTRIBUTOR',
    'ANALYST'
);


--
-- Name: TYPE app_role; Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON TYPE private.app_role IS 'Application roles. DRIVER is a warehouse-side role: it plans nothing and reports for nothing, it works a run -- starts it, arrives at stops, and takes the proof-of-delivery signature. It is deliberately separate from DISPATCHER so that a dispatcher who can dispatch any run cannot also sign for its deliveries.';


--
-- Name: batch_status; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.batch_status AS ENUM (
    'QUARANTINED',
    'RELEASED',
    'RECALLED',
    'EXPIRED',
    'DEPLETED'
);


--
-- Name: facility_kind; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.facility_kind AS ENUM (
    'WAREHOUSE',
    'PHARMACY',
    'HOSPITAL',
    'CLINIC'
);


--
-- Name: location_kind; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.location_kind AS ENUM (
    'RECEIVING',
    'QUARANTINE',
    'AMBIENT',
    'COLD',
    'FREEZER',
    'IN_TRANSIT',
    'BIN',
    'DISPENSE'
);


--
-- Name: movement_type; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.movement_type AS ENUM (
    'RECEIPT',
    'TRANSFER_IN',
    'COUNT_GAIN',
    'RECALL_RELEASE',
    'ISSUE',
    'DISPENSE',
    'TRANSFER_OUT',
    'COUNT_LOSS',
    'WRITE_OFF',
    'RECALL_QUARANTINE',
    'ADJUSTMENT',
    'RETURN'
);


--
-- Name: TYPE movement_type; Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON TYPE private.movement_type IS 'Signed stock movements. Each type has a legal sign, enforced by a CHECK on stock_ledger, so a mis-signed movement is rejected rather than silently inflating or deflating stock.';


--
-- Name: product_form; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.product_form AS ENUM (
    'TABLET',
    'CAPSULE',
    'SYRUP',
    'SUSPENSION',
    'INJECTION',
    'VIAL',
    'SACHET',
    'CREAM',
    'OINTMENT',
    'SUPPOSITORY',
    'DROPS',
    'INHALER',
    'PATCH',
    'UNSPECIFIED'
);


--
-- Name: stock_unit; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.stock_unit AS ENUM (
    'BOX',
    'STRIP',
    'BOTTLE',
    'TUBE',
    'VIAL',
    'SACHET',
    'KIT'
);


--
-- Name: stop_status; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.stop_status AS ENUM (
    'PENDING',
    'ARRIVED',
    'DELIVERED',
    'FAILED',
    'RETURNED',
    'SKIPPED'
);


--
-- Name: TYPE stop_status; Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON TYPE private.stop_status IS 'Per-stop lifecycle. FAILED always carries failure_reason: a dispatcher deciding whether to call again, reschedule or cancel needs three different answers.';


--
-- Name: strength_unit; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.strength_unit AS ENUM (
    'mg',
    'g',
    'mcg',
    'ml',
    'IU',
    '%',
    'units'
);


--
-- Name: trip_status; Type: TYPE; Schema: private; Owner: -
--

CREATE TYPE private.trip_status AS ENUM (
    'PLANNED',
    'DISPATCHED',
    'IN_TRANSIT',
    'COMPLETED',
    'CANCELLED'
);


--
-- Name: TYPE trip_status; Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON TYPE private.trip_status IS 'A run fails as a unit; a stop does not. A closed stop with nobody available is FAILED with a reason while the rest of the run completes, because a single trip-level status would be either "delivered" (a lie) or "failed" (three deliveries discarded).';


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: alert_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.alert_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    type private.alert_type NOT NULL,
    severity private.alert_severity DEFAULT 'WARN'::private.alert_severity NOT NULL,
    entity_type text NOT NULL,
    entity_id text,
    message text NOT NULL,
    data jsonb DEFAULT '{}'::jsonb NOT NULL,
    status private.alert_status DEFAULT 'OPEN'::private.alert_status NOT NULL,
    acknowledged_by uuid,
    acknowledged_at timestamp with time zone,
    resolved_at timestamp with time zone,
    resolved_by uuid,
    first_seen_at timestamp with time zone DEFAULT now() NOT NULL,
    last_seen_at timestamp with time zone DEFAULT now() NOT NULL,
    occurrences integer DEFAULT 1 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: TABLE alert_events; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.alert_events IS 'Operational and invariant alerts. STOCK_DRIFT and NEGATIVE_STOCK mean the numbers cannot be trusted and belong in the same table precisely so they cannot be filtered out of a count.';


--
-- Name: ack_alert(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.ack_alert(p_alert_id uuid, p_note text DEFAULT NULL::text) RETURNS public.alert_events
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.alert_events;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may acknowledge an alert' using errcode = '42501';
  end if;

  update public.alert_events a
     set status = 'ACK',
         acknowledged_by = (select auth.uid()),
         acknowledged_at = now(),
         data = case when p_note is null or btrim(p_note) = ''
                     then a.data
                     else a.data || jsonb_build_object('note', btrim(p_note)) end,
         updated_at = now()
   where a.id = p_alert_id
     and a.tenant_id = v_tenant
     and a.status = 'OPEN'
  returning * into v_row;

  if v_row.id is null then
    -- Same message whether it does not exist, belongs to another tenant, or is not
    -- open. Distinguishing them would tell a caller about another tenant's data.
    raise exception 'no open alert with that id' using errcode = 'P0002';
  end if;

  return v_row;
end
$$;


--
-- Name: FUNCTION ack_alert(p_alert_id uuid, p_note text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.ack_alert(p_alert_id uuid, p_note text) IS 'Acknowledge an open alert, recording who looked and optionally why.';


--
-- Name: requisition_lines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.requisition_lines (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    requisition_id uuid NOT NULL,
    product_id uuid NOT NULL,
    qty_requested integer NOT NULL,
    qty_allocated integer,
    shortage_qty integer,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT requisition_lines_qty_allocated_check CHECK (((qty_allocated IS NULL) OR (qty_allocated >= 0))),
    CONSTRAINT requisition_lines_qty_requested_check CHECK ((qty_requested > 0))
);


--
-- Name: COLUMN requisition_lines.qty_allocated; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.requisition_lines.qty_allocated IS 'What FEFO found, null until approved. Nullable on purpose: "allocated nothing" and "not attempted" are different answers.';


--
-- Name: add_requisition_line(uuid, uuid, integer); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) RETURNS public.requisition_lines
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_status text;
  v_requester uuid;
  v_row public.requisition_lines;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;
  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'PHARMACY_MANAGER')) then
    raise exception 'only the requester may edit a draft' using errcode = '42501';
  end if;
  if p_qty_requested < 1 then
    raise exception 'a quantity below one is not a request' using errcode = '22023';
  end if;
  select r.status, r.requested_by into v_status, v_requester
  from public.requisitions r
  where r.id = p_requisition_id and r.tenant_id = v_tenant
  for update;
  if v_status is null then
    raise exception 'no requisition % in this tenant', p_requisition_id using errcode = 'P0002';
  end if;
  if v_requester is distinct from (select auth.uid()) then
    raise exception 'only the requester may edit a draft' using errcode = '42501';
  end if;
  if v_status <> 'DRAFT' then
    raise exception 'a % request cannot be changed; raise a new one', v_status using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.products p
    where p.id = p_product_id and p.tenant_id = v_tenant and p.is_active
  ) then
    raise exception 'no active product % in this tenant', p_product_id using errcode = 'P0002';
  end if;
  insert into public.requisition_lines (tenant_id, requisition_id, product_id, qty_requested)
  values (v_tenant, p_requisition_id, p_product_id, p_qty_requested)
  returning * into v_row;
  return v_row;
end
$$;


--
-- Name: FUNCTION add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) IS 'Add a line to a DRAFT requisition. Refused once the request is SUBMITTED, because a submitted request is a promise and changing it would bypass approval.';


--
-- Name: delivery_stops; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.delivery_stops (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    trip_id uuid NOT NULL,
    requisition_id uuid,
    facility_id uuid NOT NULL,
    sequence integer NOT NULL,
    status private.stop_status DEFAULT 'PENDING'::private.stop_status NOT NULL,
    eta timestamp with time zone,
    arrived_at timestamp with time zone,
    delivered_at timestamp with time zone,
    failure_reason text,
    latitude numeric(9,6),
    longitude numeric(9,6),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    closed_at timestamp with time zone,
    CONSTRAINT delivery_stops_arrived_check CHECK (((arrived_at IS NULL) OR (status <> 'PENDING'::private.stop_status))),
    CONSTRAINT delivery_stops_closed_check CHECK (((closed_at IS NULL) OR (status = ANY (ARRAY['DELIVERED'::private.stop_status, 'FAILED'::private.stop_status, 'RETURNED'::private.stop_status, 'SKIPPED'::private.stop_status])))),
    CONSTRAINT delivery_stops_delivered_check CHECK (((delivered_at IS NULL) OR (status = ANY (ARRAY['DELIVERED'::private.stop_status, 'RETURNED'::private.stop_status])))),
    CONSTRAINT delivery_stops_failure_check CHECK (((status = 'FAILED'::private.stop_status) = ((failure_reason IS NOT NULL) AND (btrim(failure_reason) <> ''::text)))),
    CONSTRAINT delivery_stops_latitude_check CHECK (((latitude IS NULL) OR ((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric)))),
    CONSTRAINT delivery_stops_longitude_check CHECK (((longitude IS NULL) OR ((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric)))),
    CONSTRAINT delivery_stops_sequence_check CHECK ((sequence > 0))
);


--
-- Name: TABLE delivery_stops; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.delivery_stops IS 'One facility on one run. Failure_reason is required exactly when the stop failed, which is enforced as a check in both directions so neither half can be faked.';


--
-- Name: COLUMN delivery_stops.closed_at; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.delivery_stops.closed_at IS 'When the stop stopped being open, whatever the outcome. DELIVERED, FAILED, RETURNED and SKIPPED all have one; PENDING and ARRIVED never do.';


--
-- Name: add_trip_stop(uuid, uuid, uuid, integer); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid DEFAULT NULL::uuid, p_sequence integer DEFAULT NULL::integer) RETURNS public.delivery_stops
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_trip   public.trips;
  v_next   integer;
  v_row    public.delivery_stops;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'DISPATCHER')) then
    raise exception 'your role cannot plan stops' using errcode = '42501';
  end if;

  select * into v_trip from public.trips t
  where t.id = p_trip_id and t.tenant_id = v_tenant;

  if not found then
    raise exception 'no trip % in this tenant', p_trip_id using errcode = 'P0002';
  end if;

  -- Stops are added to a plan, not to a run on the road. A dispatcher who needs a
  -- different order should cancel and re-plan, because the driver's phone holds
  -- the stop list it was given.
  if v_trip.status <> 'PLANNED' then
    raise exception 'this run is %, stops are only added while it is PLANNED', v_trip.status
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.facilities f
    where f.id = p_facility_id and f.tenant_id = v_tenant and f.is_active
  ) then
    raise exception 'no active facility % in this tenant', p_facility_id using errcode = 'P0002';
  end if;

  -- A requisition may only be served by its own facility's run. Without this, a
  -- dispatcher could route a pharmacy's order to a stop at a different pharmacy and
  -- the delivery would be recorded against the wrong site.
  if p_requisition_id is not null then
    if not exists (
      select 1 from public.requisitions r
      where r.id = p_requisition_id and r.tenant_id = v_tenant and r.status = 'ALLOCATED'
        and r.facility_id = p_facility_id
    ) then
      raise exception 'requisition % is not an allocated request for that facility', p_requisition_id
        using errcode = 'P0002';
    end if;
  end if;

  if p_sequence is null then
    -- Appended, so the default is "after everything already planned" rather than
    -- a number somebody has to keep in their head.
    select coalesce(max(sequence), 0) + 1 into v_next
    from public.delivery_stops s where s.trip_id = p_trip_id;
  else
    v_next := p_sequence;
  end if;

  insert into public.delivery_stops (tenant_id, trip_id, requisition_id, facility_id, sequence, status)
  values (v_tenant, p_trip_id, p_requisition_id, p_facility_id, v_next, 'PENDING')
  returning * into v_row;

  return v_row;
end
$$;


--
-- Name: adjust_stock(uuid, uuid, uuid, bigint, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform private.require_inventory_write('adjust_stock');
  return private.post_stock_movement(
    p_location_id  => p_location_id,
    p_product_id   => p_product_id,
    p_batch_id     => p_batch_id,
    p_qty_delta    => p_qty_delta,
    p_txn_type     => 'ADJUSTMENT',
    p_reason_code  => p_reason_code,
    p_notes        => p_notes
  );
end;
$$;


--
-- Name: FUNCTION adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text) IS 'Manual correction in either direction. p_reason_code is mandatory: an unexplained difference in stock is not a correction, it is a hole.';


--
-- Name: allocate_requisition(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.allocate_requisition(p_requisition_id uuid) RETURNS TABLE(requisition_id uuid, line_product uuid, requested integer, allocated integer, shortage integer)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: FUNCTION allocate_requisition(p_requisition_id uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.allocate_requisition(p_requisition_id uuid) IS 'Approve a SUBMITTED requisition, reserving stock FEFO and recording the exact batch and location of every reserved unit. Partial allocations keep their shortage. A requester cannot approve their own request.';


--
-- Name: arrive_at_stop(uuid, numeric, numeric); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.arrive_at_stop(p_stop_id uuid, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric) RETURNS public.delivery_stops
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.delivery_stops;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  -- May only be worked by the driver this run is assigned to.
  if not exists (
    select 1 from public.delivery_stops s
    join public.trips t on t.id = s.trip_id
    where s.id = p_stop_id and s.tenant_id = v_tenant and t.driver_id = (select auth.uid())
  ) then
    raise exception 'this stop is not on your run' using errcode = 'P0002';
  end if;

  select * into v_row from public.delivery_stops s where s.id = p_stop_id for update;

  if v_row.status <> 'PENDING' then
    raise exception 'this stop is already %', v_row.status using errcode = '22023';
  end if;

  update public.delivery_stops s
  set status = 'ARRIVED',
      arrived_at = now(),
      latitude = coalesce(p_latitude, s.latitude),
      longitude = coalesce(p_longitude, s.longitude),
      updated_at = now()
  where s.id = p_stop_id
  returning * into v_row;

  return v_row;
end
$$;


--
-- Name: ci_run_alert_scan(); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.ci_run_alert_scan() RETURNS TABLE(raised integer, skipped integer)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  c_tenant constant uuid := '22222222-0000-4000-8000-000000000001';
  v_sub   uuid;
begin
  select p.id into v_sub
    from public.profiles p
   where p.tenant_id = c_tenant and p.is_active
   order by (p.role = 'TENANT_ADMIN') desc nulls last, p.created_at
   limit 1;

  if v_sub is null then
    raise exception 'the fixture has no administrator to run the scan as'
      using errcode = 'P0002';
  end if;

  -- Both GUCs are set, and that is not belt-and-braces.
  --
  -- auth.uid() reads the `request.jwt.claim.sub` custom GUC -- which is what
  -- supabase/seed.sql impersonates with, and what the local compat shim implements.
  -- The `request.jwt.claims` JSON carries the `role` and `aal` claims, and is what
  -- 20260101000075 sets for the nightly worker. Setting only one of the two leaves a
  -- function that resolves no tenant in one environment and works in the other.
  perform set_config('request.jwt.claim.sub', v_sub::text, true);
  perform set_config('request.jwt.claims', json_build_object(
    'sub', v_sub::text,
    'aal', 'aal2',
    'role', 'authenticated'
  )::text, true);

  select * into raised, skipped from api.run_alert_scan();

  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '{}', true);
  return next;
end;
$$;


--
-- Name: ci_seed_fixture(uuid, uuid, uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  c_slug     constant text := 'ci-fixture';
  c_tenant   constant uuid := '22222222-0000-4000-8000-000000000001';
  c_facility constant uuid := '22222222-0000-4000-8000-000000000201';
  c_loc_a    constant uuid := '22222222-0000-4000-8000-000000000202';
  c_loc_b    constant uuid := '22222222-0000-4000-8000-000000000203';
  c_prod_a   constant uuid := '22222222-0000-4000-8000-000000000301';
  c_prod_b   constant uuid := '22222222-0000-4000-8000-000000000302';
  v_batch_short constant uuid := '22222222-0000-4000-8000-000000000401';
  v_batch_fresh constant uuid := '22222222-0000-4000-8000-000000000402';
  v_raised integer;
begin
  if p_admin is null or p_pharmacy is null or p_driver is null then
    raise exception 'the fixture needs three account ids; create them first'
      using errcode = '22023';
  end if;

  if exists (
    select 1 from auth.users u
     where u.id in (p_admin, p_pharmacy, p_driver)
       and u.email not like 'ci-%@bershama.test'
  ) then
    raise exception 'the fixture only adopts ci-*@bershama.test accounts'
      using errcode = '42501';
  end if;

  perform set_config('request.jwt.claim.sub', '', true);

  -- Idempotent by replacement rather than by error: a rerun after a partial failure
  -- should converge, not need a human to work out which half of the last run landed.
  --
  -- The immutability guards are suspended for the drop and restored immediately
  -- after, in the same transaction: a failure below rolls the suspension back with it.
  alter table public.audit_logs         disable trigger audit_logs_immutable;
  alter table public.stock_ledger       disable trigger stock_ledger_immutable;
  alter table public.proofs_of_delivery disable trigger proofs_of_delivery_immutable;

  -- The four tables whose tenant_id does not cascade. Without this the tenant
  -- delete below is refused by the first of them that has a row.
  delete from public.requisition_lines where tenant_id = c_tenant;
  delete from public.live_positions    where tenant_id = c_tenant;
  delete from public.requisitions      where tenant_id = c_tenant;
  delete from public.trips             where tenant_id = c_tenant;

  delete from public.tenants where slug = c_slug;

  alter table public.audit_logs         enable trigger audit_logs_immutable;
  alter table public.stock_ledger       enable trigger stock_ledger_immutable;
  alter table public.proofs_of_delivery enable trigger proofs_of_delivery_immutable;

  insert into public.tenants (id, slug, name_en, name_ar, country_code, currency_code, vat_rate, timezone, locale_default)
  values (c_tenant, c_slug, 'CI Fixture', 'منشأة الاختبار', 'EG', 'EGP', 14, 'Africa/Cairo', 'en');

  insert into public.profiles (id, tenant_id, role, full_name, is_active, locale)
  values
    (p_admin,    c_tenant, 'TENANT_ADMIN',     'CI Admin',    true, 'en'),
    (p_pharmacy, c_tenant, 'PHARMACY_MANAGER', 'CI Pharmacy', true, 'en'),
    (p_driver,   c_tenant, 'DRIVER',           'CI Driver',   true, 'en');

  -- Enough inventory for the alert scan to have something to raise. The dates are
  -- relative to now() rather than fixed, because a fixture with a fixed expiry stops
  -- testing anything the day it passes -- which is the failure this migration exists to
  -- end, repeated one level down.
  insert into public.facilities (id, tenant_id, kind, code, name_en, name_ar)
  values (c_facility, c_tenant, 'WAREHOUSE', 'CI-WH', 'CI Warehouse', 'مستودع الاختبار');

  insert into public.storage_locations (id, tenant_id, facility_id, kind, code, name_en, name_ar)
  values
    (c_loc_a, c_tenant, c_facility, 'AMBIENT', 'CI-A1', 'CI Aisle 1', 'ممر أ'),
    (c_loc_b, c_tenant, c_facility, 'COLD',    'CI-C1', 'CI Cold',    'ثلاجة');

  insert into public.products (id, tenant_id, sku, name_en, name_ar, form, strength, uom, pack_size)
  values
    (c_prod_a, c_tenant, 'CI-001', 'CI Paracetamol 500mg', 'باراسيتامول', 'TABLET', '500mg', 'BOX', 10),
    (c_prod_b, c_tenant, 'CI-002', 'CI Vaccine 5ml',       'لقاح',        'VIAL',    '5ml',  'VIAL', 1);

  insert into public.batches (id, tenant_id, product_id, lot_number, mfg_date, expiry_date,
                              unit_cost_minor, supplier_name, supplier_ref, status)
  values
    (v_batch_short, c_tenant, c_prod_a, 'CI-LOT-SHORT',
     current_date - 700, current_date + 20, 4500,
     'CI Supplier', 'CI-PO-0001', 'RELEASED'),
    (v_batch_fresh, c_tenant, c_prod_b, 'CI-LOT-FRESH',
     current_date - 10, current_date + 500, 12800,
     'CI Supplier', 'CI-PO-0002', 'RELEASED');

  -- Stock is created by writing to the ledger, never by inserting a balance.
  --
  -- The alert scan only considers a batch that is *holding* stock -- its candidate
  -- query requires a positive qty_on_hand -- so a fixture with batches and no stock
  -- raises nothing and alerts.spec.ts fails against a page that is working.
  --
  -- stock_balances is deliberately derived: writing to it directly is how a client
  -- would invent inventory that never arrived, which is why every movement in this
  -- schema goes through the ledger. The fixture follows the same rule rather than
  -- reaching past it, and the balance trigger does the rest.
  insert into public.stock_ledger (
    tenant_id, facility_id, location_id, product_id, batch_id,
    qty_delta, txn_type, reference_type, unit_cost_minor, actor_user_id, notes
  ) values
    (c_tenant, c_facility, c_loc_a, c_prod_a, v_batch_short,
     100, 'RECEIPT', 'CI_FIXTURE', 4500, p_admin, 'CI fixture receipt'),
    (c_tenant, c_facility, c_loc_b, c_prod_b, v_batch_fresh,
     40, 'RECEIPT', 'CI_FIXTURE', 12800, p_admin, 'CI fixture receipt');

  -- Raise the alerts now rather than making the test wait for a scan it did not ask
  -- for, and so a fixture that cannot raise anything fails at seed time.
  select raised into v_raised from api.ci_run_alert_scan();

  return jsonb_build_object(
    'tenant', c_tenant,
    'admin', p_admin,
    'pharmacy', p_pharmacy,
    'driver', p_driver,
    'alerts_raised', coalesce(v_raised, 0)
  );
end;
$$;


--
-- Name: FUNCTION ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid) IS 'Create or replace the browser-suite fixture: one tenant, three ci-* accounts given roles, and enough inventory to raise an alert. Scoped to a constant tenant.';


--
-- Name: ci_teardown_fixture(); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.ci_teardown_fixture() RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  c_slug   constant text := 'ci-fixture';
  c_tenant constant uuid := '22222222-0000-4000-8000-000000000001';
  v_tenant uuid;
begin
  select t.id into v_tenant from public.tenants t where t.slug = c_slug;

  if v_tenant is null then
    return jsonb_build_object('tenant', null, 'removed', false);
  end if;

  -- The append-only guards refuse the cascade: dropping the tenant deletes its
  -- ledger rows and its audit trail, and both tables are immutable by trigger. That
  -- immutability is the right default -- it is what stops a client rewriting history
  -- -- and dropping a fixture tenant is precisely the one case where the history is
  -- not worth keeping. So it is suspended for exactly this statement and restored in
  -- the same transaction, which also means a failure here cannot leave it disabled.
  alter table public.audit_logs         disable trigger audit_logs_immutable;
  alter table public.stock_ledger       disable trigger stock_ledger_immutable;
  alter table public.proofs_of_delivery disable trigger proofs_of_delivery_immutable;

  delete from public.requisition_lines where tenant_id = v_tenant;
  delete from public.live_positions    where tenant_id = v_tenant;
  delete from public.requisitions      where tenant_id = v_tenant;
  delete from public.trips             where tenant_id = v_tenant;

  delete from public.tenants where id = v_tenant;

  alter table public.audit_logs         enable trigger audit_logs_immutable;
  alter table public.stock_ledger       enable trigger stock_ledger_immutable;
  alter table public.proofs_of_delivery enable trigger proofs_of_delivery_immutable;

  return jsonb_build_object('tenant', v_tenant, 'removed', true);
end;
$$;


--
-- Name: FUNCTION ci_teardown_fixture(); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.ci_teardown_fixture() IS 'Remove the browser-suite fixture tenant. Scoped to a constant slug. Auth users are removed by the calling script, which created them through the Admin API.';


--
-- Name: complete_stop(uuid, text, text, text, text, text, text, numeric, numeric); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text DEFAULT NULL::text, p_photo_url text DEFAULT NULL::text, p_device_id text DEFAULT NULL::text, p_unsigned_reason text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric) RETURNS public.delivery_stops
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: FUNCTION complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric) IS 'Sign for a stop and close it, in one transaction. Two writes could disagree -- a signed delivery nobody closed, or a closed delivery with no evidence -- and the second is what a dispute turns on. A signature is not required: a real delivery that was not signed is recorded with a reason rather than lost or invented.';


--
-- Name: trips; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.trips (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    vehicle_id uuid,
    driver_id uuid,
    run_date date NOT NULL,
    status private.trip_status DEFAULT 'PLANNED'::private.trip_status NOT NULL,
    notes text,
    started_at timestamp with time zone,
    ended_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT trips_cancelled_not_in_transit CHECK ((NOT ((status = 'CANCELLED'::private.trip_status) AND (started_at IS NOT NULL)))),
    CONSTRAINT trips_ended_has_time CHECK (((status <> 'COMPLETED'::private.trip_status) OR ((ended_at IS NOT NULL) AND (started_at IS NOT NULL)))),
    CONSTRAINT trips_started_has_time CHECK (((status <> ALL (ARRAY['IN_TRANSIT'::private.trip_status, 'COMPLETED'::private.trip_status])) OR (started_at IS NOT NULL)))
);


--
-- Name: TABLE trips; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.trips IS 'One driver''s run for one day. Cancelling an IN_TRANSIT run is refused: the stock has left the warehouse and has to be accounted for somewhere, and a cancelled run is not somewhere.';


--
-- Name: CONSTRAINT trips_started_has_time ON trips; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON CONSTRAINT trips_started_has_time ON public.trips IS 'A run that is on the road has a start time. DISPATCHED is exempt on purpose: that is the paperwork leaving, not the van. An IN_TRANSIT run with no start time would tell a dispute nothing.';


--
-- Name: complete_trip(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.complete_trip(p_trip_id uuid) RETURNS public.trips
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: FUNCTION complete_trip(p_trip_id uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.complete_trip(p_trip_id uuid) IS 'Close a run. Refused while any stop is PENDING or ARRIVED, and says how many: a run that completes with an unvisited stop is a customer nobody called and nobody knows it.';


--
-- Name: batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.batches (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    product_id uuid NOT NULL,
    lot_number text NOT NULL,
    mfg_date date NOT NULL,
    expiry_date date NOT NULL,
    unit_cost_minor bigint DEFAULT 0 NOT NULL,
    status private.batch_status DEFAULT 'QUARANTINED'::private.batch_status NOT NULL,
    supplier_name text,
    supplier_ref text,
    status_reason text,
    status_changed_at timestamp with time zone,
    status_changed_by uuid,
    released_at timestamp with time zone,
    released_by uuid,
    received_at timestamp with time zone DEFAULT now() NOT NULL,
    deleted_at timestamp with time zone,
    deleted_by uuid,
    delete_reason text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT batches_check CHECK ((expiry_date > mfg_date)),
    CONSTRAINT batches_lot_number_check CHECK ((length(btrim(lot_number)) > 0)),
    CONSTRAINT batches_unit_cost_minor_check CHECK ((unit_cost_minor >= 0))
);


--
-- Name: TABLE batches; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.batches IS 'One lot of one product. Never hard-deleted, because a lot number in an audit trail must still resolve to its batch years later. A correction is a compensating stock movement plus deleted_at, and only when no stock remains.';


--
-- Name: COLUMN batches.unit_cost_minor; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.batches.unit_cost_minor IS 'Integer minor units, never a float. See docs/adr/0004.';


--
-- Name: COLUMN batches.status; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.batches.status IS 'A state machine, not a boolean. QUARANTINED (received, awaiting inspection) and RECALLED (withdrawn by a manufacturer or regulator) demand different actions from different people, and one flag cannot express both.';


--
-- Name: create_batch(uuid, text, date, date, bigint, text, text, boolean); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint DEFAULT 0, p_supplier_name text DEFAULT NULL::text, p_supplier_ref text DEFAULT NULL::text, p_release_now boolean DEFAULT false) RETURNS public.batches
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := private.current_tenant_id();
  v_batch  public.batches;
begin
  perform private.require_inventory_write('create_batch');

  if v_tenant is null then
    raise exception using errcode = '42501', message = 'not_authenticated';
  end if;

  if p_lot_number is null or btrim(p_lot_number) = '' then
    raise exception using errcode = 'P0001', message = 'lot_number_required';
  end if;

  if p_expiry_date <= p_mfg_date then
    raise exception using errcode = 'P0001',
      message = 'invalid_expiry_date',
      detail  = json_build_object(
        'mfg_date',    p_mfg_date,
        'expiry_date', p_expiry_date
      )::text;
  end if;

  -- The unique index would reject a duplicate lot for this product, but a
  -- constraint violation is a poor message. Checked explicitly so the client can
  -- say "lot LOT-1 already exists for this product".
  if exists (
    select 1 from public.batches b
    where b.tenant_id = v_tenant
      and b.product_id = p_product_id
      and lower(btrim(b.lot_number)) = lower(btrim(p_lot_number))
      and b.deleted_at is null
  ) then
    raise exception using errcode = 'P0001',
      message = 'duplicate_lot_number',
      detail  = json_build_object(
        'lot_number', p_lot_number,
        'product_id', p_product_id
      )::text;
  end if;

  insert into public.batches (
    tenant_id, product_id, lot_number, mfg_date, expiry_date,
    unit_cost_minor, supplier_name, supplier_ref, status
  )
  values (
    v_tenant, p_product_id, btrim(p_lot_number), p_mfg_date, p_expiry_date,
    p_unit_cost_minor, p_supplier_name, p_supplier_ref,
    case when p_release_now then 'RELEASED'::private.batch_status
         else 'QUARANTINED'::private.batch_status end
  )
  returning * into v_batch;

  if p_release_now then
    v_batch := private.transition_batch(v_batch.id, 'RELEASED', 'released on receipt');
  end if;

  return v_batch;
end;
$$;


--
-- Name: storage_locations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.storage_locations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    facility_id uuid NOT NULL,
    kind private.location_kind NOT NULL,
    code text NOT NULL,
    name_en text NOT NULL,
    name_ar text NOT NULL,
    temp_min_c numeric(5,2),
    temp_max_c numeric(5,2),
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT storage_locations_check CHECK (((temp_min_c IS NULL) OR (temp_max_c IS NULL) OR (temp_min_c < temp_max_c))),
    CONSTRAINT storage_locations_code_check CHECK ((code ~ '^[A-Z0-9][A-Z0-9._-]{1,23}$'::text)),
    CONSTRAINT storage_locations_name_ar_check CHECK ((length(btrim(name_ar)) > 0)),
    CONSTRAINT storage_locations_name_en_check CHECK ((length(btrim(name_en)) > 0))
);


--
-- Name: TABLE storage_locations; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.storage_locations IS 'A position inside a facility, with a condition: ambient, cold, frozen, quarantined, or the virtual in-transit area. Stock is held against a location, not a facility, so a temperature excursion can be scoped to the shelves that were actually affected.';


--
-- Name: COLUMN storage_locations.kind; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.storage_locations.kind IS 'QUARANTINE holds received-but-not-yet-released goods: accounted for, not available. IN_TRANSIT is virtual and belongs to the distributor rather than to a facility, which is what makes expiry ownership unambiguous while a van moves.';


--
-- Name: create_location(uuid, text, text, text, text, numeric, numeric); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text DEFAULT 'AMBIENT'::text, p_temp_min_c numeric DEFAULT NULL::numeric, p_temp_max_c numeric DEFAULT NULL::numeric) RETURNS public.storage_locations
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_row public.storage_locations;
begin
  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may create a location'
      using errcode = '42501';
  end if;

  if btrim(coalesce(p_code, '')) = '' or btrim(coalesce(p_name_en, '')) = ''
     or btrim(coalesce(p_name_ar, '')) = '' then
    raise exception 'code, name_en and name_ar are all required' using errcode = '22023';
  end if;

  -- A cold-store range that can never be satisfied is worse than no range: it
  -- would look configured and never trigger.
  if p_temp_min_c is not null and p_temp_max_c is not null and p_temp_min_c > p_temp_max_c then
    raise exception 'the maximum cannot be below the minimum' using errcode = '22023';
  end if;

  if p_kind = 'IN_TRANSIT' then
    -- Transit locations are created by the dispatch flow when a trip starts. A
    -- hand-made one would appear in a stock count as a shelf that is not
    -- physically anywhere.
    raise exception 'IN_TRANSIT locations are created by dispatch, not by hand'
      using errcode = '22023';
  end if;

  insert into public.storage_locations (
    tenant_id, facility_id, code, name_en, name_ar, kind, temp_min_c, temp_max_c, is_active
  )
  values (
    (select private.current_tenant_id()), p_facility_id, btrim(p_code),
    btrim(p_name_en), btrim(p_name_ar), coalesce(nullif(btrim(p_kind), '')::private.location_kind, 'AMBIENT'::private.location_kind),
    p_temp_min_c, p_temp_max_c, true
  )
  returning * into v_row;

  return v_row;
end
$$;


--
-- Name: FUNCTION create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) IS 'Create a storage location. IN_TRANSIT is refused: transit locations are created by dispatch, and a hand-made one would appear in a stock count as a shelf that is not physically anywhere.';


--
-- Name: products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.products (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    sku text NOT NULL,
    name_en text NOT NULL,
    name_ar text NOT NULL,
    generic_name_en text,
    generic_name_ar text,
    brand text,
    form private.product_form NOT NULL,
    strength text NOT NULL,
    strength_unit private.strength_unit,
    pack_size integer DEFAULT 1 NOT NULL,
    uom private.stock_unit DEFAULT 'BOX'::private.stock_unit NOT NULL,
    atc_code text,
    gtin text,
    eda_reg_no text,
    requires_prescription boolean DEFAULT true NOT NULL,
    is_controlled boolean DEFAULT false NOT NULL,
    is_cold_chain boolean DEFAULT false NOT NULL,
    is_serialised boolean DEFAULT false NOT NULL,
    shelf_life_months integer DEFAULT 24 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    sell_price_minor bigint DEFAULT 0 NOT NULL,
    manufacturer text,
    drug_class text,
    source text,
    dosage_form_id uuid,
    CONSTRAINT products_atc_code_check CHECK (((atc_code IS NULL) OR (atc_code ~ '^[A-Z][0-9A-Z]{5,6}$'::text))),
    CONSTRAINT products_gtin_check CHECK (((gtin IS NULL) OR (gtin ~ '^[0-9]{8,14}$'::text))),
    CONSTRAINT products_name_ar_check CHECK ((length(btrim(name_ar)) > 0)),
    CONSTRAINT products_name_en_check CHECK ((length(btrim(name_en)) > 0)),
    CONSTRAINT products_pack_size_check CHECK ((pack_size > 0)),
    CONSTRAINT products_sell_price_minor_check CHECK ((sell_price_minor >= 0)),
    CONSTRAINT products_shelf_life_months_check CHECK (((shelf_life_months >= 1) AND (shelf_life_months <= 240))),
    CONSTRAINT products_sku_check CHECK ((sku ~ '^[A-Z0-9][A-Z0-9._-]{1,31}$'::text)),
    CONSTRAINT products_strength_check CHECK ((length(btrim(strength)) > 0))
);


--
-- Name: TABLE products; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.products IS 'The catalogue. sell_price_minor is what the tenant charges; batches.unit_cost_minor is what it paid. Neither is derived from the other, and the difference between them is the margin -- see sell_price_minor for why the price lives here and the cost lives on the batch.';


--
-- Name: COLUMN products.uom; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.products.uom IS 'The single unit stock is counted in. Deliberately one per product: multi-unit conversion would introduce fractional quantities, and a distributor whose customers order in boxes gains no accuracy from it.';


--
-- Name: COLUMN products.sell_price_minor; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.products.sell_price_minor IS 'What the distributor charges per unit, in piastres (ADR 0004: integer minor units, never a float). 0 means not priced yet, and margin surfaces must treat 0 as unknown rather than as free -- a product priced at zero is a data-entry omission, not a giveaway. Paired with batches.unit_cost_minor, which is what was paid: sell minus cost is the margin per unit for that batch, which is the figure that varies when a near-expiry consignment is sold off.';


--
-- Name: COLUMN products.manufacturer; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.products.manufacturer IS 'Who manufactures the product. Null when unknown; a pharmacy substitutes on this.';


--
-- Name: COLUMN products.drug_class; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.products.drug_class IS 'Therapeutic class as published by the register the row was imported from.';


--
-- Name: COLUMN products.source; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.products.source IS 'Provenance of the row''s catalogue data, e.g. the EDA register import and its licence.';


--
-- Name: COLUMN products.dosage_form_id; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.products.dosage_form_id IS 'The tenant-defined dosage form, when one was chosen. NULL falls back to the legacy form enum.';


--
-- Name: create_product(text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, bigint, uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text DEFAULT NULL::text, p_generic_name_ar text DEFAULT NULL::text, p_brand text DEFAULT NULL::text, p_form text DEFAULT NULL::text, p_strength text DEFAULT NULL::text, p_strength_unit text DEFAULT NULL::text, p_pack_size integer DEFAULT NULL::integer, p_uom text DEFAULT NULL::text, p_atc_code text DEFAULT NULL::text, p_gtin text DEFAULT NULL::text, p_eda_reg_no text DEFAULT NULL::text, p_requires_prescription boolean DEFAULT false, p_is_controlled boolean DEFAULT false, p_is_cold_chain boolean DEFAULT false, p_shelf_life_months integer DEFAULT NULL::integer, p_sell_price_minor bigint DEFAULT 0, p_dosage_form_id uuid DEFAULT NULL::uuid) RETURNS public.products
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.products;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may add a product' using errcode = '42501';
  end if;

  if p_dosage_form_id is not null and not exists (
    select 1 from public.dosage_forms d
    where d.id = p_dosage_form_id
      and d.tenant_id = v_tenant
      and d.is_active
  ) then
    raise exception 'dosage form % is not an active form for this tenant', p_dosage_form_id
      using errcode = '22023';
  end if;

  insert into public.products (
    tenant_id, sku, name_en, name_ar, generic_name_en, generic_name_ar, brand, form,
    strength, strength_unit, pack_size, uom, atc_code, gtin, eda_reg_no,
    requires_prescription, is_controlled, is_cold_chain, shelf_life_months,
    sell_price_minor, dosage_form_id
  )
  values (
    v_tenant, btrim(p_sku), btrim(p_name_en), btrim(p_name_ar),
    nullif(btrim(coalesce(p_generic_name_en, '')), ''),
    nullif(btrim(coalesce(p_generic_name_ar, '')), ''),
    nullif(btrim(coalesce(p_brand, '')), ''),
    coalesce(nullif(btrim(coalesce(p_form, '')), ''), 'UNSPECIFIED')::private.product_form,
    nullif(btrim(coalesce(p_strength, '')), ''),
    nullif(btrim(coalesce(p_strength_unit, '')), '')::private.strength_unit,
    coalesce(p_pack_size, 1),
    coalesce(nullif(btrim(coalesce(p_uom, '')), ''), 'BOX')::private.stock_unit,
    nullif(upper(btrim(coalesce(p_atc_code, ''))), ''),
    nullif(btrim(coalesce(p_gtin, '')), ''),
    nullif(btrim(coalesce(p_eda_reg_no, '')), ''),
    coalesce(p_requires_prescription, false),
    coalesce(p_is_controlled, false),
    coalesce(p_is_cold_chain, false),
    coalesce(p_shelf_life_months, 1),
    coalesce(p_sell_price_minor, 0),
    p_dosage_form_id
  )
  returning * into v_row;

  return v_row;
end
$$;


--
-- Name: requisitions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.requisitions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    code text NOT NULL,
    facility_id uuid NOT NULL,
    status text DEFAULT 'DRAFT'::text NOT NULL,
    justification text,
    requested_by uuid,
    requested_at timestamp with time zone DEFAULT now() NOT NULL,
    submitted_at timestamp with time zone,
    decided_by uuid,
    decided_at timestamp with time zone,
    decision_note text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT requisitions_decision_complete CHECK (((decided_at IS NULL) = (decided_by IS NULL))),
    CONSTRAINT requisitions_status_check CHECK ((status = ANY (ARRAY['DRAFT'::text, 'SUBMITTED'::text, 'ALLOCATED'::text, 'REJECTED'::text, 'DISCARDED'::text]))),
    CONSTRAINT requisitions_terminal_has_time CHECK (((status <> ALL (ARRAY['ALLOCATED'::text, 'REJECTED'::text])) OR (decided_at IS NOT NULL)))
);


--
-- Name: TABLE requisitions; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.requisitions IS 'A facility request for stock. DRAFT is editable, SUBMITTED is the only state in which inventory is committed, ALLOCATED and REJECTED are terminal.';


--
-- Name: create_requisition(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.create_requisition(p_facility_id uuid, p_justification text DEFAULT NULL::text) RETURNS public.requisitions
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $_$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.requisitions;
  v_seq    bigint;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'PHARMACY_MANAGER')) then
    raise exception 'your role cannot raise a requisition' using errcode = '42501';
  end if;

  -- The code is derived, never supplied. A caller-chosen code is either a
  -- duplicate somebody will hit, or a gap in the sequence that makes the paper
  -- record and the database disagree about what exists.
  select coalesce(max(split_part(code, '-', 2)::bigint), 0) + 1 into v_seq
  from public.requisitions
  where tenant_id = v_tenant and code ~ '^REQ-[0-9]+$';

  insert into public.requisitions (tenant_id, code, facility_id, status, justification)
  values (v_tenant, 'REQ-' || lpad(v_seq::text, 6, '0'), p_facility_id, 'DRAFT',
          nullif(btrim(coalesce(p_justification, '')), ''))
  returning * into v_row;

  -- requested_by is the caller. Set here rather than left to the trigger, because
  -- the trigger sees no session either: these functions run as their owner.
  update public.requisitions
  set requested_by = (select auth.uid())
  where id = v_row.id;

  v_row.requested_by := (select auth.uid());
  return v_row;
end
$_$;


--
-- Name: FUNCTION create_requisition(p_facility_id uuid, p_justification text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.create_requisition(p_facility_id uuid, p_justification text) IS 'Open a DRAFT requisition with a derived REQ-NNNNNN code. requested_by is always the caller.';


--
-- Name: create_trip(date, uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.create_trip(p_run_date date, p_vehicle_id uuid DEFAULT NULL::uuid, p_notes text DEFAULT NULL::text) RETURNS public.trips
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.trips;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'DISPATCHER')) then
    raise exception 'your role cannot plan a run' using errcode = '42501';
  end if;

  if p_run_date is null then
    raise exception 'a run needs a date' using errcode = '22023';
  end if;

  -- Checked here with a message rather than by the unique index alone, because a
  -- duplicate-key error does not say which vehicle is already out.
  if p_vehicle_id is not null and exists (
    select 1 from public.trips t
    where t.tenant_id = v_tenant and t.vehicle_id = p_vehicle_id and t.run_date = p_run_date
      and t.status <> 'CANCELLED'
  ) then
    raise exception 'that vehicle is already out on %', p_run_date using errcode = '22023';
  end if;

  if p_vehicle_id is not null and not exists (
    select 1 from public.vehicles v
    where v.id = p_vehicle_id and v.tenant_id = v_tenant and v.is_active
  ) then
    raise exception 'no active vehicle % in this tenant', p_vehicle_id using errcode = 'P0002';
  end if;

  insert into public.trips (tenant_id, vehicle_id, run_date, status, notes)
  values (v_tenant, p_vehicle_id, p_run_date, 'PLANNED',
          nullif(btrim(coalesce(p_notes, '')), ''))
  returning * into v_row;

  return v_row;
end
$$;


--
-- Name: vehicles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vehicles (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    code text NOT NULL,
    description text,
    plate_number text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: TABLE vehicles; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.vehicles IS 'A van, identified by the registration on the paperwork. Deliberately minimal: no engine, insurance or MOT state -- that is a fleet system, not a distribution record.';


--
-- Name: create_vehicle(text, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.create_vehicle(p_code text, p_description text DEFAULT NULL::text, p_plate_number text DEFAULT NULL::text) RETURNS public.vehicles
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.vehicles;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if btrim(coalesce(p_code, '')) = '' then
    raise exception 'a vehicle needs a code' using errcode = '22023';
  end if;

  insert into public.vehicles (tenant_id, code, description, plate_number)
  values (v_tenant, btrim(p_code),
          nullif(btrim(coalesce(p_description, '')), ''),
          nullif(btrim(coalesce(p_plate_number, '')), ''))
  returning * into v_row;

  return v_row;
end
$$;


--
-- Name: current_tenant_id(); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.current_tenant_id() RETURNS uuid
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$
  select p.tenant_id
  from public.profiles p
  where p.id = (select auth.uid())
    and p.is_active
$$;


--
-- Name: FUNCTION current_tenant_id(); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.current_tenant_id() IS 'The caller''s tenant, readable from an invoker context. private.current_tenant_id() is unreachable from a client session, so read-path functions use this. Returns NULL when unauthenticated, which makes a tenant comparison false and the function return no rows rather than error.';


--
-- Name: dispatch_trip(uuid, uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.dispatch_trip(p_trip_id uuid, p_driver_id uuid) RETURNS public.trips
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.trips;
begin
  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'DISPATCHER')) then
    raise exception 'your role cannot dispatch a run' using errcode = '42501';
  end if;

  select * into v_row from public.trips t
  where t.id = p_trip_id and t.tenant_id = v_tenant for update;

  if not found then
    raise exception 'no trip % in this tenant', p_trip_id using errcode = 'P0002';
  end if;

  if v_row.status <> 'PLANNED' then
    raise exception 'this run is already %', v_row.status using errcode = '22023';
  end if;

  if v_row.vehicle_id is null then
    raise exception 'assign a vehicle before dispatching' using errcode = '22023';
  end if;

  if not exists (select 1 from public.delivery_stops s where s.trip_id = p_trip_id) then
    raise exception 'a run with no stops would send a driver nowhere' using errcode = '22023';
  end if;

  -- The driver has to be somebody who can drive: a warehouse manager on a run is
  -- not a driver, and the trip view would then show them a signature they are not
  -- authorised to take.
  if not exists (
    select 1 from public.profiles p
    where p.id = p_driver_id and p.tenant_id = v_tenant and p.is_active
      and p.role in ('DRIVER', 'DISPATCHER')
  ) then
    raise exception 'that person is not a driver in this tenant' using errcode = 'P0002';
  end if;

  update public.trips t
  set driver_id = p_driver_id, status = 'DISPATCHED', updated_at = now()
  where t.id = p_trip_id
  returning * into v_row;

  return v_row;
end
$$;


--
-- Name: fail_stop(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.fail_stop(p_stop_id uuid, p_reason text) RETURNS public.delivery_stops
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.delivery_stops;
begin
  if btrim(coalesce(p_reason, '')) = '' then
    -- A dispatcher deciding whether to call again, reschedule or cancel needs
    -- three different answers, and "failed" without a reason is none of them.
    raise exception 'a failed stop needs a reason' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.delivery_stops s
    join public.trips t on t.id = s.trip_id
    where s.id = p_stop_id and s.tenant_id = v_tenant and t.driver_id = (select auth.uid())
  ) then
    raise exception 'this stop is not on your run' using errcode = 'P0002';
  end if;

  update public.delivery_stops s
  set status = 'FAILED',
      failure_reason = btrim(p_reason),
      closed_at = now(),
      updated_at = now()
  where s.id = p_stop_id and s.status in ('PENDING', 'ARRIVED')
  returning * into v_row;

  if not found then
    raise exception 'this stop cannot be failed from where it is' using errcode = '22023';
  end if;

  return v_row;
end
$$;


--
-- Name: FUNCTION fail_stop(p_stop_id uuid, p_reason text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.fail_stop(p_stop_id uuid, p_reason text) IS 'Fail a stop with a mandatory reason. A dispatcher deciding between calling again, rescheduling and cancelling needs three different answers and "failed" alone is none of them. Records closed_at, not delivered_at: nobody received anything, and a report counting delivered_at as stops closed would overstate deliveries by exactly the failed calls.';


--
-- Name: get_batch_stock(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.get_batch_stock(p_batch_id uuid) RETURNS TABLE(batch_id uuid, product_id uuid, product_name_en text, product_name_ar text, lot_number text, mfg_date date, expiry_date date, days_to_expiry integer, status private.batch_status, unit_cost_minor bigint, location_id uuid, location_code text, facility_id uuid, qty_on_hand bigint, qty_reserved bigint, qty_available bigint)
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$
  select
    v.batch_id, v.product_id, p.name_en, p.name_ar, v.lot_number,
    v.mfg_date, v.expiry_date, v.days_to_expiry, v.batch_status,
    v.unit_cost_minor, v.location_id, v.location_code, v.facility_id,
    v.qty_on_hand, v.qty_reserved, v.qty_available
  from public.v_inventory_by_batch v
  join public.products p on p.id = v.product_id
  where v.batch_id = p_batch_id
    and v.tenant_id = api.current_tenant_id()
  order by v.expiry_date
$$;


--
-- Name: FUNCTION get_batch_stock(p_batch_id uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.get_batch_stock(p_batch_id uuid) IS 'Every location holding a given batch, ordered by expiry. This is the "where is lot X right now" question, and it is the first thing needed for a recall.';


--
-- Name: get_product(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.get_product(p_product_id uuid) RETURNS jsonb
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$
  select to_jsonb(r)
  from (
    select
      p.*,
      coalesce(inv.qty_on_hand, 0)   as qty_on_hand,
      coalesce(inv.qty_available, 0) as qty_available,
      inv.earliest_expiry
    from public.products p
    left join public.v_product_stock_total inv
      on  inv.tenant_id  = p.tenant_id
      and inv.product_id = p.id
    where p.id = p_product_id
      and p.tenant_id = api.current_tenant_id()
  ) r
$$;


--
-- Name: handoff_trip(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.handoff_trip(p_trip_id uuid) RETURNS public.trips
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: FUNCTION handoff_trip(p_trip_id uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.handoff_trip(p_trip_id uuid) IS 'Record the physical handoff: move every reserved unit for the run from its warehouse location to that trip''s in-transit location, releasing the warehouse reservation. Repeat-safe; a replay finds nothing left to move.';


--
-- Name: issue_stock(uuid, uuid, uuid, bigint, text, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text DEFAULT NULL::text, p_reference_id text DEFAULT NULL::text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform private.require_inventory_write('issue_stock');
  if p_qty <= 0 then
    raise exception using errcode = 'P0001',
      message = 'quantity_must_be_positive',
      detail  = json_build_object('qty', p_qty)::text;
  end if;

  return private.post_stock_movement(
    p_location_id    => p_location_id,
    p_product_id     => p_product_id,
    p_batch_id       => p_batch_id,
    p_qty_delta      => -p_qty,
    p_txn_type       => 'ISSUE',
    p_reference_type => p_reference_type,
    p_reference_id   => p_reference_id,
    p_notes          => p_notes
  );
end;
$$;


--
-- Name: provision_tenant(text, text, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.provision_tenant(p_org_name text, p_full_name text, p_country_code text DEFAULT 'EG'::text, p_timezone text DEFAULT 'Africa/Cairo'::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $_$
declare
  v_uid       uuid := auth.uid();
  v_email     text;
  v_slug_base text;
  v_slug      text;
  v_tenant_id uuid;
  v_attempt   int := 0;
begin
  -- 1. Signed in, and signed in as a real person ────────────────────────────────
  if v_uid is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;

  select u.email into v_email
  from auth.users u
  where u.id = v_uid;

  -- A null email means an OAuth/OIDC identity, or a deleted user. Refusing is right in
  -- both cases: without an address there is nothing to invite later and nothing to
  -- recover an account with.
  if v_email is null then
    raise exception 'account has no email address; cannot provision' using errcode = '42501';
  end if;

  -- 2. One organisation per person, once ────────────────────────────────────────
  --
  -- Checked before anything is written, and again implicitly by the unique primary key
  -- on profiles.id: two concurrent calls cannot both win, because both would try to
  -- insert the same id. The loser gets a primary-key violation rather than a second
  -- tenant.
  if exists (select 1 from public.profiles p where p.id = v_uid) then
    raise exception 'already belongs to an organisation'
      using errcode = '42501',
            hint = 'To join another organisation, ask an administrator for an invitation.';
  end if;

  -- 3. Validate what a human typed ─────────────────────────────────────────────
  --
  -- Trimmed and length-bounded before use, because these values land in a
  -- NOT NULL/CHECK column and an over-long string should be a clear error rather than a
  -- constraint violation the caller has to decode.
  p_org_name  := left(btrim(coalesce(p_org_name, '')), 160);
  p_full_name := left(btrim(coalesce(p_full_name, '')), 120);

  if length(p_org_name) < 2 then
    raise exception 'organisation name is required' using errcode = '22023';
  end if;
  if length(p_full_name) < 2 then
    raise exception 'your name is required' using errcode = '22023';
  end if;

  -- Uppercase, two letters, restricted to the shape the schema expects.
  --
  -- Validated BEFORE any truncation, and that ordering is the whole point. Truncating
  -- first and validating second accepts 'EGYPT' by silently turning it into 'EG' -- a
  -- caller who fat-fingers a country is told nothing and shipped to the wrong currency
  -- jurisdiction. The assertion in self_serve_signup.test.sql that caught this is why the
  -- order is written down here.
  p_country_code := upper(btrim(coalesce(p_country_code, 'EG')));
  if p_country_code !~ '^[A-Z]{2}$' then
    raise exception 'country code must be two letters' using errcode = '22023';
  end if;

  p_timezone := coalesce(nullif(btrim(p_timezone), ''), 'Africa/Cairo');

  -- 4. A slug that satisfies the CHECK and does not collide ────────────────────
  --
  -- tenants.slug must match ^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]$, so anything that is not
  -- a lowercase letter or digit collapses to a hyphen. An Arabic or Chinese organisation
  -- name therefore slugifies to nothing, which is exactly why the fallback exists: the
  -- first two characters of the new tenant's uuid rather than an empty string or a name
  -- the user did not ask for.
  v_slug_base := trim(both '-' from
    regexp_replace(lower(p_org_name), '[^a-z0-9]+', '-', 'g'));

  if length(v_slug_base) < 3 then
    v_slug_base := 'org';
  end if;
  v_slug_base := left(v_slug_base, 55);

  -- Collisions are expected: two pharmacies will both be called "Pharmacy". A numeric
  -- suffix is enough and needs no coordination, because the slug is display-only and the
  -- uuid is the real key.
  loop
    v_slug := v_slug_base
      || case when v_attempt = 0 then '' else '-' || v_attempt::text end;

    exit when not exists (select 1 from public.tenants t where t.slug = v_slug);

    v_attempt := v_attempt + 1;
    if v_attempt > 200 then
      raise exception 'could not derive a unique organisation slug' using errcode = '40001';
    end if;
  end loop;

  -- 5. Create it ───────────────────────────────────────────────────────────────
  --
  -- Security definer, so RLS is bypassed here by design. Everything above is what makes
  -- that safe. The caller supplies no tenant_id, no role and no currency: those are set
  -- below from constants and the caller's verified identity, never from the request.
  insert into public.tenants (
    slug, name_en, country_code, currency_code, vat_rate, timezone, locale_default
  )
  values (
    v_slug,
    p_org_name,
    p_country_code,
    'EGP',          -- currency follows the country; the admin can change it later
    0,
    p_timezone,
    'en'
  )
  returning id into v_tenant_id;

  insert into public.profiles (id, tenant_id, role, full_name, is_active, locale)
  values (
    v_uid,
    v_tenant_id,
    'TENANT_ADMIN',  -- the person who created the organisation administers it
    p_full_name,
    true,
    'en'
  );

  return v_tenant_id;
end;
$_$;


--
-- Name: FUNCTION provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text) IS 'Self-serve onboarding: create one organisation and become its TENANT_ADMIN. Callable once per person -- a caller with an existing profile is refused. The caller never supplies tenant_id or role.';


--
-- Name: quarantine_batch(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.quarantine_batch(p_batch_id uuid, p_reason text) RETURNS public.batches
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform private.require_inventory_write('quarantine_batch');
  if p_reason is null or btrim(p_reason) = '' then
    raise exception using errcode = 'P0001',
      message = 'quarantine_reason_required',
      detail  = json_build_object('batch_id', p_batch_id)::text;
  end if;
  return private.transition_batch(p_batch_id, 'QUARANTINED', p_reason);
end;
$$;


--
-- Name: recall_batch(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.recall_batch(p_batch_id uuid, p_reason text) RETURNS public.batches
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform private.require_inventory_write('recall_batch');
  return private.transition_batch(p_batch_id, 'RECALLED', p_reason);
end;
$$;


--
-- Name: receive_stock(uuid, uuid, uuid, bigint, bigint, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint DEFAULT NULL::bigint, p_supplier_ref text DEFAULT NULL::text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_ledger_id bigint;
  v_batch     public.batches%rowtype;
begin
  perform private.require_inventory_write('receive_stock');

  v_ledger_id := private.post_stock_movement(
    p_location_id     => p_location_id,
    p_product_id      => p_product_id,
    p_batch_id        => p_batch_id,
    p_qty_delta       => p_qty,
    p_txn_type        => 'RECEIPT',
    p_reference_type  => 'purchase_receipt',
    p_reference_id    => p_supplier_ref,
    p_unit_cost_minor => p_unit_cost_minor,
    p_notes           => p_notes
  );

  -- A lot that ran out and has just been restocked is not finished. Leaving it
  -- DEPLETED would strand the stock that was just received: on the shelf, in
  -- every balance, and unsellable, with nothing anywhere reporting a problem.
  --
  -- The expiry is checked here rather than left to transition_batch to raise,
  -- because a supplier really can deliver expired goods. The receipt must succeed
  -- so the stock is accounted for and can then be written off; only the
  -- re-release is skipped. Letting the exception escape would roll back the
  -- receipt and refuse goods at the door that we would then have to receive
  -- somewhere else anyway.
  select b.* into v_batch
  from public.batches b
  where b.id = p_batch_id
    and b.tenant_id = private.current_tenant_id()
    and b.deleted_at is null;

  if found
     and v_batch.status = 'DEPLETED'
     and v_batch.expiry_date > current_date then
    perform private.transition_batch(
      p_batch_id => p_batch_id,
      p_to_status => 'RELEASED',
      p_reason   => 'restocked after write-off'
    );
  end if;

  return v_ledger_id;
end;
$$;


--
-- Name: FUNCTION receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text) IS 'Goods in from a supplier. qty is positive; the sign rule on the ledger binds it to RECEIPT. Receiving into a QUARANTINE location is the normal path, since nothing is available for supply until it is released. Added in 0011: a receipt into a DEPLETED lot re-releases it, unless the lot has since expired, in which case the goods are received and left DEPLETED so they can be written off.';


--
-- Name: record_cold_reading(uuid, numeric, timestamp with time zone, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_source text DEFAULT 'manual'::text, p_note text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid;
  v_min    numeric(6,2);
  v_max    numeric(6,2);
  v_when   timestamptz := coalesce(p_read_at, now());
  v_out    numeric(6,2);
  v_id     uuid;
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;

  -- The role gate, and it has to be *here* rather than left to RLS.
  --
  -- SECURITY DEFINER bypasses row-level security for the duration of the function, so the
  -- table's policies -- which grant write to nobody -- protect nothing on this path. The
  -- first version of this function checked only that somebody was signed in, so any driver
  -- could attest to a fridge temperature. The table comment claimed that could not happen
  -- and the code did not enforce it; the test is what found the gap.
  --
  -- This is the general trap: SECURITY DEFINER plus RLS means the *function* owns every
  -- check the policy would have made.
  if not (select private.has_role(
           'TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'PHARMACY_MANAGER'
         )) then
    raise exception 'only a pharmacy or warehouse manager may record a temperature'
      using errcode = '42501';
  end if;

  if p_temp_c is null or p_temp_c < -90 or p_temp_c > 90 then
    raise exception 'temperature out of range' using errcode = '22023';
  end if;

  if p_source not in ('manual', 'sensor', 'import') then
    raise exception 'unknown reading source' using errcode = '22023';
  end if;

  -- A reading dated in the future is a mistake, not a forecast. Backdating is allowed and
  -- legitimate: transcribing yesterday's paper log is how most of this data arrives.
  if v_when > now() + interval '5 minutes' then
    raise exception 'read_at is in the future' using errcode = '22023';
  end if;

  select l.tenant_id, l.temp_min_c, l.temp_max_c
    into v_tenant, v_min, v_max
  from public.storage_locations l
  where l.id = p_location_id;

  if v_tenant is null then
    raise exception 'no such location' using errcode = 'P0002';
  end if;

  -- Cross-tenant check against the caller's own tenant, not the location's, so a guessed
  -- location id writes a refusal rather than a row in somebody else's fridge.
  if v_tenant <> (select private.current_tenant_id()) then
    raise exception 'location belongs to another tenant' using errcode = '42501';
  end if;

  -- A temperature recorded against a shelf is not data, it is noise that has to be filtered
  -- out of every query for ever. Refused rather than accepted-and-ignored.
  if not exists (
    select 1 from public.storage_locations l
    where l.id = p_location_id
      and l.kind in ('COLD'::private.location_kind, 'FREEZER'::private.location_kind)
  ) then
    raise exception 'readings are only accepted for COLD or FREEZER locations' using errcode = '22023';
  end if;

  -- The verdict, computed once from the range as it stands now.
  v_out := case
    when v_min is null or v_max is null then null
    when p_temp_c < v_min then v_min - p_temp_c
    when p_temp_c > v_max then p_temp_c - v_max
    else 0
  end;

  insert into public.cold_chain_readings (
    tenant_id, location_id, temp_c, range_min_c, range_max_c,
    is_excursion, excursion_c, source, read_at, recorded_by, note
  )
  values (
    v_tenant, p_location_id, p_temp_c, v_min, v_max,
    -- CASE, not `v_out is not null and v_out > 0`.
    --
    -- That looks equivalent and is not. Under SQL three-valued logic, `false AND null` is
    -- **false**, not null -- so an unrated fridge, whose v_out is null, was being recorded
    -- as is_excursion = false. Which is precisely the failure this column exists to prevent:
    -- a location nobody ever specified a range for was being stamped as having passed one,
    -- and any query filtering on is_excursion would treat it as compliant.
    --
    -- CASE short-circuits: the null case is returned without ever comparing it.
    case when v_out is null then null
         when v_out > 0 then true
         else false
    end,
    v_out,
    p_source, v_when, auth.uid(), p_note
  )
  returning id into v_id;

  return v_id;
end
$$;


--
-- Name: FUNCTION record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text) IS 'Record a temperature for a COLD or FREEZER location and compute its excursion verdict once, from the range as it stands. A location with no declared range records a NULL verdict rather than a passing one. Enforces its own role gate because SECURITY DEFINER bypasses the table policies that would otherwise do it.';


--
-- Name: reject_requisition(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.reject_requisition(p_requisition_id uuid, p_note text) RETURNS public.requisitions
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_row public.requisitions;
begin
  -- Note: p_note is required. A rejection with no reason sends the requester
  -- back with nothing to act on, and the note is the only part of a rejection
  -- anybody reads.
  if p_note is null or btrim(p_note) = '' then
    raise exception 'a rejection needs a reason' using errcode = '22023';
  end if;

  update public.requisitions r
  set status       = 'REJECTED',
      decided_by   = (select auth.uid()),
      decided_at   = now(),
      decision_note = p_note,
      updated_at   = now()
  where r.id = p_requisition_id
    and r.tenant_id = (select private.current_tenant_id())
    and r.status = 'SUBMITTED'
    and r.requested_by is distinct from (select auth.uid())
    and (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER'))
  returning * into v_row;

  if not found then
    raise exception 'no SUBMITTED requisition % in this tenant that you may reject', p_requisition_id
      using errcode = 'P0002';
  end if;

  return v_row;
end
$$;


--
-- Name: FUNCTION reject_requisition(p_requisition_id uuid, p_note text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.reject_requisition(p_requisition_id uuid, p_note text) IS 'Reject a SUBMITTED requisition with a mandatory reason. The requester cannot reject their own request.';


--
-- Name: release_batch(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.release_batch(p_batch_id uuid, p_reason text DEFAULT NULL::text) RETURNS public.batches
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform private.require_inventory_write('release_batch');
  return private.transition_batch(p_batch_id, 'RELEASED', p_reason);
end;
$$;


--
-- Name: release_requisition(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.release_requisition(p_requisition_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: FUNCTION release_requisition(p_requisition_id uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.release_requisition(p_requisition_id uuid) IS 'Return the reservation to the exact balances that hold it. Refuses once stock has been handed over: that is a return, not a release. Idempotent, because the allocation rows it acts on are deleted as it releases them.';


--
-- Name: remove_requisition_line(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.remove_requisition_line(p_line_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
begin
  delete from public.requisition_lines l
  using public.requisitions r
  where l.id = p_line_id
    and l.tenant_id = v_tenant
    and r.id = l.requisition_id
    and r.status = 'DRAFT'
    and r.requested_by = (select auth.uid());

  if not found then
    -- A line on a non-draft, or on somebody else's draft, is refused rather than
    -- silently ignored: a requester who cannot delete a line needs to know.
    raise exception 'no editable line % in this tenant', p_line_id using errcode = 'P0002';
  end if;
end
$$;


--
-- Name: reorder_needs(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.reorder_needs(p_facility_id uuid DEFAULT NULL::uuid) RETURNS TABLE(product_id uuid, sku text, name_en text, name_ar text, facility_id uuid, qty_on_hand numeric, qty_reserved numeric, qty_available numeric, min_qty numeric, max_qty numeric, suggested_qty numeric, lead_time_days integer, days_of_cover numeric)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  with balances as (
    select
      b.product_id,
      coalesce(sum(b.qty_on_hand), 0)  as qty_on_hand,
      coalesce(sum(b.qty_reserved), 0) as qty_reserved
    from public.stock_balances b
    where b.tenant_id = (select private.current_tenant_id())
      and (p_facility_id is null or exists (
        select 1 from public.storage_locations l
        where l.id = b.location_id and l.facility_id = p_facility_id
      ))
    group by b.product_id
  ),
  -- Movement out, over 90 days, per product. Signed by movement type, so negating gives a
  -- positive consumption rate.
  burn as (
    select
      l.product_id,
      greatest(-sum(l.qty_delta), 0) / 90.0 as avg_daily_qty
    from public.stock_ledger l
    where l.tenant_id = (select private.current_tenant_id())
      and l.qty_delta < 0
      and l.created_at >= now() - interval '90 days'
    group by l.product_id
  )
  select
    p.id,
    p.sku,
    p.name_en,
    p.name_ar,
    pol.facility_id,
    coalesce(b.qty_on_hand, 0),
    coalesce(b.qty_reserved, 0),
    coalesce(b.qty_on_hand, 0) - coalesce(b.qty_reserved, 0),
    pol.min_qty,
    pol.max_qty,
    -- Order up to max, from what is actually available. `greatest` because a negative
    -- suggestion would render as a refund.
    greatest(pol.max_qty - (coalesce(b.qty_on_hand, 0) - coalesce(b.qty_reserved, 0)), 0),
    pol.lead_time_days,
    case
      when coalesce(burn.avg_daily_qty, 0) <= 0 then null
      else round(
        (coalesce(b.qty_on_hand, 0) - coalesce(b.qty_reserved, 0)) / burn.avg_daily_qty
      )
    end
  from public.reorder_policies pol
  join public.products p on p.id = pol.product_id
  left join balances b on b.product_id = pol.product_id
  left join burn on burn.product_id = pol.product_id
  where pol.tenant_id = (select private.current_tenant_id())
    and pol.is_active
    and (p_facility_id is null or pol.facility_id = p_facility_id)
    -- Only products at or below their reorder point. The policy is the filter, which is
    -- the entire reason this is not just the old global-threshold query again.
    and coalesce(b.qty_on_hand, 0) - coalesce(b.qty_reserved, 0) <= pol.min_qty
  order by
    -- Most urgent first: the ratio of how far below the reorder point a product is,
    -- normalised by how big that reorder point is. A product at zero against a min of 10
    -- is not more urgent than one at zero against a min of 500 just because the absolute
    -- gap is larger.
    (pol.min_qty - (coalesce(b.qty_on_hand, 0) - coalesce(b.qty_reserved, 0)))
      / greatest(pol.min_qty, 1) desc,
    p.sku
$$;


--
-- Name: FUNCTION reorder_needs(p_facility_id uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.reorder_needs(p_facility_id uuid) IS 'Active reorder policies whose available stock has fallen to or below the reorder point, with the quantity needed to order up to the maximum. Available subtracts stock already reserved by an allocation.';


--
-- Name: report_position(uuid, numeric, numeric, timestamp with time zone); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS timestamp with time zone
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_caller    uuid := auth.uid();
  v_tenant    uuid;
  v_driver    uuid;
  v_status    private.trip_status;
  v_when      timestamptz;
begin
  if v_caller is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;

  select t.tenant_id, t.driver_id, t.status
    into v_tenant, v_driver, v_status
    from public.trips t
   where t.id = p_trip_id;

  if v_tenant is null then
    raise exception 'no such trip' using errcode = 'P0002';
  end if;

  -- The caller's own tenant, from the profile, not from the trip. Comparing the two is
  -- what makes a cross-tenant read-and-write impossible: a driver who guesses another
  -- tenant's trip id is refused here rather than writing into somebody else's run.
  if v_tenant <> private.current_tenant_id() then
    raise exception 'trip belongs to another tenant' using errcode = '42501';
  end if;

  if v_driver is distinct from v_caller then
    raise exception 'only the driver on this run may report its position' using errcode = '42501';
  end if;

  -- Only while the van is actually out. A finished run has no live position: letting one
  -- be written would leave a marker parked at the last pharmacy for ever, which reads as
  -- a vehicle that never got home.
  --
  -- IN_TRANSIT, not IN_PROGRESS -- that was the first guess and private.trip_status has no
  -- such value, so the function would have raised on every legitimate call rather than on
  -- the bad ones. The enum is PLANNED, DISPATCHED, IN_TRANSIT, COMPLETED, CANCELLED.
  if v_status <> 'IN_TRANSIT' then
    raise exception 'run is not in transit' using errcode = '22023';
  end if;

  if p_latitude is null or p_latitude < -90 or p_latitude > 90 then
    raise exception 'latitude out of range' using errcode = '22023';
  end if;
  if p_longitude is null or p_longitude < -180 or p_longitude > 180 then
    raise exception 'longitude out of range' using errcode = '22023';
  end if;

  -- Accepted as given, within a generous window. A device clock can be wrong, and a
  -- position stamped in the future would sort as the newest forever and freeze the marker
  -- at that point. An old timestamp is not clamped, because that is the honest reading:
  -- the driver really was last seen then, and the age is the information.
  v_when := coalesce(p_recorded_at, now());
  if v_when > now() + interval '5 minutes' then
    raise exception 'recorded_at is in the future' using errcode = '22023';
  end if;

  insert into public.live_positions as lp (tenant_id, trip_id, latitude, longitude, recorded_at)
  values (v_tenant, p_trip_id, p_latitude, p_longitude, v_when)
  on conflict (trip_id) do update
    set latitude    = excluded.latitude,
        longitude   = excluded.longitude,
        recorded_at = excluded.recorded_at,
        updated_at  = now()
    -- Guard against a late-arriving queued report overwriting a newer one. The offline
    -- queue can flush out of order when a driver drives back into signal, and without
    -- this the marker jumps backwards to where the van used to be.
    where excluded.recorded_at >= lp.recorded_at;

  return v_when;
end;
$$;


--
-- Name: FUNCTION report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone) IS 'Record the driver''s current position for a run in progress. One row per trip; an out-of-order replay does not overwrite a newer fix.';


--
-- Name: reset_demo_run(); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.reset_demo_run() RETURNS TABLE(stops_reset integer, proofs_removed integer, positions_cleared integer)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  -- Unchanged from 0056: a constant, never an argument.
  v_tenant    constant uuid := '11111111-0000-4000-8000-000000000001';
  v_trip      uuid;
  v_stops     integer;
  v_proofs    integer;
  v_positions integer;
  v_role      private.app_role;
begin
  -- `private.current_role()`, not `current_app_role()`: the first version of this
  -- migration named a function that does not exist, and the failure was a runtime
  -- `42883` from the database rather than anything the linter or the type checker
  -- could see, because a plpgsql body is not resolved when it is created.
  --
  -- service_role has no row in profiles, so current_role() is null there. A null role
  -- is the service role; anything else has to clear the gate.
  v_role := private.current_role();

  if v_role is not null
     and not (select private.has_role('WAREHOUSE_MANAGER', 'TENANT_ADMIN')) then
    raise exception 'only a warehouse manager may reset the demo run' using errcode = '42501';
  end if;

  select t.id into v_trip
  from public.trips t
  where t.tenant_id = v_tenant and t.notes = 'Morning run'
  order by t.run_date desc
  limit 1;

  if v_trip is null then
    raise exception 'no demo run in the demo tenant' using errcode = 'P0002';
  end if;

  -- Proofs first: delivery_stops carries a check that a closed stop has a close time,
  -- so clearing the stop's timestamps while its evidence still exists would fail.
  with removed as (
    delete from public.proofs_of_delivery p
    using public.delivery_stops s
    where p.stop_id = s.id and s.trip_id = v_trip
    returning 1
  )
  select count(*) into v_proofs from removed;

  -- The vehicle position, gone rather than refreshed. See the header: a re-arm that
  -- leaves the last run's fix in place draws it as current, because the trip is about to
  -- be put back into the one status the map draws a vehicle for.
  with cleared as (
    delete from public.live_positions lp
    where lp.trip_id = v_trip
    returning 1
  )
  select count(*) into v_positions from cleared;

  update public.delivery_stops s
  set status = case when s.sequence = 1 then 'ARRIVED'::private.stop_status else 'PENDING'::private.stop_status end,
      arrived_at = case when s.sequence = 1 then now() else null end,
      delivered_at = null,
      closed_at = null,
      failure_reason = null,
      -- The position the seed recorded, so the map has something to plot on the first
      -- stop. Without it the driver screen shows its empty state and the map
      -- demonstrates nothing.
      --
      -- This is the *stop's* location -- where the van was when it got there -- and is a
      -- different thing from live_positions, which is where the van is now. Overwriting
      -- the stop to 30.0444 and leaving a live row somewhere else would show the two
      -- disagreeing on the same map.
      latitude = case when s.sequence = 1 then 30.0444 else null end,
      longitude = case when s.sequence = 1 then 31.2357 else null end,
      updated_at = now()
  where s.trip_id = v_trip;

  get diagnostics v_stops = row_count;

  -- Re-dated, which is the reason the original migration exists: "today" stopped being
  -- today the moment the seed was written, and every "on the road today" surface since
  -- then has been reporting an empty day that looked like a bug rather than a stale
  -- fixture.
  update public.trips t
  set status = 'IN_TRANSIT'::private.trip_status,
      run_date = current_date,
      ended_at = null,
      updated_at = now()
  where t.id = v_trip;

  return query select v_stops, v_proofs, v_positions;
end
$$;


--
-- Name: FUNCTION reset_demo_run(); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.reset_demo_run() IS 'Reset the demo run in the constant demo tenant: stops back to their seeded statuses, proofs and live vehicle position deleted, trip re-dated to today and IN_TRANSIT. Scoped to one trip found by a constant tenant and note; no argument widens it.';


--
-- Name: resolve_alert(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.resolve_alert(p_alert_id uuid, p_note text DEFAULT NULL::text) RETURNS public.alert_events
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.alert_events;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may resolve an alert' using errcode = '42501';
  end if;

  update public.alert_events a
     set status = 'RESOLVED',
         resolved_at = now(),
         resolved_by = (select auth.uid()),
         -- Acknowledging and resolving in one step is normal: the person who finds the
         -- cause usually fixes it immediately. Recording who looked is still correct,
         -- so it is filled in rather than left null.
         acknowledged_by = coalesce(a.acknowledged_by, (select auth.uid())),
         acknowledged_at = coalesce(a.acknowledged_at, now()),
         data = case when p_note is null or btrim(p_note) = ''
                     then a.data
                     else a.data || jsonb_build_object('note', btrim(p_note)) end,
         updated_at = now()
   where a.id = p_alert_id
     and a.tenant_id = v_tenant
     and a.status in ('OPEN', 'ACK', 'SNOOZED')
  returning * into v_row;

  if v_row.id is null then
    raise exception 'no open or acknowledged alert with that id' using errcode = 'P0002';
  end if;

  return v_row;
end
$$;


--
-- Name: FUNCTION resolve_alert(p_alert_id uuid, p_note text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.resolve_alert(p_alert_id uuid, p_note text) IS 'Resolve an open or acknowledged alert. Frees the partial unique index so the same problem can raise a fresh alert if it recurs.';


--
-- Name: delivery_returns; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.delivery_returns (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    stop_id uuid NOT NULL,
    qty bigint NOT NULL,
    reason text NOT NULL,
    recorded_by uuid,
    returned_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT delivery_returns_qty_check CHECK ((qty > 0)),
    CONSTRAINT delivery_returns_reason_check CHECK ((btrim(reason) <> ''::text))
);


--
-- Name: TABLE delivery_returns; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.delivery_returns IS 'Physical stock returned to the warehouse after a failed delivery. Separate from the stop, whose FAILED status and reason remain intact.';


--
-- Name: return_stop(uuid, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.return_stop(p_stop_id uuid, p_reason text) RETURNS public.delivery_returns
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: FUNCTION return_stop(p_stop_id uuid, p_reason text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.return_stop(p_stop_id uuid, p_reason text) IS 'Record the physical return of the undelivered stock from a failed stop: transit back to its warehouse location, with a reason and the actor. Repeat-safe through the unique return per stop.';


--
-- Name: run_alert_scan(); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.run_alert_scan() RETURNS TABLE(raised integer, skipped integer)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_thresholds record;
  v_raised integer := 0;
  v_skipped integer := 0;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  -- Warehouse work, not an analyst's: raising alerts changes what people are expected
  -- to go and do. A read-only role can see them and not create them.
  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may run the alert scan' using errcode = '42501';
  end if;

  select * into v_thresholds from private.alert_thresholds();

  -- ON CONFLICT is what makes this idempotent, and it is a *partial* unique index, so
  -- it only fires while the existing alert is OPEN. An alert that was resolved and
  -- whose problem has recurred is inserted again, which is the behaviour a warehouse
  -- manager expects: the problem is new, and the old row is the history.
  --
  -- `last_seen_at` and `occurrences` are bumped on the existing row instead, so "this
  -- has been happening since Tuesday" is answerable from the row itself.
  with candidates as (
    -- Expired: expiry_date is today or earlier, on a batch still holding stock.
    select 'EXPIRED'::private.alert_type as type,
           'INFO'::private.alert_severity as severity,
           'batch'::text as entity_type,
           b.id::text as entity_id,
           format('Batch %s expired on %s', b.lot_number, b.expiry_date) as message,
           jsonb_build_object('lot_number', b.lot_number, 'expiry_date', b.expiry_date) as data
      from public.batches b
     where b.tenant_id = v_tenant
       and b.deleted_at is null
       and b.status = 'RELEASED'
       and b.expiry_date <= current_date
       and exists (select 1 from public.stock_balances sb
                    where sb.tenant_id = b.tenant_id and sb.batch_id = b.id and sb.qty_on_hand > 0)

    union all
    -- Near expiry: inside the window, still holding stock. Severity is scaled by how
    -- close it is, because "expires in 89 days" and "expires tomorrow" cannot both be
    -- WARN and a warehouse manager cannot triage on a single severity.
    select 'NEAR_EXPIRY'::private.alert_type,
           case
             when b.expiry_date <= current_date + 30 then 'CRITICAL'::private.alert_severity
             when b.expiry_date <= current_date + 60 then 'WARN'::private.alert_severity
             else 'INFO'::private.alert_severity
           end,
           'batch'::text,
           b.id::text,
           format('Batch %s expires on %s', b.lot_number, b.expiry_date),
           jsonb_build_object(
             'lot_number', b.lot_number,
             'expiry_date', b.expiry_date,
             'days_remaining', (b.expiry_date - current_date))
      from public.batches b
     where b.tenant_id = v_tenant
       and b.deleted_at is null
       and b.status = 'RELEASED'
       and b.expiry_date > current_date
       and b.expiry_date <= current_date + v_thresholds.near_expiry_days
       and exists (select 1 from public.stock_balances sb
                    where sb.tenant_id = b.tenant_id and sb.batch_id = b.id and sb.qty_on_hand > 0)

    union all
    -- Low stock, measured in days of cover rather than a fixed count.
    --
    -- A reorder point in units is a guess unless you know the product's velocity, and
    -- two products on the same shelf can differ by a factor of fifty. So the threshold
    -- is days of cover against what the product has actually issued in the last 30
    -- days, and `low_stock_days` is the distributor's answer to "how long can I be
    -- short".
    --
    -- A product with no ISSUE history raises nothing. That is deliberate and it is the
    -- difference between a useful alert and noise: a catalogue of two hundred products
    -- with a shelf each is not two hundred low-stock alerts, it is a warehouse that has
    -- never been bought from, and an alert centre nobody reads is the same as none.
    select 'LOW_STOCK'::private.alert_type,
           'WARN'::private.alert_severity,
           'product'::text,
           p.id::text,
           format('%s: %s units on hand, about %s days of cover',
                  p.name_en, v.qty_on_hand,
                  round(v.qty_on_hand / greatest(v.avg_daily_qty, 0.01))::integer),
           jsonb_build_object(
             'sku', p.sku,
             'qty_on_hand', v.qty_on_hand,
             'avg_daily_qty', round(v.avg_daily_qty, 2),
             'days_of_cover', round(v.qty_on_hand / greatest(v.avg_daily_qty, 0.01))::integer,
             'threshold_days', v_thresholds.low_stock_days)
      from public.products p
      join lateral (
        select
          coalesce(on_hand.qty_on_hand, 0) as qty_on_hand,
          -- Movement *out* of the warehouse, over the last 30 days. `qty_delta` is
          -- signed by movement type, so an ISSUE is negative and the negation makes it
          -- a positive rate.
          case
            when issued.units > 0 then issued.units / 30.0
            else 0
          end as avg_daily_qty
        from (
          select coalesce(sum(qty_on_hand), 0)::bigint as qty_on_hand
            from public.stock_balances sb
           where sb.tenant_id = p.tenant_id and sb.product_id = p.id
        ) on_hand
        cross join lateral (
          select coalesce(sum(-l.qty_delta), 0)::bigint as units
            from public.stock_ledger l
           where l.tenant_id = p.tenant_id
             and l.product_id = p.id
             and l.txn_type = 'ISSUE'
             and l.occurred_at >= now() - interval '30 days'
        ) issued
      ) v on true
     where p.tenant_id = v_tenant
       and p.is_active
       -- Only products that actually carry stock, and only those with a movement
       -- history to divide by.
       and v.qty_on_hand > 0
       and v.avg_daily_qty > 0
       and (v.qty_on_hand / v.avg_daily_qty) <= v_thresholds.low_stock_days
  ),
  inserted as (
    insert into public.alert_events as a
      (tenant_id, type, severity, entity_type, entity_id, message, data)
    select v_tenant, c.type, c.severity, c.entity_type, c.entity_id, c.message, c.data
      from candidates c
    on conflict (tenant_id, type, entity_type, coalesce(entity_id, '')) where status = 'OPEN'
    do update
      set last_seen_at = now(),
          occurrences = a.occurrences + 1,
          severity = excluded.severity,
          -- The message carries today's numbers, so it is refreshed; `first_seen_at` is
          -- deliberately untouched, which is what makes "how long has this been
          -- happening" answerable.
          message = excluded.message,
          data = excluded.data,
          updated_at = now()
    returning (xmax = 0) as was_inserted
  )
  select count(*) filter (where was_inserted),
         count(*) filter (where not was_inserted)
    into v_raised, v_skipped
    from inserted;

  return query select v_raised, v_skipped;
end
$$;


--
-- Name: FUNCTION run_alert_scan(); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.run_alert_scan() IS 'Raise LOW_STOCK, NEAR_EXPIRY and EXPIRED alerts for the current tenant. Idempotent per (type, entity) while the alert is OPEN: re-running bumps last_seen_at and occurrences rather than creating a duplicate, and a resolved alert whose problem has recurred is raised again.';


--
-- Name: run_alert_scan_for_tenant(); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.run_alert_scan_for_tenant() RETURNS TABLE(raised integer, skipped integer)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  -- A constant, never an argument: the reason is in the header.
  c_tenant constant uuid := '11111111-0000-4000-8000-000000000001';

  v_role   private.app_role;
  v_raised integer := 0;
  v_skipped integer := 0;
  v_result record;
begin
  -- service_role has no row in profiles, so private.current_role() is null there.
  -- A null role is the service role; anything else has to clear the gate. Same
  -- reading of the same signal as api.reset_demo_run.
  v_role := private.current_role();
  if v_role is not null
     and not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may run the alert scan'
      using errcode = '42501';
  end if;

  -- The body of api.run_alert_scan(), minus the tenant lookup it cannot make
  -- without a session. Rather than duplicate the scan, impersonate just enough
  -- of the tenant for the existing function to resolve, and delegate: there is
  -- one implementation of "what counts as a low-stock alert", and it is the one
  -- that is tested.
  --
  -- The claim below is scoped to this transaction and to this tenant.
  perform set_config('request.jwt.claims', json_build_object(
    'sub', (
      select p.id::text from public.profiles p
      where p.tenant_id = c_tenant and p.is_active
      order by (p.role = 'TENANT_ADMIN') desc nulls last, p.created_at
      limit 1
    ),
    -- aal2 so the MFA restrictive policies (20260101000074) do not block the
    -- job's own writes. This is a machine, not a session that skipped a factor.
    'aal', 'aal2',
    'role', 'authenticated'
  )::text, true);

  select * into v_result from api.run_alert_scan();
  v_raised := coalesce(v_result.raised, 0);
  v_skipped := coalesce(v_result.skipped, 0);

  -- Leave no impersonation behind for a later statement in the same session.
  perform set_config('request.jwt.claims', '{}', true);

  raised := v_raised;
  skipped := v_skipped;
  return next;
end;
$$;


--
-- Name: FUNCTION run_alert_scan_for_tenant(); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.run_alert_scan_for_tenant() IS 'Nightly alert scan for one hard-coded tenant, for a scheduler that has no user session. Delegates to api.run_alert_scan() so the scan itself has a single implementation. Single-tenant by construction: see the migration header before adding another.';


--
-- Name: search_products(text, text, integer, integer); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.search_products(p_query text DEFAULT NULL::text, p_expiry_band text DEFAULT NULL::text, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0) RETURNS TABLE(total_count bigint, id uuid, sku text, name_en text, name_ar text, generic_name_en text, generic_name_ar text, brand text, form private.product_form, strength text, pack_size integer, uom private.stock_unit, atc_code text, gtin text, requires_prescription boolean, is_cold_chain boolean, is_active boolean, qty_on_hand bigint, qty_available bigint, earliest_expiry date)
    LANGUAGE plpgsql STABLE
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := api.current_tenant_id();
  v_query  text := nullif(btrim(coalesce(p_query, '')), '');
  -- Capped because a client asking for 100,000 rows is a bug, and an unbounded
  -- query against a large catalogue is a denial of service with extra steps.
  v_limit  integer := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
begin
  if v_tenant is null then
    return;
  end if;

  return query
  with matched as (
    select
      p.id, p.sku, p.name_en, p.name_ar,
      p.generic_name_en, p.generic_name_ar, p.brand, p.form, p.strength,
      p.pack_size, p.uom, p.atc_code, p.gtin,
      p.requires_prescription, p.is_cold_chain, p.is_active,
      coalesce(inv.qty_on_hand, 0)   as qty_on_hand,
      coalesce(inv.qty_available, 0) as qty_available,
      inv.earliest_expiry
    from public.products p
    left join public.v_product_stock_total inv
      on  inv.tenant_id  = p.tenant_id
      and inv.product_id = p.id
    where p.tenant_id = v_tenant
      and (
        v_query is null
        or p.name_en         ilike '%' || v_query || '%'
        or p.name_ar         ilike '%' || v_query || '%'
        or p.generic_name_en ilike '%' || v_query || '%'
        or p.generic_name_ar ilike '%' || v_query || '%'
        or coalesce(p.brand, '') ilike '%' || v_query || '%'
        or p.sku            ilike '%' || v_query || '%'
        or coalesce(p.atc_code, '') ilike '%' || v_query || '%'
        or coalesce(p.gtin, '')   ilike '%' || v_query || '%'
      )
      -- The expiry filter is applied against the product's earliest expiring
      -- batch, which is what a buyer means by "show me short-dated stock".
      and (
        p_expiry_band is null
        or (
          case
            when inv.days_to_earliest_expiry is null then 'NONE'
            when inv.days_to_earliest_expiry <  0  then 'EXPIRED'
            when inv.days_to_earliest_expiry <= 30 then 'CRITICAL'
            when inv.days_to_earliest_expiry <= 90 then 'WARNING'
            else 'OK'
          end
        ) = p_expiry_band
      )
  )
  select
    count(*) over () as total_count,
    m.id, m.sku, m.name_en, m.name_ar,
    m.generic_name_en, m.generic_name_ar, m.brand, m.form, m.strength,
    m.pack_size, m.uom, m.atc_code, m.gtin,
    m.requires_prescription, m.is_cold_chain, m.is_active,
    m.qty_on_hand, m.qty_available, m.earliest_expiry
  from matched m
  -- Deterministic ordering, because pagination without a total order returns the
  -- same row on two different pages.
  order by lower(m.name_en), m.sku
  limit v_limit
  offset v_offset;
end;
$$;


--
-- Name: FUNCTION search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer) IS 'Bilingual catalogue search with server-side pagination. Returns the total count in the same row set so a pager does not need a second round trip. Ordering is deterministic because LIMIT/OFFSET without a total order repeats and skips rows across pages.';


--
-- Name: set_product_active(uuid, boolean); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.set_product_active(p_id uuid, p_active boolean) RETURNS public.products
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_row public.products;
begin
  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may change a product''s status'
      using errcode = '42501';
  end if;

  update public.products p
  set is_active = p_active, updated_at = now()
  where p.id = p_id and p.tenant_id = (select private.current_tenant_id())
  returning * into v_row;

  if not found then
    raise exception 'no product % in this tenant', p_id using errcode = 'P0002';
  end if;

  return v_row;
end
$$;


--
-- Name: snapshot_stock(date, uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.snapshot_stock(p_snapshot_on date DEFAULT NULL::date, p_facility_id uuid DEFAULT NULL::uuid) RETURNS TABLE(snapshot_on date, products_written integer, total_value_minor bigint, at_risk_value_minor bigint)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_day   date := coalesce(p_snapshot_on, (now() at time zone 'Africa/Cairo')::date);
  v_roles integer;
  v_value bigint;
  v_risk  bigint;
begin
  -- Same reasoning as api.reset_demo_run: service_role has no profile so its role is null
  -- and null means "the service role"; anything else has to clear the gate.
  if (select private.current_role()) is not null
     and not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may snapshot stock' using errcode = '42501';
  end if;

  -- Not today, unless asked. A snapshot of a day still in progress is wrong in a way that
  -- looks right: the movement that lands at 4pm is missing, and the chart shows a dip that
  -- did not happen. Backfilling is allowed because that is the point -- correcting a closed
  -- day is a legitimate operation, and pretending it is impossible would just mean people
  -- cannot fix anything.
  if v_day > (now() at time zone 'Africa/Cairo')::date then
    raise exception 'cannot snapshot a future day' using errcode = '22023';
  end if;

  -- One plain INSERT, then one aggregate. No CTE.
  --
  -- An earlier version put the insert in a data-modifying CTE and took the function's own
  -- figures from a second pass. That is defensible in plain SQL and was awkward in PL/pgSQL
  -- -- a bare WITH followed by SELECT ... INTO parses as a syntax error, which is the kind
  -- of thing that costs an afternoon. The subquery below gives the same grouping without
  -- the statement-level complication.
  --
  -- The join is on batch_id and nothing else. An earlier version aggregated balances by
  -- product first and then joined batches on product_id to recover a cost, which is wrong
  -- twice: it discards which lot a quantity belongs to and then re-joins on the one key
  -- that cannot recover it, so every batch multiplies every balance row of that product.
  -- stock_balances is already keyed by (location, product, batch), so the batch is one join
  -- away and grouping at the end is what produces the snapshot grain.
  insert into public.stock_daily_snapshots (
    tenant_id, product_id, facility_id, snapshot_on,
    qty_on_hand, qty_reserved, value_minor, expiry_risk_minor, at_risk_batches
  )
  select
    (select private.current_tenant_id()),
    v.product_id,
    v.facility_id,
    v_day,
    v.qty_on_hand,
    v.qty_reserved,
    v.value_minor,
    v.expiry_risk_minor,
    v.at_risk_batches
  from (
    select
      b.product_id,
      l.facility_id,
      sum(b.qty_on_hand)  as qty_on_hand,
      sum(b.qty_reserved) as qty_reserved,
      -- A product with several lots at different costs is valued at what each lot actually
      -- cost, because that is the only version of this number that reconciles with the
      -- batch it came from. One product-level price would silently redistribute value
      -- between lots and stop agreeing with the batch ledger.
      coalesce(sum(b.qty_on_hand * bat.unit_cost_minor), 0) as value_minor,
      -- Every batch has an expiry date (NOT NULL), so this is always computable and is a
      -- real zero for non-perishable stock rather than unknown.
      coalesce(
        sum(b.qty_on_hand * bat.unit_cost_minor)
          filter (where bat.expiry_date <= current_date + 90),
        0
      ) as expiry_risk_minor,
      count(*) filter (where bat.expiry_date <= current_date + 90) as at_risk_batches
    from public.stock_balances b
    join public.storage_locations l on l.id = b.location_id
    join public.batches bat on bat.id = b.batch_id
    where b.tenant_id = (select private.current_tenant_id())
      and (p_facility_id is null or l.facility_id = p_facility_id)
    group by b.product_id, l.facility_id
  ) v
  -- Conflict target by constraint, not by column names. RETURNS TABLE declares an OUT
  -- parameter called snapshot_on, which is a PL/pgSQL variable in scope for the whole
  -- body, so naming that column here is ambiguous against it. Naming the constraint
  -- sidesteps the shadowing and is stricter besides: it fails loudly if the unique key is
  -- ever renamed or dropped.
  on conflict on constraint stock_daily_snapshots_day_key do update
    set qty_on_hand       = excluded.qty_on_hand,
        qty_reserved      = excluded.qty_reserved,
        value_minor       = excluded.value_minor,
        expiry_risk_minor = excluded.expiry_risk_minor,
        at_risk_batches   = excluded.at_risk_batches;

  -- The figures, from the rows just written. Cheap: one indexed scan of a single day.
  select
    count(*)::integer,
    coalesce(sum(s.value_minor), 0),
    coalesce(sum(s.expiry_risk_minor), 0)
  into v_roles, v_value, v_risk
  from public.stock_daily_snapshots s
  where s.tenant_id = (select private.current_tenant_id())
    and s.snapshot_on = v_day
    and (p_facility_id is null or s.facility_id = p_facility_id);

  return query select v_day, v_roles, v_value, v_risk;
end
$$;


--
-- Name: FUNCTION snapshot_stock(p_snapshot_on date, p_facility_id uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.snapshot_stock(p_snapshot_on date, p_facility_id uuid) IS 'Write or correct the stock position for one day. Idempotent: re-running corrects the day rather than duplicating it. Refuses a future day, since a snapshot of a day still in progress is missing the movements that have not happened yet.';


--
-- Name: start_trip(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.start_trip(p_trip_id uuid) RETURNS public.trips
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: stock_take(uuid, uuid, uuid, bigint, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant    uuid := private.current_tenant_id();
  v_on_hand   bigint;
  v_delta     bigint;
  v_txn_type  private.movement_type;
begin
  perform private.require_inventory_write('stock_take');

  -- A count of less than nothing is not a small mistake, it is a transcription
  -- error, and accepting it would book stock into existence. Refused with its own
  -- code rather than the generic quantity_must_be_positive, because the fix is
  -- different: a negative count means the counted figure was mis-keyed or the
  -- sign convention was misunderstood, not that the caller asked to remove stock.
  if p_counted_qty is null or p_counted_qty < 0 then
    raise exception using errcode = 'P0001',
      message = 'counted_quantity_invalid',
      detail  = json_build_object('counted_qty', p_counted_qty)::text;
  end if;

  -- A variance is never explicable without a reason, in either direction. The
  -- tempting case is a count that comes up SHORT and looks like a miscount, but
  -- that is exactly the case a reason code exists to disambiguate: a miscount
  -- corrected and four cartons genuinely stolen are the same number in the books
  -- and completely different events.
  if p_reason_code is null or btrim(p_reason_code) = '' then
    raise exception using errcode = 'P0001',
      message = 'reason_code_required',
      detail  = json_build_object('action', 'stock_take')::text;
  end if;

  -- Read the current on-hand for exactly this key. coalesce to 0 so a count of a
  -- batch that has never been received is a legitimate COUNT_GAIN rather than a
  -- null-propagation surprise: someone counted 40 cartons of a lot the system
  -- does not know about, and the honest response is to book them and investigate,
  -- not to return null and leave the discrepancy invisible.
  select coalesce(max(sb.qty_on_hand), 0) into v_on_hand
  from public.stock_balances sb
  where sb.tenant_id   = v_tenant
    and sb.location_id = p_location_id
    and sb.product_id  = p_product_id
    and sb.batch_id    = p_batch_id;

  v_delta := p_counted_qty - v_on_hand;

  -- A count that matches the books is the ordinary good outcome of a stocktake,
  -- and most lines on a real count sheet are exactly that. Returning NULL is
  -- therefore a SUCCESS, not an error: the UI reports "matched, no adjustment"
  -- and the ledger stays free of zero-delta noise. Raising zero_quantity_movement
  -- here would punish the common case with an error message, and a counter that
  -- cries wolf on every accurate line stops being read.
  if v_delta = 0 then
    return null;
  end if;

  v_txn_type := case when v_delta > 0 then 'COUNT_GAIN' else 'COUNT_LOSS' end;

  -- COUNT_LOSS cannot drive stock negative, and does not need a separate check:
  -- counted >= 0 and delta = counted - on_hand, so delta >= -on_hand always, and
  -- the balance lands on counted. The arithmetic bounds it; an assertion here
  -- would be restating the subtraction.
  return private.post_stock_movement(
    p_location_id  => p_location_id,
    p_product_id   => p_product_id,
    p_batch_id     => p_batch_id,
    p_qty_delta    => v_delta,
    p_txn_type     => v_txn_type,
    p_reason_code  => p_reason_code,
    p_notes        => coalesce(
      p_notes,
      format(
        'Stocktake: counted %s, system %s, variance %s',
        p_counted_qty, v_on_hand, v_delta
      )
    )
  );
end;
$$;


--
-- Name: FUNCTION stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text) IS 'Records a physical count and posts the variance as COUNT_GAIN or COUNT_LOSS. Takes the absolute COUNTED quantity rather than a delta, because the person counting a shelf knows how many cartons are in front of them and would otherwise have to compute the difference by hand. Returns the new ledger id, or NULL when the count matched the books -- a match is the common case on a real count sheet and is a success, so it books nothing rather than raising.';


--
-- Name: submit_requisition(uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.submit_requisition(p_requisition_id uuid) RETURNS public.requisitions
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_row public.requisitions;
begin
  update public.requisitions r
  set status      = 'SUBMITTED',
      submitted_at = now(),
      updated_at   = now()
  where r.id = p_requisition_id
    and r.tenant_id = (select private.current_tenant_id())
    and r.status = 'DRAFT'
    and r.requested_by = (select auth.uid())
  returning * into v_row;

  if not found then
    raise exception 'no DRAFT requisition % owned by you in this tenant', p_requisition_id
      using errcode = 'P0002';
  end if;

  if not exists (select 1 from public.requisition_lines l where l.requisition_id = v_row.id) then
    raise exception 'a requisition with no lines cannot be submitted'
      using errcode = '22023';
  end if;

  return v_row;
end
$$;


--
-- Name: FUNCTION submit_requisition(p_requisition_id uuid); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.submit_requisition(p_requisition_id uuid) IS 'Move your own DRAFT requisition to SUBMITTED. Refuses an empty request and refuses a request you did not raise.';


--
-- Name: touch(); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.touch() RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO ''
    AS $$ select private.touch_last_seen() $$;


--
-- Name: transfer_stock(uuid, uuid, uuid, uuid, bigint, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text DEFAULT NULL::text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform private.require_inventory_write('transfer_stock');
  return private.move_stock(
    p_from_location => p_from_location,
    p_to_location   => p_to_location,
    p_product_id    => p_product_id,
    p_batch_id      => p_batch_id,
    p_qty           => p_qty,
    p_reason_code   => p_reason_code,
    p_notes         => p_notes
  );
end;
$$;


--
-- Name: FUNCTION transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) IS 'Moves stock between two locations, e.g. ambient to cold store. Recorded as two ledger rows sharing a reference, so the total is conserved and the move is visible as one event.';


--
-- Name: update_location(uuid, text, text, text, text, numeric, numeric); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text DEFAULT NULL::text, p_temp_min_c numeric DEFAULT NULL::numeric, p_temp_max_c numeric DEFAULT NULL::numeric) RETURNS public.storage_locations
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.storage_locations;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may edit a storage location' using errcode = '42501';
  end if;

  if btrim(coalesce(p_code, '')) = '' then
    raise exception 'a storage location needs a code' using errcode = '22023';
  end if;

  update public.storage_locations l
  set code = btrim(p_code),
      name_en = btrim(p_name_en),
      name_ar = btrim(p_name_ar),
      kind = coalesce(nullif(btrim(coalesce(p_kind, '')), ''), 'AMBIENT')::private.location_kind,
      temp_min_c = p_temp_min_c,
      temp_max_c = p_temp_max_c,
      updated_at = now()
  where l.id = p_id and l.tenant_id = v_tenant
  returning * into v_row;

  if not found then
    raise exception 'no storage location % in this tenant', p_id using errcode = 'P0002';
  end if;

  return v_row;
end
$$;


--
-- Name: FUNCTION update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) IS 'Edit a storage location. facility_id is deliberately absent: a location holds stock for one facility, and moving it between facilities is a transfer that has to move the stock with it, not an edit to a label.';


--
-- Name: profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profiles (
    id uuid NOT NULL,
    tenant_id uuid NOT NULL,
    role private.app_role NOT NULL,
    full_name text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    full_name_ar text,
    phone text,
    locale text DEFAULT 'en'::text NOT NULL,
    last_seen_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    notifications jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT profiles_full_name_present CHECK ((length(btrim(full_name)) > 0)),
    CONSTRAINT profiles_locale_valid CHECK ((locale = ANY (ARRAY['en'::text, 'ar'::text]))),
    CONSTRAINT profiles_notifications_shape CHECK (((notifications <@ jsonb_build_object('expiry', true, 'deliveries', true, 'requisitions', true)) AND (jsonb_typeof((notifications -> 'expiry'::text)) = ANY (ARRAY['boolean'::text, 'null'::text])) AND (jsonb_typeof((notifications -> 'deliveries'::text)) = ANY (ARRAY['boolean'::text, 'null'::text])) AND (jsonb_typeof((notifications -> 'requisitions'::text)) = ANY (ARRAY['boolean'::text, 'null'::text]))))
);


--
-- Name: TABLE profiles; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.profiles IS 'Application-side user profile. Keyed to auth.users, no credential material.';


--
-- Name: update_my_notifications(boolean, boolean, boolean); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.update_my_notifications(p_expiry boolean DEFAULT NULL::boolean, p_deliveries boolean DEFAULT NULL::boolean, p_requisitions boolean DEFAULT NULL::boolean) RETURNS public.profiles
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_before  jsonb;
  v_after   public.profiles;
  v_user    uuid := (select auth.uid());
  v_current jsonb;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  select to_jsonb(p) into v_before from public.profiles p where p.id = v_user;
  select coalesce(notifications, '{}'::jsonb) into v_current
    from public.profiles p where p.id = v_user;

  -- Each key is kept unless the caller set it. A null argument means "leave
  -- this one alone", which is what makes a partial update partial rather than
  -- a reset of the other two.
  update public.profiles p
  set notifications = jsonb_build_object(
        'expiry',       coalesce(p_expiry,       (v_current ->> 'expiry')::boolean,       true),
        'deliveries',   coalesce(p_deliveries,   (v_current ->> 'deliveries')::boolean,   true),
        'requisitions', coalesce(p_requisitions, (v_current ->> 'requisitions')::boolean, true)
      )
  where p.id = v_user
  returning * into v_after;

  perform private.write_audit(
    'profile.notifications_updated', 'profile', v_user::text, v_before, to_jsonb(v_after)
  );

  return v_after;
end;
$$;


--
-- Name: update_my_profile(text, text, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.update_my_profile(p_full_name text DEFAULT NULL::text, p_full_name_ar text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_locale text DEFAULT NULL::text) RETURNS public.profiles
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_before jsonb;
  v_after  public.profiles;
  v_user   uuid := (select auth.uid());
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  select to_jsonb(p) into v_before from public.profiles p where p.id = v_user;

  update public.profiles p
  set full_name    = coalesce(p_full_name,    p.full_name),
      full_name_ar = coalesce(p_full_name_ar, p.full_name_ar),
      phone        = coalesce(p_phone,        p.phone),
      locale       = coalesce(p_locale,       p.locale)
  where p.id = v_user
  returning * into v_after;

  perform private.write_audit(
    'profile.updated', 'profile', v_user::text, v_before, to_jsonb(v_after)
  );

  return v_after;
end;
$$;


--
-- Name: update_product(uuid, text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, boolean, bigint, uuid); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text DEFAULT NULL::text, p_generic_name_ar text DEFAULT NULL::text, p_brand text DEFAULT NULL::text, p_form text DEFAULT NULL::text, p_strength text DEFAULT NULL::text, p_strength_unit text DEFAULT NULL::text, p_pack_size integer DEFAULT NULL::integer, p_uom text DEFAULT NULL::text, p_atc_code text DEFAULT NULL::text, p_gtin text DEFAULT NULL::text, p_eda_reg_no text DEFAULT NULL::text, p_requires_prescription boolean DEFAULT false, p_is_controlled boolean DEFAULT false, p_is_cold_chain boolean DEFAULT false, p_shelf_life_months integer DEFAULT NULL::integer, p_is_active boolean DEFAULT NULL::boolean, p_sell_price_minor bigint DEFAULT NULL::bigint, p_dosage_form_id uuid DEFAULT NULL::uuid) RETURNS public.products
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := (select private.current_tenant_id());
  v_row    public.products;
begin
  if v_tenant is null then
    raise exception 'no tenant for the current session' using errcode = '42501';
  end if;

  if not (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER')) then
    raise exception 'only a warehouse manager may edit a product' using errcode = '42501';
  end if;

  if p_dosage_form_id is not null and not exists (
    select 1 from public.dosage_forms d
    where d.id = p_dosage_form_id
      and d.tenant_id = v_tenant
      and (
        d.is_active
        or exists (
          select 1 from public.products p
          where p.id = p_id and p.tenant_id = v_tenant and p.dosage_form_id = d.id
        )
      )
  ) then
    raise exception 'dosage form % is not an active form for this tenant', p_dosage_form_id
      using errcode = '22023';
  end if;

  update public.products p
  set sku = btrim(p_sku),
      name_en = btrim(p_name_en),
      name_ar = btrim(p_name_ar),
      generic_name_en = nullif(btrim(coalesce(p_generic_name_en, '')), ''),
      generic_name_ar = nullif(btrim(coalesce(p_generic_name_ar, '')), ''),
      brand = nullif(btrim(coalesce(p_brand, '')), ''),
      form = coalesce(nullif(btrim(coalesce(p_form, '')), ''), 'UNSPECIFIED')::private.product_form,
      strength = nullif(btrim(coalesce(p_strength, '')), ''),
      strength_unit = nullif(btrim(coalesce(p_strength_unit, '')), '')::private.strength_unit,
      pack_size = coalesce(p_pack_size, 1),
      uom = coalesce(nullif(btrim(coalesce(p_uom, '')), ''), 'BOX')::private.stock_unit,
      atc_code = nullif(upper(btrim(coalesce(p_atc_code, ''))), ''),
      gtin = nullif(btrim(coalesce(p_gtin, '')), ''),
      eda_reg_no = nullif(btrim(coalesce(p_eda_reg_no, '')), ''),
      requires_prescription = coalesce(p_requires_prescription, false),
      is_controlled = coalesce(p_is_controlled, false),
      is_cold_chain = coalesce(p_is_cold_chain, false),
      shelf_life_months = coalesce(p_shelf_life_months, 1),
      is_active = coalesce(p_is_active, p.is_active),
      -- Full replace, like every other argument: omitting the form clears it.
      dosage_form_id = p_dosage_form_id,
      -- null means leave it alone, so a caller that is editing a name does not
      -- silently reset the price to the column default of zero -- which would look
      -- like a margin collapse on a screen that reports margins.
      sell_price_minor = coalesce(p_sell_price_minor, p.sell_price_minor),
      updated_at = now()
  where p.id = p_id and p.tenant_id = v_tenant
  returning * into v_row;

  if not found then
    raise exception 'no product % in this tenant', p_id using errcode = 'P0002';
  end if;

  return v_row;
end
$$;


--
-- Name: tenants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    slug text NOT NULL,
    name_en text NOT NULL,
    name_ar text,
    country_code character(2) DEFAULT 'EG'::bpchar NOT NULL,
    currency_code character(3) DEFAULT 'EGP'::bpchar NOT NULL,
    vat_rate numeric(5,2) DEFAULT 0 NOT NULL,
    timezone text DEFAULT 'Africa/Cairo'::text NOT NULL,
    locale_default text DEFAULT 'en'::text NOT NULL,
    min_shelf_life_pct numeric(5,2) DEFAULT 25 NOT NULL,
    settings jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT tenants_locale_default_check CHECK ((locale_default = ANY (ARRAY['en'::text, 'ar'::text]))),
    CONSTRAINT tenants_min_shelf_life_pct_check CHECK (((min_shelf_life_pct >= (0)::numeric) AND (min_shelf_life_pct <= (100)::numeric))),
    CONSTRAINT tenants_name_en_check CHECK ((length(btrim(name_en)) > 0)),
    CONSTRAINT tenants_slug_check CHECK ((slug ~ '^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]$'::text)),
    CONSTRAINT tenants_vat_rate_check CHECK (((vat_rate >= (0)::numeric) AND (vat_rate <= (100)::numeric)))
);


--
-- Name: TABLE tenants; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.tenants IS 'A distributor company. PharmaFlow supports many; the pilot runs exactly one.';


--
-- Name: update_tenant_settings(jsonb); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.update_tenant_settings(p_patch jsonb) RETURNS public.tenants
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_before jsonb;
  v_after  public.tenants;
  v_tenant uuid := (select private.current_tenant_id());
begin
  if not (select private.has_role('TENANT_ADMIN')) then
    raise exception 'only a TENANT_ADMIN can change tenant settings'
      using errcode = '42501';
  end if;

  select to_jsonb(t) into v_before from public.tenants t where t.id = v_tenant;

  update public.tenants t
  set name_en        = coalesce(p_patch->>'name_en',        t.name_en),
      name_ar        = coalesce(p_patch->>'name_ar',        t.name_ar),
      vat_rate       = coalesce((p_patch->>'vat_rate')::numeric, t.vat_rate),
      timezone       = coalesce(p_patch->>'timezone',       t.timezone),
      locale_default = coalesce(p_patch->>'locale_default', t.locale_default),
      min_shelf_life_pct =
        coalesce((p_patch->>'min_shelf_life_pct')::numeric, t.min_shelf_life_pct),
      settings       = t.settings || coalesce(p_patch->'settings', '{}'::jsonb)
  where t.id = v_tenant
  returning * into v_after;

  perform private.write_audit(
    'tenant.settings_updated', 'tenant', v_tenant::text, v_before, to_jsonb(v_after)
  );

  return v_after;
end;
$$;


--
-- Name: whoami(); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.whoami() RETURNS TABLE(user_id uuid, tenant_id uuid, role private.app_role, full_name text, full_name_ar text, phone text, locale text, notifications jsonb, tenant_slug text, currency_code character, vat_rate numeric, timezone text)
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$
  select
    (select auth.uid()),
    t.id,
    p.role,
    p.full_name,
    p.full_name_ar,
    p.phone,
    p.locale,
    p.notifications,
    t.slug,
    t.currency_code,
    t.vat_rate,
    t.timezone
  from public.profiles p
  join public.tenants t on t.id = p.tenant_id
  where p.id = (select auth.uid())
    and p.is_active
$$;


--
-- Name: FUNCTION whoami(); Type: COMMENT; Schema: api; Owner: -
--

COMMENT ON FUNCTION api.whoami() IS 'Identity, tenant, role and account settings of the caller. Returns zero rows for an unknown, inactive or profileless user, which every caller must read as "no session" rather than as a broken tenant.';


--
-- Name: write_off_stock(uuid, uuid, uuid, bigint, text, text); Type: FUNCTION; Schema: api; Owner: -
--

CREATE FUNCTION api.write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform private.require_inventory_write('write_off_stock');
  if p_reason_code is null or btrim(p_reason_code) = '' then
    raise exception using errcode = 'P0001',
      message = 'reason_code_required',
      detail  = json_build_object('action', 'write_off_stock')::text;
  end if;
  return private.post_stock_movement(
    p_location_id  => p_location_id,
    p_product_id   => p_product_id,
    p_batch_id     => p_batch_id,
    p_qty_delta    => -abs(p_qty),
    p_txn_type     => 'WRITE_OFF',
    p_reason_code  => p_reason_code,
    p_notes        => p_notes
  );
end;
$$;


--
-- Name: alert_thresholds(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.alert_thresholds() RETURNS TABLE(near_expiry_days integer, low_stock_days integer)
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$
  -- `public.tenants.settings` is the jsonb bag `api.update_tenant_settings()` merges
  -- patches into, so thresholds live there rather than in a table invented for them.
  -- Defaults: 90 days to expiry, 30 days of cover.
  select
    coalesce((t.settings->>'near_expiry_days')::integer, 90),
    coalesce((t.settings->>'low_stock_days')::integer, 30)
  from public.tenants t
  where t.id = private.current_tenant_id();
$$;


--
-- Name: FUNCTION alert_thresholds(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.alert_thresholds() IS 'Alert thresholds for the current tenant, read from tenants.settings. Defaults: 90 days to expiry and 30 days of cover. One place, so the scan and the UI cannot disagree about what counts as low.';


--
-- Name: apply_movement_to_balance(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.apply_movement_to_balance() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  -- UPDATE first, INSERT only if there was no row.
  --
  -- The obvious `insert ... on conflict do update` form is WRONG here, and
  -- silently so. Postgres evaluates a CHECK constraint against the candidate row
  -- BEFORE the ON CONFLICT arbiter decides to update instead, so
  -- `insert ... values (-40) on conflict do update set qty_on_hand =
  -- stock_balances.qty_on_hand + excluded.qty_on_hand` fails the
  -- qty_on_hand >= 0 check on the *insert candidate* even though the updated
  -- value would have been perfectly legal. Every outbound movement against an
  -- existing balance was refused; only the first receipt worked.
  --
  -- Order matters as much as the statement: an UPDATE checks the post-update
  -- value, which is the value we actually mean.
  update public.stock_balances
     set qty_on_hand = qty_on_hand + new.qty_delta,
         updated_at   = new.occurred_at
   where tenant_id   = new.tenant_id
     and location_id = new.location_id
     and product_id  = new.product_id
     and batch_id    = new.batch_id;

  if not found then
    -- First movement for this key, so create the row.
    begin
      insert into public.stock_balances (
        tenant_id, location_id, product_id, batch_id, qty_on_hand, qty_reserved, updated_at
      )
      values (
        new.tenant_id, new.location_id, new.product_id, new.batch_id,
        new.qty_delta, 0, new.occurred_at
      );
    exception
      when unique_violation then
        -- Two concurrent first-movements for the same key. The insert blocked on
        -- the primary key, lost, and the other transaction's row now exists. Apply
        -- the delta as an update instead. The subtransaction above has already
        -- rolled back cleanly, so the ledger insert is unaffected.
        update public.stock_balances
           set qty_on_hand = qty_on_hand + new.qty_delta,
               updated_at   = new.occurred_at
         where tenant_id   = new.tenant_id
           and location_id = new.location_id
           and product_id  = new.product_id
           and batch_id    = new.batch_id;
    end;
  end if;

  -- A balance driven below zero fails the table's CHECK and aborts the whole
  -- transaction, taking the ledger row with it. That is the intended behaviour:
  -- the movement is refused and nothing is recorded, rather than a negative
  -- balance existing to be discovered later.
  return new;
end;
$$;


--
-- Name: FUNCTION apply_movement_to_balance(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.apply_movement_to_balance() IS 'AFTER INSERT trigger on stock_ledger that maintains stock_balances. Exists so that a movement and its balance update are one event rather than two steps a function has to remember to perform in sequence.';


--
-- Name: assert_single_tenant(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.assert_single_tenant() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_caller_tenant uuid := private.current_tenant_id();
begin
  -- No session, no opinion.
  --
  -- Migrations, the seed and service_role all write tenant-scoped rows with no
  -- auth.uid() present, and they are supposed to: the seed creates the demo
  -- tenant's catalogue before anybody signs in. Raising here broke
  -- `supabase db reset` on the first table it reached, which is the honest way to
  -- find out that a tenant assertion has to be conditional on there being a
  -- tenant to assert against.
  --
  -- This is not a hole. The check exists to stop a *client* from writing into
  -- another tenant, and a client always has a tenant or has no grant at all.
  -- When there is no session there is nobody to impersonate.
  if v_caller_tenant is null then
    return new;
  end if;

  if new.tenant_id is null then
    -- The client did not supply one. Fill it, so the column is never the
    -- caller's to get wrong -- including by forgetting.
    new.tenant_id := v_caller_tenant;
  elsif new.tenant_id is distinct from v_caller_tenant then
    -- The client supplied someone else's. Refuse, loudly: a mismatch is either a
    -- bug or an attempt, and neither is worth writing.
    raise exception 'tenant_id % does not match the caller tenant %',
      new.tenant_id, v_caller_tenant
      using errcode = '42501';
  end if;

  return new;
end
$$;


--
-- Name: FUNCTION assert_single_tenant(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.assert_single_tenant() IS 'Fills an unset tenant_id from the caller and refuses one that does not match. SECURITY DEFINER so a trigger can call private.current_tenant_id(), since client roles have no USAGE on private by design.';


--
-- Name: audit_row_change(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.audit_row_change() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid;
begin
  -- The row's own tenant, so that seeds, migrations and cron jobs -- which have no
  -- session -- can still be audited. For an authenticated caller RLS has already
  -- established that the row's tenant is the caller's, so this cannot be used to
  -- attribute a row to the wrong tenant.
  v_tenant := case
    when tg_op = 'DELETE' then (to_jsonb(old) ->> 'tenant_id')::uuid
    else (to_jsonb(new) ->> 'tenant_id')::uuid
  end;

  perform private.write_audit(
    p_action      := tg_table_name || '.' || lower(tg_op),
    p_entity_type := tg_table_name,
    p_entity_id   := case
                       when tg_op = 'DELETE' then old.id::text
                       else new.id::text
                     end,
    p_before      := case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end,
    p_after       := case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end,
    p_tenant_id   := v_tenant
  );
  return coalesce(new, old);
end;
$$;


--
-- Name: FUNCTION audit_row_change(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.audit_row_change() IS 'Generic AFTER INSERT/UPDATE/DELETE audit trigger. SECURITY DEFINER because private.write_audit() is itself SECURITY DEFINER and the trigger must run for the client role. Takes the tenant from the row so unauthenticated contexts (seed, migration, cron) are still auditable.';


--
-- Name: can_write_inventory(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.can_write_inventory() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select coalesce(
    private.current_role() in ('TENANT_ADMIN', 'WAREHOUSE_MANAGER'),
    false
  )
$$;


--
-- Name: check_shelf_life_sane(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.check_shelf_life_sane() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
declare
  v_declared integer;
  v_expected interval;
  v_days     integer;
  v_exp_days integer;
begin
  select p.shelf_life_months into v_declared
  from public.products p
  where p.id = new.product_id;

  if v_declared is null then
    return new;
  end if;

  v_expected := make_interval(months => v_declared);

  -- `date - date` yields an INTEGER number of days in Postgres, not an interval.
  -- Assigning that to an interval variable makes it a bare day count, and
  -- extract(epoch ...) on that returns 0 -- which compared like a plausible
  -- shelf life and made the check either useless or absurd. Compare the integer
  -- directly.
  v_days     := (new.expiry_date - new.mfg_date);
  v_exp_days := extract(epoch from v_expected) / 86400;

  if v_exp_days <= 0 then
    return new;
  end if;

  -- Permissive on purpose. A generous tolerance catches a transposed year or a
  -- month mistyped as a day, which are the real errors, without rejecting a batch
  -- that legitimately ran slightly long or short.
  if v_days < v_exp_days * 0.5 or v_days > v_exp_days * 1.75 then
    raise exception using
      errcode = 'P0001',
      message = 'shelf_life_implausible',
      detail  = json_build_object(
        'expected_months', v_declared,
        'actual_days',     v_days,
        'min_days',        floor(v_exp_days * 0.5),
        'max_days',        ceil(v_exp_days * 1.75)
      )::text;
  end if;

  return new;
end;
$$;


--
-- Name: FUNCTION check_shelf_life_sane(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.check_shelf_life_sane() IS 'Rejects a batch whose implied shelf life is far from the product default. Raises the error code shelf_life_implausible with the actual and expected days as JSON detail, so the client can localise the message rather than displaying an English sentence.';


--
-- Name: current_role(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private."current_role"() RETURNS private.app_role
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select p.role
  from public.profiles p
  where p.id = (select auth.uid())
    and p.is_active
$$;


--
-- Name: FUNCTION "current_role"(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private."current_role"() IS 'Role of the calling user. Read from the profiles table, never from JWT claims, because raw_user_meta_data is user-editable.';


--
-- Name: current_tenant_id(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.current_tenant_id() RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select p.tenant_id
  from public.profiles p
  where p.id = (select auth.uid())
    and p.is_active
$$;


--
-- Name: FUNCTION current_tenant_id(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.current_tenant_id() IS 'Tenant of the calling user, or NULL when unauthenticated/inactive.';


--
-- Name: deny_audit_mutation(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.deny_audit_mutation() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog'
    AS $$
begin
  raise exception
    'audit_logs is append-only; % is not permitted', tg_op
    using errcode = '42501';
end;
$$;


--
-- Name: enforce_tenant_admin_mfa_write(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.enforce_tenant_admin_mfa_write() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  if (select private.tenant_admin_requires_mfa()) then
    raise exception 'MFA required for tenant admin writes' using errcode = '42501';
  end if;
  return null;
end
$$;


--
-- Name: has_role(private.app_role[]); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.has_role(VARIADIC roles private.app_role[]) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select coalesce(private.current_role() = any(roles), false)
$$;


--
-- Name: FUNCTION has_role(VARIADIC roles private.app_role[]); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.has_role(VARIADIC roles private.app_role[]) IS 'True when the caller holds any of the given roles. Used inside RLS policies.';


--
-- Name: move_stock(uuid, uuid, uuid, uuid, bigint, text, private.movement_type, private.movement_type, text); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.move_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_txn_out private.movement_type DEFAULT 'TRANSFER_OUT'::private.movement_type, p_txn_in private.movement_type DEFAULT 'TRANSFER_IN'::private.movement_type, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_reference text := gen_random_uuid()::text;
begin
  if p_qty <= 0 then
    raise exception using errcode = 'P0001',
      message = 'quantity_must_be_positive',
      detail  = json_build_object('qty', p_qty)::text;
  end if;

  if p_from_location = p_to_location then
    raise exception using errcode = 'P0001',
      message = 'same_location_transfer',
      detail  = json_build_object('location_id', p_from_location)::text;
  end if;

  -- Out first, so an insufficient-stock refusal happens before anything is
  -- created at the destination. If the second row then fails, the first rolls back
  -- with it.
  perform private.post_stock_movement(
    p_location_id  => p_from_location,
    p_product_id   => p_product_id,
    p_batch_id     => p_batch_id,
    p_qty_delta    => -p_qty,
    p_txn_type     => p_txn_out,
    p_reference_type => 'transfer',
    p_reference_id => v_reference,
    p_reason_code  => p_reason_code,
    p_notes        => p_notes
  );

  perform private.post_stock_movement(
    p_location_id  => p_to_location,
    p_product_id   => p_product_id,
    p_batch_id     => p_batch_id,
    p_qty_delta    => p_qty,
    p_txn_type     => p_txn_in,
    p_reference_type => 'transfer',
    p_reference_id => v_reference,
    p_reason_code  => p_reason_code,
    p_notes        => p_notes
  );

  -- Belt and braces against the transient-empty window. The guard in
  -- post_stock_movement already excludes transfers from DEPLETED marking, but a
  -- batch that was genuinely empty before a transfer in is now not, and if some
  -- other path ever marked it DEPLETED the stock would be sitting in a location
  -- that FEFO refuses to allocate. Cheap to be certain.
  update public.batches b
     set status = 'RELEASED'
   where b.id = p_batch_id
     and b.status = 'DEPLETED'
     and exists (
       select 1 from public.stock_balances sb
       where sb.tenant_id = private.current_tenant_id()
         and sb.batch_id = p_batch_id
         and sb.qty_on_hand - sb.qty_reserved > 0
     );

  return 0;
end;
$$;


--
-- Name: FUNCTION move_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_txn_out private.movement_type, p_txn_in private.movement_type, p_notes text); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.move_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_txn_out private.movement_type, p_txn_in private.movement_type, p_notes text) IS 'Moves quantity between two locations as a matched pair of ledger rows sharing a reference_id. One row cannot express a move: a negative movement is scoped to the location it leaves, so posting it at the destination reads the wrong balance and refuses with insufficient_stock.';


--
-- Name: now_utc(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.now_utc() RETURNS timestamp with time zone
    LANGUAGE sql STABLE
    SET search_path TO 'pg_catalog'
    AS $$
  select now()
$$;


--
-- Name: FUNCTION now_utc(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.now_utc() IS 'All stored timestamps are timestamptz in UTC. Rendering in the tenant timezone is the client''s job, not the database''s.';


--
-- Name: post_stock_movement(uuid, uuid, uuid, bigint, private.movement_type, text, text, bigint, text, text, timestamp with time zone); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.post_stock_movement(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_txn_type private.movement_type, p_reference_type text DEFAULT NULL::text, p_reference_id text DEFAULT NULL::text, p_unit_cost_minor bigint DEFAULT NULL::bigint, p_reason_code text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_occurred_at timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant      uuid := private.current_tenant_id();
  v_facility    uuid;
  v_batch       public.batches%rowtype;
  v_product     uuid;
  v_ledger_id   bigint;
  v_available   bigint;
begin
  if v_tenant is null then
    raise exception using errcode = '42501',
      message = 'not_authenticated',
      detail  = json_build_object('hint', 'no tenant in session')::text;
  end if;

  if p_qty_delta = 0 then
    raise exception using errcode = 'P0001',
      message = 'zero_quantity_movement',
      detail  = json_build_object('txn_type', p_txn_type)::text;
  end if;

  -- Resolve the location, and prove it belongs to the caller's tenant. Doing this
  -- with a single lookup that includes the tenant predicate means a cross-tenant
  -- location id is simply not found, rather than found and then rejected -- there
  -- is no window in which its existence is disclosed.
  select l.facility_id into v_facility
  from public.storage_locations l
  where l.id = p_location_id
    and l.tenant_id = v_tenant
    and l.is_active
    and l.kind <> 'IN_TRANSIT';

  if v_facility is null then
    raise exception using errcode = 'P0001',
      message = 'location_not_found',
      detail  = json_build_object('location_id', p_location_id)::text;
  end if;

  -- Resolve the batch, and prove it matches the product. A batch from another
  -- product would otherwise let stock be recorded against a lot that does not
  -- contain that medicine, which is the kind of error that surfaces months later
  -- as an unrecallable recall.
  -- `b.*`, not a hand-listed column set. SELECT ... INTO a %rowtype assigns
  -- POSITIONALLY, so listing five columns against a twenty-column rowtype silently
  -- maps the third expression onto the third *column of the table* -- which made
  -- b.status ('RELEASED') land in product_id (uuid) and raise
  -- "invalid input syntax for type uuid: RELEASED". Selecting the whole row makes
  -- the assignment by name, so a column added later cannot shift the mapping.
  select b.*
    into v_batch
  from public.batches b
  where b.id = p_batch_id
    and b.tenant_id = v_tenant
    and b.deleted_at is null;

  if not found then
    raise exception using errcode = 'P0001',
      message = 'batch_not_found',
      detail  = json_build_object('batch_id', p_batch_id)::text;
  end if;

  if v_batch.product_id <> p_product_id then
    raise exception using errcode = 'P0001',
      message = 'batch_product_mismatch',
      detail  = json_build_object(
        'batch_id',   p_batch_id,
        'batch_product_id', v_batch.product_id,
        'given_product_id', p_product_id
      )::text;
  end if;

  v_product := p_product_id;

  -- A movement is refused for an unavailable batch only when it DISPOSES of
  -- stock, i.e. gives it to someone or moves it out of the usable pool.
  --
  -- Scoped to the type rather than applied to every negative movement, which is
  -- the correction this migration makes. Counting stock is an observation of
  -- reality: if a QUARANTINED batch is short, the books should record that they
  -- are short, and refusing the count is how an unreconciled discrepancy gets
  -- to sit there instead.
  if p_qty_delta < 0
     and p_txn_type in ('ISSUE', 'DISPENSE', 'TRANSFER_OUT', 'RECALL_QUARANTINE')
     and v_batch.status <> 'RELEASED' then
    raise exception using errcode = 'P0001',
      message = 'batch_not_released',
      detail  = json_build_object(
        'batch_id',  p_batch_id,
        'lot_number', (select b.lot_number from public.batches b where b.id = p_batch_id),
        'status',    v_batch.status
      )::text;
  end if;

  -- Expired stock may be written off or adjusted but never issued, even if the
  -- status has not been swept to EXPIRED yet. Without this, a batch whose expiry
  -- passed overnight is still RELEASED and would be allocatable until a nightly
  -- job noticed.
  --
  -- Same scoping as the check above, and for the same reason: the prohibition is
  -- against SUPPLYING expired stock, not against accounting for it. This check
  -- previously applied to every negative movement, which made an expired batch
  -- unwritable-off -- see the header of this migration.
  if p_qty_delta < 0
     and p_txn_type in ('ISSUE', 'DISPENSE', 'TRANSFER_OUT', 'RECALL_QUARANTINE')
     and v_batch.expiry_date <= current_date then
    raise exception using errcode = 'P0001',
      message = 'batch_expired',
      detail  = json_build_object(
        'batch_id',   p_batch_id,
        'expiry_date', v_batch.expiry_date,
        'today',       current_date
      )::text;
  end if;

  -- ADJUSTMENT is the one type that carries no inherent direction, so nothing
  -- about it says what it was for. A reason code is what makes an unexplained
  -- difference in stock explicable six months later.
  if p_txn_type = 'ADJUSTMENT' and (p_reason_code is null or btrim(p_reason_code) = '') then
    raise exception using errcode = 'P0001',
      message = 'reason_code_required',
      detail  = json_build_object('txn_type', p_txn_type)::text;
  end if;

  -- The available amount, for a clear error message rather than a bare constraint
  -- violation. A CHECK failure says "violates check constraint"; this says
  -- "12 available, 40 requested", which is the sentence a warehouse manager
  -- needs.
  if p_qty_delta < 0 then
    select coalesce(b.qty_on_hand, 0) - coalesce(b.qty_reserved, 0) into v_available
    from public.stock_balances b
    where b.tenant_id   = v_tenant
      and b.location_id = p_location_id
      and b.product_id  = v_product
      and b.batch_id    = p_batch_id;

    v_available := coalesce(v_available, 0);

    if v_available + p_qty_delta < 0 then
      raise exception using errcode = 'P0001',
        message = 'insufficient_stock',
        detail  = json_build_object(
          'available',   v_available,
          'requested',   -p_qty_delta,
          'batch_id',    p_batch_id,
          'location_id', p_location_id
        )::text;
    end if;
  end if;

  insert into public.stock_ledger (
    tenant_id, facility_id, location_id, product_id, batch_id,
    qty_delta, txn_type, reference_type, reference_id,
    unit_cost_minor, reason_code, notes, actor_user_id, occurred_at
  )
  values (
    v_tenant, v_facility, p_location_id, v_product, p_batch_id,
    p_qty_delta, p_txn_type, p_reference_type, p_reference_id,
    p_unit_cost_minor, p_reason_code, p_notes, (select auth.uid()),
    coalesce(p_occurred_at, now())
  )
  returning id into v_ledger_id;

  -- A DEPLETED batch is finished business, and marking it here means a nightly
  -- sweep is not needed to keep the catalogue honest.
  --
  -- Only for movements that genuinely CONSUME. A transfer is excluded, and the
  -- exclusion is load-bearing: move_stock() posts the outbound row first, so for
  -- the instant between the two rows the batch holds nothing anywhere. Without
  -- this guard a transfer permanently marked its batch DEPLETED -- the stock then
  -- arrived at the destination while the status stayed DEPLETED, and no later
  -- release of that batch was possible because DEPLETED -> RELEASED is not a legal
  -- transition. Stock had moved; nothing had been consumed.
  if p_qty_delta < 0
     and p_txn_type in ('ISSUE', 'DISPENSE', 'WRITE_OFF', 'COUNT_LOSS', 'RECALL_QUARANTINE') then
    update public.batches b
       set status = 'DEPLETED'
     where b.id = p_batch_id
       and b.status = 'RELEASED'
       and not exists (
         select 1 from public.stock_balances sb
         where sb.tenant_id = v_tenant
           and sb.batch_id = p_batch_id
           and sb.qty_on_hand - sb.qty_reserved > 0
       );
  end if;

  return v_ledger_id;
end;
$$;


--
-- Name: FUNCTION post_stock_movement(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_txn_type private.movement_type, p_reference_type text, p_reference_id text, p_unit_cost_minor bigint, p_reason_code text, p_notes text, p_occurred_at timestamp with time zone); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.post_stock_movement(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_txn_type private.movement_type, p_reference_type text, p_reference_id text, p_unit_cost_minor bigint, p_reason_code text, p_notes text, p_occurred_at timestamp with time zone) IS 'The only writer of stock_ledger. Validates the movement, inserts one row, and lets the 0008 trigger maintain the balance. Availability and expiry are enforced for dispositions only (ISSUE, DISPENSE, TRANSFER_OUT, RECALL_QUARANTINE); corrections (WRITE_OFF, COUNT_GAIN, COUNT_LOSS, ADJUSTMENT) are allowed against an unreleased or expired batch, because a physical count does not become false when the batch expires. Raises stable error codes with JSON detail so the client can localise the message.';


--
-- Name: post_transit_movement(uuid, uuid, uuid, bigint, private.movement_type, text, text, text); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.post_transit_movement(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_txn_type private.movement_type, p_reference_type text, p_reference_id text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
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


--
-- Name: FUNCTION post_transit_movement(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_txn_type private.movement_type, p_reference_type text, p_reference_id text, p_notes text); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.post_transit_movement(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_txn_type private.movement_type, p_reference_type text, p_reference_id text, p_notes text) IS 'The only writer of a movement against an IN_TRANSIT location. Used by handoff, settlement and return; refuses every other location so it cannot become a way around the transit exclusion in post_stock_movement().';


--
-- Name: proofs_of_delivery_are_immutable(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.proofs_of_delivery_are_immutable() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  raise exception
    'a proof of delivery cannot be rewritten; record what happened and leave it alone'
    using errcode = '42501';
end
$$;


--
-- Name: FUNCTION proofs_of_delivery_are_immutable(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.proofs_of_delivery_are_immutable() IS 'Blocks UPDATE on proofs_of_delivery for every role, including the owner. RLS is not enough: the owner bypasses it, and a client with no UPDATE policy gets a silent zero rather than a refusal. UPDATE is blocked and DELETE is left to the owner on purpose, so tenant erasure still cascades.';


--
-- Name: quarantine_stock_of_batch(uuid, text); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.quarantine_stock_of_batch(p_batch_id uuid, p_reason text) RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant  uuid := private.current_tenant_id();
  v_quarantine uuid;
  v_row     record;
  v_count   integer := 0;
begin
  -- The tenant's quarantine location. A tenant with more than one needs a
  -- deterministic choice, so the lowest code wins rather than an arbitrary row.
  select l.id into v_quarantine
  from public.storage_locations l
  where l.tenant_id = v_tenant and l.kind = 'QUARANTINE' and l.is_active
  order by l.code
  limit 1;

  if v_quarantine is null then
    raise exception using errcode = 'P0001',
      message = 'no_quarantine_location',
      detail  = json_build_object('hint', 'create a QUARANTINE location first')::text;
  end if;

  -- Collected first, then moved. Iterating and mutating the same query's source
  -- table is how a cursor ends up re-reading rows it has just changed.
  for v_row in
    select sb.location_id, sb.product_id, (sb.qty_on_hand - sb.qty_reserved) as qty
    from public.stock_balances sb
    where sb.tenant_id = v_tenant
      and sb.batch_id = p_batch_id
      and sb.location_id <> v_quarantine
      and sb.qty_on_hand - sb.qty_reserved > 0
    order by sb.location_id
    for update of sb
  loop
    perform private.move_stock(
      p_from_location => v_row.location_id,
      p_to_location   => v_quarantine,
      p_product_id    => v_row.product_id,
      p_batch_id      => p_batch_id,
      p_qty           => v_row.qty,
      p_reason_code   => 'recall',
      p_txn_out       => 'RECALL_QUARANTINE',
      p_txn_in        => 'RECALL_RELEASE',
      p_notes         => p_reason
    );
    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;


--
-- Name: FUNCTION quarantine_stock_of_batch(p_batch_id uuid, p_reason text); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.quarantine_stock_of_batch(p_batch_id uuid, p_reason text) IS 'Relocates every balance of a batch into the tenant''s quarantine location, one matched pair of ledger rows per source location. Selecting the balances before moving them avoids iterating a cursor over a table the loop is mutating.';


--
-- Name: raise_drift_alerts(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.raise_drift_alerts() RETURNS integer
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_row    record;
  v_tenant uuid;
  v_count  integer := 0;
begin
  for v_row in
    select * from private.reconcile_stock_balances()
  loop
    v_tenant := v_row.tenant_id;

    -- The partial unique index on (tenant, type, entity) where status = 'OPEN'
    -- means a repeated nightly detection updates the existing alert rather than
    -- creating a new one every night.
    insert into public.alert_events (
      tenant_id, type, severity, entity_type, entity_id, message, data
    )
    values (
      v_tenant, 'STOCK_DRIFT', 'CRITICAL', 'stock_balance',
      v_row.location_id::text || ':' || v_row.product_id::text || ':' || v_row.batch_id::text,
      'stock balance does not match the ledger',
      json_build_object(
        'location_id', v_row.location_id,
        'product_id',  v_row.product_id,
        'batch_id',    v_row.batch_id,
        'balance_qty', v_row.balance_qty,
        'ledger_qty',  v_row.ledger_qty,
        'drift',       v_row.drift
      )
    )
    -- The conflict target must mirror the partial unique index exactly, INCLUDING
    -- the expression and the WHERE clause. A bare `on conflict do update` is a
    -- syntax error, not a no-op: "requires inference specification or constraint
    -- name". Getting it wrong here is what stops a nightly job from creating
    -- hundreds of duplicate alerts, so the target is spelled out rather than
    -- guessed at.
    on conflict (tenant_id, type, entity_type, (coalesce(entity_id, '')))
      where status = 'OPEN'
    do update
      set last_seen_at = now(),
          occurrences  = public.alert_events.occurrences + 1,
          -- Recomputing detail on repeat, so a drift that is getting worse is
          -- visible rather than being frozen at the first detection.
          data         = excluded.data;

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;


--
-- Name: reconcile_stock_balances(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.reconcile_stock_balances() RETURNS TABLE(tenant_id uuid, location_id uuid, product_id uuid, batch_id uuid, balance_qty bigint, ledger_qty bigint, drift bigint)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  return query
  with ledger_totals as (
    select l.tenant_id, l.location_id, l.product_id, l.batch_id,
           -- sum() over bigint is numeric; these are counts and the function's
           -- return type is bigint, so cast here rather than letting the drift
           -- arithmetic below silently become numeric.
           sum(l.qty_delta)::bigint as qty
    from public.stock_ledger l
    group by l.tenant_id, l.location_id, l.product_id, l.batch_id
  )
  select
    b.tenant_id, b.location_id, b.product_id, b.batch_id,
    b.qty_on_hand,
    coalesce(t.qty, 0),
    b.qty_on_hand - coalesce(t.qty, 0)
  from public.stock_balances b
  left join ledger_totals t
    on  t.tenant_id   = b.tenant_id
    and t.location_id = b.location_id
    and t.product_id  = b.product_id
    and t.batch_id    = b.batch_id
  where b.qty_on_hand <> coalesce(t.qty, 0)

  union all

  -- Keys with ledger movements but no balance row at all. A LEFT JOIN from
  -- stock_balances would miss these, which is exactly the state a missing insert
  -- would produce, so the other direction is checked too.
  select
    t.tenant_id, t.location_id, t.product_id, t.batch_id,
    null::bigint,
    t.qty,
    -t.qty
  from ledger_totals t
  where not exists (
    select 1 from public.stock_balances b
    where b.tenant_id = t.tenant_id
      and b.location_id = t.location_id
      and b.product_id = t.product_id
      and b.batch_id = t.batch_id
  );
end;
$$;


--
-- Name: FUNCTION reconcile_stock_balances(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.reconcile_stock_balances() IS 'Returns every balance key where stock_balances disagrees with the sum of the ledger, in both directions. Detection only: it does not repair, because a silent repair is worse than a reported disagreement.';


--
-- Name: require_inventory_write(text); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.require_inventory_write(p_action text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  if not private.can_write_inventory() then
    raise exception using errcode = '42501',
      message = 'insufficient_role',
      detail  = json_build_object(
        'action',   p_action,
        'required', 'TENANT_ADMIN or WAREHOUSE_MANAGER',
        'actual',   private.current_role()
      )::text;
  end if;
end;
$$;


--
-- Name: FUNCTION require_inventory_write(p_action text); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.require_inventory_write(p_action text) IS 'Refuses a stock or batch mutation from a role that may not perform one. Called at the top of every api.* wrapper so the refusal is uniform and the message names both the required and the actual role.';


--
-- Name: set_m4_tenant(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.set_m4_tenant() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  new.tenant_id := (select private.current_tenant_id());
  return new;
end
$$;


--
-- Name: set_requisition_actor(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.set_requisition_actor() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  -- Only filled when absent, so a batch import that runs as service_role can
  -- attribute a request to somebody else. A client cannot: for a client
  -- auth.uid() is the only value available, and this column is not in the form.
  if new.requested_by is null then
    new.requested_by := (select auth.uid());
  end if;
  return new;
end
$$;


--
-- Name: set_requisition_line_tenant(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.set_requisition_line_tenant() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  new.tenant_id := (select private.current_tenant_id());
  return new;
end
$$;


--
-- Name: set_requisition_tenant(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.set_requisition_tenant() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  -- Overwrite rather than validate. A client that sends a tenant_id gets its own
  -- tenant written over the top, which is stronger than refusing the row: there
  -- is no code path where a caller can influence this column at all.
  new.tenant_id := (select private.current_tenant_id());
  return new;
end
$$;


--
-- Name: FUNCTION set_requisition_tenant(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.set_requisition_tenant() IS 'Overwrites tenant_id with the caller''s, so no client can choose its tenant. SECURITY DEFINER for the same reason as private.assert_single_tenant().';


--
-- Name: tenant_admin_requires_mfa(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.tenant_admin_requires_mfa() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select (select private.has_role('TENANT_ADMIN'))
     and coalesce((select auth.jwt() ->> 'aal'), '') <> 'aal2'
$$;


--
-- Name: FUNCTION tenant_admin_requires_mfa(); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.tenant_admin_requires_mfa() IS 'An active tenant admin needs exactly aal2 for writes; absent/invalid assurance fails closed. Reads and other roles are unchanged.';


--
-- Name: touch_last_seen(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.touch_last_seen() RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO ''
    AS $$
  update public.profiles
  set last_seen_at = now()
  where id = (select auth.uid())
$$;


--
-- Name: touch_m4_updated_at(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.touch_m4_updated_at() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  new.updated_at := now();
  return new;
end
$$;


--
-- Name: touch_updated_at(); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.touch_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'pg_catalog'
    AS $$
begin
  new.updated_at := now();
  return new;
end;
$$;


--
-- Name: transition_batch(uuid, private.batch_status, text, boolean); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.transition_batch(p_batch_id uuid, p_to_status private.batch_status, p_reason text, p_allow_expired boolean DEFAULT false) RETURNS public.batches
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := private.current_tenant_id();
  v_batch  public.batches%rowtype;
  v_allowed boolean := false;
begin
  if v_tenant is null then
    raise exception using errcode = '42501', message = 'not_authenticated';
  end if;

  select * into v_batch
  from public.batches b
  where b.id = p_batch_id and b.tenant_id = v_tenant and b.deleted_at is null;

  if not found then
    raise exception using errcode = 'P0001',
      message = 'batch_not_found',
      detail  = json_build_object('batch_id', p_batch_id)::text;
  end if;

  if p_to_status = 'RECALLED' and (p_reason is null or btrim(p_reason) = '') then
    raise exception using errcode = 'P0001',
      message = 'recall_reason_required',
      detail  = json_build_object('batch_id', p_batch_id)::text;
  end if;

  -- The transition table. Written as explicit pairs rather than a regex on the
  -- enum name so that an unlisted transition is refused by default rather than
  -- accidentally allowed by a pattern.
  v_allowed := case
    when v_batch.status = p_to_status              then true   -- idempotent
    when v_batch.status = 'QUARANTINED' and p_to_status = 'RELEASED'  then true
    when v_batch.status = 'RELEASED'    and p_to_status = 'QUARANTINED' then true
    when v_batch.status = 'RELEASED'    and p_to_status = 'RECALLED'   then true
    when v_batch.status = 'QUARANTINED' and p_to_status = 'RECALLED'   then true
    when v_batch.status = 'RECALLED'    and p_to_status = 'QUARANTINED' then true
    when v_batch.status = 'EXPIRED'     and p_to_status = 'QUARANTINED' then true
    -- Added in 0011. A lot that ran out and has been restocked is not finished,
    -- it is restocked. Reachable only from a batch that was once RELEASED --
    -- DEPLETED is never entered from QUARANTINED, RECALLED or EXPIRED -- and the
    -- expiry guard below still applies, so this cannot resurrect an expired lot.
    when v_batch.status = 'DEPLETED'   and p_to_status = 'RELEASED'   then true
    else false
  end;

  -- A recalled lot may only return through quarantine, never straight to
  -- RELEASED. Skipping the quarantine step on a recall release would put
  -- questionable stock back into circulation with no inspection recorded, which is
  -- precisely what the recall was meant to prevent.
  if v_batch.status = 'RECALLED' and p_to_status = 'RELEASED' then
    v_allowed := false;
  end if;

  if not v_allowed then
    raise exception using errcode = 'P0001',
      message = 'illegal_batch_transition',
      detail  = json_build_object(
        'batch_id',   p_batch_id,
        'from',       v_batch.status,
        'to',         p_to_status
      )::text;
  end if;

  -- Expired stock must not be released back into circulation. The status may be
  -- set for reporting, but RELEASED would make it allocatable by FEFO.
  if p_to_status = 'RELEASED'
     and not p_allow_expired
     and v_batch.expiry_date <= current_date then
    raise exception using errcode = 'P0001',
      message = 'cannot_release_expired_batch',
      detail  = json_build_object(
        'batch_id',    p_batch_id,
        'expiry_date', v_batch.expiry_date,
        'today',       current_date
      )::text;
  end if;

  -- A recall must MOVE the stock, not just change a label. Leaving the quantity
  -- where it is and trusting FEFO to skip the batch is one missed filter away from
  -- shipping something a regulator has withdrawn.
  --
  -- The move happens BEFORE the status is updated, and that order is load-bearing.
  -- post_stock_movement() refuses an outbound movement from a batch that is not
  -- RELEASED, so quarantining after the status became RECALLED would raise
  -- batch_not_released and the recall would fail with stock still sitting in a
  -- sellable location. Moving first means the batch is still RELEASED while its
  -- stock is being relocated.
  --
  -- If the move fails -- no quarantine location, insufficient stock -- the whole
  -- transaction rolls back and the status is untouched. A recall that cannot secure
  -- the stock should fail loudly rather than half-apply.
  if p_to_status = 'RECALLED' then
    perform private.quarantine_stock_of_batch(p_batch_id, p_reason);
  end if;

  update public.batches b
     set status             = p_to_status,
         status_reason      = p_reason,
         status_changed_at  = now(),
         status_changed_by  = (select auth.uid()),
         released_at        = case when p_to_status = 'RELEASED' then now() else b.released_at end,
         released_by        = case when p_to_status = 'RELEASED' then (select auth.uid()) else b.released_by end
   where b.id = p_batch_id
  returning * into v_batch;

  return v_batch;
end;
$$;


--
-- Name: FUNCTION transition_batch(p_batch_id uuid, p_to_status private.batch_status, p_reason text, p_allow_expired boolean); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.transition_batch(p_batch_id uuid, p_to_status private.batch_status, p_reason text, p_allow_expired boolean) IS 'The single place the legal-transition table lives, which is the only way "which transitions are allowed" stays answerable. DEPLETED -> RELEASED was added in 0011 for a restocked lot; it is safe because DEPLETED is only ever entered from RELEASED, and the expired-batch guard still refuses to release.';


--
-- Name: write_audit(text, text, text, jsonb, jsonb, uuid, uuid); Type: FUNCTION; Schema: private; Owner: -
--

CREATE FUNCTION private.write_audit(p_action text, p_entity_type text, p_entity_id text DEFAULT NULL::text, p_before jsonb DEFAULT NULL::jsonb, p_after jsonb DEFAULT NULL::jsonb, p_request_id uuid DEFAULT NULL::uuid, p_tenant_id uuid DEFAULT NULL::uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare
  v_tenant uuid := coalesce(p_tenant_id, private.current_tenant_id());
begin
  if v_tenant is null then
    raise exception using
      errcode = 'P0001',
      message = 'audit_context_missing',
      detail  = json_build_object(
        'action',      p_action,
        'entity_type', p_entity_type,
        'hint',        'no session and no p_tenant_id supplied'
      )::text;
  end if;

  insert into public.audit_logs (
    tenant_id, actor_user_id, actor_label, actor_role,
    action, entity_type, entity_id, before, after, request_id
  )
  values (
    v_tenant,
    (select auth.uid()),
    (select p.full_name from public.profiles p where p.id = (select auth.uid())),
    (select private.current_role()),
    p_action, p_entity_type, p_entity_id, p_before, p_after, p_request_id
  );
end;
$$;


--
-- Name: FUNCTION write_audit(p_action text, p_entity_type text, p_entity_id text, p_before jsonb, p_after jsonb, p_request_id uuid, p_tenant_id uuid); Type: COMMENT; Schema: private; Owner: -
--

COMMENT ON FUNCTION private.write_audit(p_action text, p_entity_type text, p_entity_id text, p_before jsonb, p_after jsonb, p_request_id uuid, p_tenant_id uuid) IS 'Records an audit row using the caller identity. Must be called inside the same transaction as the change being recorded. Pass p_tenant_id for non-session contexts (seed, migration, cron); raise audit_context_missing rather than writing a NULL tenant.';


--
-- Name: ack_alert(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ack_alert(p_alert_id uuid, p_note text DEFAULT NULL::text) RETURNS public.alert_events
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.ack_alert($1, $2)$_$;


--
-- Name: add_requisition_line(uuid, uuid, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) RETURNS public.requisition_lines
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.add_requisition_line($1, $2, $3)$_$;


--
-- Name: add_trip_stop(uuid, uuid, uuid, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid DEFAULT NULL::uuid, p_sequence integer DEFAULT NULL::integer) RETURNS public.delivery_stops
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.add_trip_stop($1, $2, $3, $4)$_$;


--
-- Name: adjust_stock(uuid, uuid, uuid, bigint, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.adjust_stock($1, $2, $3, $4, $5, $6)$_$;


--
-- Name: allocate_requisition(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.allocate_requisition(p_requisition_id uuid) RETURNS TABLE(requisition_id uuid, line_product uuid, requested integer, allocated integer, shortage integer)
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select * from api.allocate_requisition($1)$_$;


--
-- Name: arrive_at_stop(uuid, numeric, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.arrive_at_stop(p_stop_id uuid, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric) RETURNS public.delivery_stops
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.arrive_at_stop($1, $2, $3)$_$;


--
-- Name: ci_run_alert_scan(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ci_run_alert_scan() RETURNS TABLE(raised integer, skipped integer)
    LANGUAGE sql
    SET search_path TO ''
    AS $$select * from api.ci_run_alert_scan()$$;


--
-- Name: ci_seed_fixture(uuid, uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid) RETURNS jsonb
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.ci_seed_fixture($1, $2, $3)$_$;


--
-- Name: ci_teardown_fixture(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ci_teardown_fixture() RETURNS jsonb
    LANGUAGE sql
    SET search_path TO ''
    AS $$select api.ci_teardown_fixture()$$;


--
-- Name: complete_stop(uuid, text, text, text, text, text, text, numeric, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text DEFAULT NULL::text, p_photo_url text DEFAULT NULL::text, p_device_id text DEFAULT NULL::text, p_unsigned_reason text DEFAULT NULL::text, p_latitude numeric DEFAULT NULL::numeric, p_longitude numeric DEFAULT NULL::numeric) RETURNS public.delivery_stops
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.complete_stop($1, $2, $3, $4, $5, $6, $7, $8, $9)$_$;


--
-- Name: complete_trip(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.complete_trip(p_trip_id uuid) RETURNS public.trips
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.complete_trip($1)$_$;


--
-- Name: create_batch(uuid, text, date, date, bigint, text, text, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint DEFAULT 0, p_supplier_name text DEFAULT NULL::text, p_supplier_ref text DEFAULT NULL::text, p_release_now boolean DEFAULT false) RETURNS public.batches
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.create_batch($1, $2, $3, $4, $5, $6, $7, $8)$_$;


--
-- Name: create_location(uuid, text, text, text, text, numeric, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text DEFAULT 'AMBIENT'::text, p_temp_min_c numeric DEFAULT NULL::numeric, p_temp_max_c numeric DEFAULT NULL::numeric) RETURNS public.storage_locations
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.create_location($1, $2, $3, $4, $5, $6, $7)$_$;


--
-- Name: create_product(text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text DEFAULT NULL::text, p_generic_name_ar text DEFAULT NULL::text, p_brand text DEFAULT NULL::text, p_form text DEFAULT NULL::text, p_strength text DEFAULT NULL::text, p_strength_unit text DEFAULT NULL::text, p_pack_size integer DEFAULT NULL::integer, p_uom text DEFAULT NULL::text, p_atc_code text DEFAULT NULL::text, p_gtin text DEFAULT NULL::text, p_eda_reg_no text DEFAULT NULL::text, p_requires_prescription boolean DEFAULT false, p_is_controlled boolean DEFAULT false, p_is_cold_chain boolean DEFAULT false, p_shelf_life_months integer DEFAULT NULL::integer, p_sell_price_minor bigint DEFAULT 0) RETURNS public.products
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.create_product($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19)$_$;


--
-- Name: create_requisition(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_requisition(p_facility_id uuid, p_justification text DEFAULT NULL::text) RETURNS public.requisitions
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.create_requisition($1, $2)$_$;


--
-- Name: create_trip(date, uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_trip(p_run_date date, p_vehicle_id uuid DEFAULT NULL::uuid, p_notes text DEFAULT NULL::text) RETURNS public.trips
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.create_trip($1, $2, $3)$_$;


--
-- Name: create_vehicle(text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_vehicle(p_code text, p_description text DEFAULT NULL::text, p_plate_number text DEFAULT NULL::text) RETURNS public.vehicles
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.create_vehicle($1, $2, $3)$_$;


--
-- Name: current_tenant_id(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.current_tenant_id() RETURNS uuid
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$select api.current_tenant_id()$$;


--
-- Name: dispatch_trip(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.dispatch_trip(p_trip_id uuid, p_driver_id uuid) RETURNS public.trips
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.dispatch_trip($1, $2)$_$;


--
-- Name: fail_stop(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fail_stop(p_stop_id uuid, p_reason text) RETURNS public.delivery_stops
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.fail_stop($1, $2)$_$;


--
-- Name: get_batch_stock(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_batch_stock(p_batch_id uuid) RETURNS TABLE(batch_id uuid, product_id uuid, product_name_en text, product_name_ar text, lot_number text, mfg_date date, expiry_date date, days_to_expiry integer, status private.batch_status, unit_cost_minor bigint, location_id uuid, location_code text, facility_id uuid, qty_on_hand bigint, qty_reserved bigint, qty_available bigint)
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $_$select * from api.get_batch_stock($1)$_$;


--
-- Name: get_product(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_product(p_product_id uuid) RETURNS jsonb
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $_$select api.get_product($1)$_$;


--
-- Name: issue_stock(uuid, uuid, uuid, bigint, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text DEFAULT NULL::text, p_reference_id text DEFAULT NULL::text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.issue_stock($1, $2, $3, $4, $5, $6, $7)$_$;


--
-- Name: provision_tenant(text, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.provision_tenant(p_org_name text, p_full_name text, p_country_code text DEFAULT 'EG'::text, p_timezone text DEFAULT 'Africa/Cairo'::text) RETURNS uuid
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.provision_tenant($1, $2, $3, $4)$_$;


--
-- Name: quarantine_batch(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.quarantine_batch(p_batch_id uuid, p_reason text) RETURNS public.batches
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.quarantine_batch($1, $2)$_$;


--
-- Name: recall_batch(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.recall_batch(p_batch_id uuid, p_reason text) RETURNS public.batches
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.recall_batch($1, $2)$_$;


--
-- Name: receive_stock(uuid, uuid, uuid, bigint, bigint, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint DEFAULT NULL::bigint, p_supplier_ref text DEFAULT NULL::text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.receive_stock($1, $2, $3, $4, $5, $6, $7)$_$;


--
-- Name: record_cold_reading(uuid, numeric, timestamp with time zone, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_source text DEFAULT 'manual'::text, p_note text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.record_cold_reading($1, $2, $3, $4, $5)$_$;


--
-- Name: reject_requisition(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reject_requisition(p_requisition_id uuid, p_note text) RETURNS public.requisitions
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.reject_requisition($1, $2)$_$;


--
-- Name: release_batch(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.release_batch(p_batch_id uuid, p_reason text DEFAULT NULL::text) RETURNS public.batches
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.release_batch($1, $2)$_$;


--
-- Name: release_requisition(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.release_requisition(p_requisition_id uuid) RETURNS void
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.release_requisition($1)$_$;


--
-- Name: remove_requisition_line(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.remove_requisition_line(p_line_id uuid) RETURNS void
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.remove_requisition_line($1)$_$;


--
-- Name: reorder_needs(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reorder_needs(p_facility_id uuid DEFAULT NULL::uuid) RETURNS TABLE(product_id uuid, sku text, name_en text, name_ar text, facility_id uuid, qty_on_hand numeric, qty_reserved numeric, qty_available numeric, min_qty numeric, max_qty numeric, suggested_qty numeric, lead_time_days integer, days_of_cover numeric)
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $_$select * from api.reorder_needs($1)$_$;


--
-- Name: report_position(uuid, numeric, numeric, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS timestamp with time zone
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.report_position($1, $2, $3, $4)$_$;


--
-- Name: reset_demo_run(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reset_demo_run() RETURNS TABLE(stops_reset integer, proofs_removed integer, positions_cleared integer)
    LANGUAGE sql
    SET search_path TO ''
    AS $$select * from api.reset_demo_run()$$;


--
-- Name: resolve_alert(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.resolve_alert(p_alert_id uuid, p_note text DEFAULT NULL::text) RETURNS public.alert_events
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.resolve_alert($1, $2)$_$;


--
-- Name: run_alert_scan(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.run_alert_scan() RETURNS TABLE(raised integer, skipped integer)
    LANGUAGE sql
    SET search_path TO ''
    AS $$select * from api.run_alert_scan()$$;


--
-- Name: run_alert_scan_for_tenant(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.run_alert_scan_for_tenant() RETURNS TABLE(raised integer, skipped integer)
    LANGUAGE sql
    SET search_path TO ''
    AS $$select * from api.run_alert_scan_for_tenant()$$;


--
-- Name: search_products(text, text, integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.search_products(p_query text DEFAULT NULL::text, p_expiry_band text DEFAULT NULL::text, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0) RETURNS TABLE(total_count bigint, id uuid, sku text, name_en text, name_ar text, generic_name_en text, generic_name_ar text, brand text, form private.product_form, strength text, pack_size integer, uom private.stock_unit, atc_code text, gtin text, requires_prescription boolean, is_cold_chain boolean, is_active boolean, qty_on_hand bigint, qty_available bigint, earliest_expiry date)
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $_$select * from api.search_products($1, $2, $3, $4)$_$;


--
-- Name: set_product_active(uuid, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.set_product_active(p_id uuid, p_active boolean) RETURNS public.products
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.set_product_active($1, $2)$_$;


--
-- Name: snapshot_stock(date, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.snapshot_stock(p_snapshot_on date DEFAULT NULL::date, p_facility_id uuid DEFAULT NULL::uuid) RETURNS TABLE(snapshot_on date, products_written integer, total_value_minor bigint, at_risk_value_minor bigint)
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select * from api.snapshot_stock($1, $2)$_$;


--
-- Name: start_trip(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.start_trip(p_trip_id uuid) RETURNS public.trips
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.start_trip($1)$_$;


--
-- Name: stock_take(uuid, uuid, uuid, bigint, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.stock_take($1, $2, $3, $4, $5, $6)$_$;


--
-- Name: submit_requisition(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.submit_requisition(p_requisition_id uuid) RETURNS public.requisitions
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.submit_requisition($1)$_$;


--
-- Name: touch(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.touch() RETURNS void
    LANGUAGE sql
    SET search_path TO ''
    AS $$select api.touch()$$;


--
-- Name: transfer_stock(uuid, uuid, uuid, uuid, bigint, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text DEFAULT NULL::text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.transfer_stock($1, $2, $3, $4, $5, $6, $7)$_$;


--
-- Name: update_location(uuid, text, text, text, text, numeric, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text DEFAULT NULL::text, p_temp_min_c numeric DEFAULT NULL::numeric, p_temp_max_c numeric DEFAULT NULL::numeric) RETURNS public.storage_locations
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.update_location($1, $2, $3, $4, $5, $6, $7)$_$;


--
-- Name: update_my_notifications(boolean, boolean, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_my_notifications(p_expiry boolean DEFAULT NULL::boolean, p_deliveries boolean DEFAULT NULL::boolean, p_requisitions boolean DEFAULT NULL::boolean) RETURNS public.profiles
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.update_my_notifications($1, $2, $3)$_$;


--
-- Name: update_my_profile(text, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_my_profile(p_full_name text DEFAULT NULL::text, p_full_name_ar text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_locale text DEFAULT NULL::text) RETURNS public.profiles
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.update_my_profile($1, $2, $3, $4)$_$;


--
-- Name: update_product(uuid, text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, boolean, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text DEFAULT NULL::text, p_generic_name_ar text DEFAULT NULL::text, p_brand text DEFAULT NULL::text, p_form text DEFAULT NULL::text, p_strength text DEFAULT NULL::text, p_strength_unit text DEFAULT NULL::text, p_pack_size integer DEFAULT NULL::integer, p_uom text DEFAULT NULL::text, p_atc_code text DEFAULT NULL::text, p_gtin text DEFAULT NULL::text, p_eda_reg_no text DEFAULT NULL::text, p_requires_prescription boolean DEFAULT false, p_is_controlled boolean DEFAULT false, p_is_cold_chain boolean DEFAULT false, p_shelf_life_months integer DEFAULT NULL::integer, p_is_active boolean DEFAULT NULL::boolean, p_sell_price_minor bigint DEFAULT NULL::bigint) RETURNS public.products
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.update_product($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21)$_$;


--
-- Name: update_tenant_settings(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_tenant_settings(p_patch jsonb) RETURNS public.tenants
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.update_tenant_settings($1)$_$;


--
-- Name: whoami(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.whoami() RETURNS TABLE(user_id uuid, tenant_id uuid, role private.app_role, full_name text, full_name_ar text, locale text, tenant_slug text, currency_code character, vat_rate numeric, timezone text)
    LANGUAGE sql STABLE
    SET search_path TO ''
    AS $$select * from api.whoami()$$;


--
-- Name: write_off_stock(uuid, uuid, uuid, bigint, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text DEFAULT NULL::text) RETURNS bigint
    LANGUAGE sql
    SET search_path TO ''
    AS $_$select api.write_off_stock($1, $2, $3, $4, $5, $6)$_$;


--
-- Name: audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_logs (
    id bigint NOT NULL,
    tenant_id uuid NOT NULL,
    actor_user_id uuid,
    actor_label text,
    actor_role private.app_role,
    action text NOT NULL,
    entity_type text NOT NULL,
    entity_id text,
    before jsonb,
    after jsonb,
    request_id uuid,
    ip_address inet,
    user_agent text,
    occurred_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: TABLE audit_logs; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.audit_logs IS 'Append-only audit trail. Rows cannot be updated or deleted, by any role.';


--
-- Name: audit_logs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.audit_logs ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.audit_logs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cold_chain_readings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cold_chain_readings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    location_id uuid NOT NULL,
    temp_c numeric(6,2) NOT NULL,
    range_min_c numeric(6,2),
    range_max_c numeric(6,2),
    is_excursion boolean,
    excursion_c numeric(6,2),
    source text DEFAULT 'manual'::text NOT NULL,
    read_at timestamp with time zone DEFAULT now() NOT NULL,
    recorded_by uuid,
    note text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT cold_chain_readings_source_check CHECK ((source = ANY (ARRAY['manual'::text, 'sensor'::text, 'import'::text])))
);


--
-- Name: TABLE cold_chain_readings; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.cold_chain_readings IS 'Temperature log for COLD and FREEZER locations. Immutable: no update policy and no writer that takes a reading id, because a temperature log that can be edited is not evidence.';


--
-- Name: COLUMN cold_chain_readings.range_min_c; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.cold_chain_readings.range_min_c IS 'The location range as it stood when the reading was taken. Stored so that re-rating a fridge cannot retroactively turn a fault into a non-fault.';


--
-- Name: COLUMN cold_chain_readings.is_excursion; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.cold_chain_readings.is_excursion IS 'Whether the reading was outside the declared range. NULL when the location has no declared range, which is unknown rather than passed.';


--
-- Name: COLUMN cold_chain_readings.excursion_c; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.cold_chain_readings.excursion_c IS 'How far outside the range, in Celsius. Null when in range.';


--
-- Name: dosage_forms; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dosage_forms (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    code text NOT NULL,
    name_en text NOT NULL,
    name_ar text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT dosage_forms_code_check CHECK ((code ~ '^[A-Z0-9][A-Z0-9._-]{1,23}$'::text)),
    CONSTRAINT dosage_forms_name_ar_check CHECK ((length(btrim(name_ar)) > 0)),
    CONSTRAINT dosage_forms_name_en_check CHECK ((length(btrim(name_en)) > 0))
);


--
-- Name: TABLE dosage_forms; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.dosage_forms IS 'A dosage form a tenant defined at runtime. products.form stays the legacy enum for reporting; products.dosage_form_id references this.';


--
-- Name: facilities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facilities (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    kind private.facility_kind NOT NULL,
    code text NOT NULL,
    name_en text NOT NULL,
    name_ar text NOT NULL,
    address text,
    city text,
    governorate text,
    phone text,
    license_no text,
    latitude numeric(9,6),
    longitude numeric(9,6),
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT facilities_code_check CHECK ((code ~ '^[A-Z0-9][A-Z0-9._-]{1,23}$'::text)),
    CONSTRAINT facilities_latitude_check CHECK (((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric))),
    CONSTRAINT facilities_longitude_check CHECK (((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric))),
    CONSTRAINT facilities_name_ar_check CHECK ((length(btrim(name_ar)) > 0)),
    CONSTRAINT facilities_name_en_check CHECK ((length(btrim(name_en)) > 0))
);


--
-- Name: TABLE facilities; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.facilities IS 'A site stock can sit at or be delivered to: warehouse, pharmacy, hospital, clinic.';


--
-- Name: invitations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.invitations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    email text NOT NULL,
    role private.app_role NOT NULL,
    full_name text NOT NULL,
    facility_id uuid,
    invited_by uuid,
    token_hash text NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    expires_at timestamp with time zone DEFAULT (now() + '7 days'::interval) NOT NULL,
    accepted_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT invitations_email_check CHECK ((POSITION(('@'::text) IN (email)) > 1)),
    CONSTRAINT invitations_full_name_check CHECK ((length(btrim(full_name)) > 0)),
    CONSTRAINT invitations_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'revoked'::text, 'expired'::text])))
);


--
-- Name: live_positions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.live_positions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    trip_id uuid NOT NULL,
    latitude numeric NOT NULL,
    longitude numeric NOT NULL,
    recorded_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT live_positions_latitude_range CHECK (((latitude >= ('-90'::integer)::numeric) AND (latitude <= (90)::numeric))),
    CONSTRAINT live_positions_longitude_range CHECK (((longitude >= ('-180'::integer)::numeric) AND (longitude <= (180)::numeric)))
);


--
-- Name: TABLE live_positions; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.live_positions IS 'Latest reported vehicle position per trip. A current-position table, not a history: recorded_at is what makes a stale position visible rather than misleading.';


--
-- Name: COLUMN live_positions.recorded_at; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.live_positions.recorded_at IS 'When the device recorded the position, not when the server received it.';


--
-- Name: proofs_of_delivery; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.proofs_of_delivery (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    stop_id uuid NOT NULL,
    recipient_name text NOT NULL,
    signature_data text,
    photo_url text,
    signed_at timestamp with time zone DEFAULT now() NOT NULL,
    device_id text,
    meaning text NOT NULL,
    unsigned_reason text,
    CONSTRAINT proofs_recipient_required CHECK ((btrim(recipient_name) <> ''::text)),
    CONSTRAINT proofs_signed_or_explained CHECK (((signature_data IS NOT NULL) OR ((unsigned_reason IS NOT NULL) AND (btrim(unsigned_reason) <> ''::text))))
);


--
-- Name: TABLE proofs_of_delivery; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.proofs_of_delivery IS 'Evidence. A SELECT policy and no INSERT/UPDATE/DELETE policy means no client role can write or rewrite a signature; a BEFORE UPDATE trigger enforces the same for the table owner, since RLS is bypassed by the owner and a client with no UPDATE policy gets a silent zero rather than a refusal. INSERT is reachable only through api.complete_stop, which couples the proof to the delivery it evidences and refuses a signature whose stop has not been arrived at. UPDATE and DELETE are granted to service_role alone, for tenant erasure and for scripts/reset-demo-delivery.sh; a hard delete of a run still cascades, which is a deliberate DBA act rather than a silent edit.';


--
-- Name: reorder_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reorder_policies (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    product_id uuid NOT NULL,
    facility_id uuid NOT NULL,
    min_qty numeric NOT NULL,
    max_qty numeric NOT NULL,
    lead_time_days integer DEFAULT 7 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT reorder_policies_lead_time_days_check CHECK ((lead_time_days >= 0)),
    CONSTRAINT reorder_policies_max_qty_check CHECK ((max_qty >= (0)::numeric)),
    CONSTRAINT reorder_policies_min_below_max CHECK ((min_qty < max_qty)),
    CONSTRAINT reorder_policies_min_qty_check CHECK ((min_qty >= (0)::numeric))
);


--
-- Name: TABLE reorder_policies; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.reorder_policies IS 'Per product, per facility reorder point and order-up-to level. Replaces the single tenant-wide low_stock_days threshold, which cannot express that two products in the same pharmacy have different reorder points.';


--
-- Name: COLUMN reorder_policies.min_qty; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.reorder_policies.min_qty IS 'Reorder at or below this quantity, in the product''s own unit of measure.';


--
-- Name: COLUMN reorder_policies.max_qty; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.reorder_policies.max_qty IS 'Order up to this quantity. The suggested order quantity is max_qty - available.';


--
-- Name: requisition_allocations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.requisition_allocations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id uuid NOT NULL,
    requisition_id uuid NOT NULL,
    requisition_line_id uuid NOT NULL,
    location_id uuid NOT NULL,
    product_id uuid NOT NULL,
    batch_id uuid NOT NULL,
    qty_allocated bigint NOT NULL,
    qty_dispatched bigint DEFAULT 0 NOT NULL,
    transit_location_id uuid,
    trip_id uuid,
    qty_settled bigint DEFAULT 0 NOT NULL,
    qty_returned bigint DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT requisition_allocations_check CHECK (((qty_dispatched >= 0) AND (qty_dispatched <= qty_allocated))),
    CONSTRAINT requisition_allocations_qty_allocated_check CHECK ((qty_allocated > 0)),
    CONSTRAINT requisition_allocations_qty_returned_check CHECK ((qty_returned >= 0)),
    CONSTRAINT requisition_allocations_qty_settled_check CHECK ((qty_settled >= 0)),
    CONSTRAINT requisition_allocations_settled_within_dispatched CHECK (((qty_settled + qty_returned) <= qty_dispatched)),
    CONSTRAINT requisition_allocations_transit_when_dispatched CHECK (((qty_dispatched = 0) OR (transit_location_id IS NOT NULL)))
);


--
-- Name: TABLE requisition_allocations; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.requisition_allocations IS 'The exact batch and location behind every reserved unit. Written by api.allocate_requisition, moved by api.handoff_trip, settled by api.complete_stop and returned by api.return_stop. Read-only to clients.';


--
-- Name: stock_balances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_balances (
    tenant_id uuid NOT NULL,
    location_id uuid NOT NULL,
    product_id uuid NOT NULL,
    batch_id uuid NOT NULL,
    qty_on_hand bigint DEFAULT 0 NOT NULL,
    qty_reserved bigint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT stock_balances_qty_on_hand_check CHECK ((qty_on_hand >= 0)),
    CONSTRAINT stock_balances_qty_reserved_check CHECK ((qty_reserved >= 0)),
    CONSTRAINT stock_balances_reserved_within_on_hand CHECK ((qty_reserved <= qty_on_hand))
);


--
-- Name: TABLE stock_balances; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.stock_balances IS 'Current stock position per location/product/batch. A materialisation of the ledger maintained by an AFTER INSERT trigger, not a second source of truth: there is no code path that writes a balance without a ledger row, so the two cannot drift.';


--
-- Name: CONSTRAINT stock_balances_reserved_within_on_hand ON stock_balances; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON CONSTRAINT stock_balances_reserved_within_on_hand ON public.stock_balances IS 'Reserved stock cannot exceed stock on hand, so the derived "available" quantity cannot go negative without this check noticing.';


--
-- Name: stock_daily_snapshots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_daily_snapshots (
    tenant_id uuid NOT NULL,
    product_id uuid NOT NULL,
    facility_id uuid NOT NULL,
    snapshot_on date NOT NULL,
    qty_on_hand bigint DEFAULT 0 NOT NULL,
    qty_reserved bigint DEFAULT 0 NOT NULL,
    value_minor bigint DEFAULT 0 NOT NULL,
    expiry_risk_minor bigint DEFAULT 0 NOT NULL,
    at_risk_batches integer DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT stock_daily_snapshots_at_risk_batches_check CHECK ((at_risk_batches >= 0)),
    CONSTRAINT stock_daily_snapshots_expiry_risk_minor_check CHECK ((expiry_risk_minor >= 0)),
    CONSTRAINT stock_daily_snapshots_qty_on_hand_check CHECK ((qty_on_hand >= 0)),
    CONSTRAINT stock_daily_snapshots_qty_reserved_check CHECK ((qty_reserved >= 0)),
    CONSTRAINT stock_daily_snapshots_value_minor_check CHECK ((value_minor >= 0))
);


--
-- Name: TABLE stock_daily_snapshots; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.stock_daily_snapshots IS 'End-of-day stock position per product and facility, written once and read many times. A record of what was true on that day, not a live figure: a movement after the snapshot makes the row stale until it is recomputed.';


--
-- Name: COLUMN stock_daily_snapshots.snapshot_on; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.stock_daily_snapshots.snapshot_on IS 'The calendar day described, as a date. A snapshot is a whole day, so a timestamp would make "which day" depend on the reader timezone.';


--
-- Name: COLUMN stock_daily_snapshots.expiry_risk_minor; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.stock_daily_snapshots.expiry_risk_minor IS 'Value of batches expiring within the 90-day risk horizon. Not nullable: every batch has a required expiry date, so "unknown" is not a state this schema can represent.';


--
-- Name: stock_ledger; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_ledger (
    id bigint NOT NULL,
    tenant_id uuid NOT NULL,
    facility_id uuid NOT NULL,
    location_id uuid NOT NULL,
    product_id uuid NOT NULL,
    batch_id uuid NOT NULL,
    serial_id uuid,
    qty_delta bigint NOT NULL,
    txn_type private.movement_type NOT NULL,
    reference_type text,
    reference_id text,
    unit_cost_minor bigint,
    reason_code text,
    notes text,
    actor_user_id uuid,
    occurred_at timestamp with time zone DEFAULT now() NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT stock_ledger_qty_delta_check CHECK ((qty_delta <> 0)),
    CONSTRAINT stock_ledger_sign_matches_type CHECK ((((txn_type = ANY (ARRAY['RECEIPT'::private.movement_type, 'TRANSFER_IN'::private.movement_type, 'COUNT_GAIN'::private.movement_type, 'RECALL_RELEASE'::private.movement_type])) AND (qty_delta > 0)) OR ((txn_type = ANY (ARRAY['ISSUE'::private.movement_type, 'DISPENSE'::private.movement_type, 'TRANSFER_OUT'::private.movement_type, 'COUNT_LOSS'::private.movement_type, 'WRITE_OFF'::private.movement_type, 'RECALL_QUARANTINE'::private.movement_type])) AND (qty_delta < 0)) OR ((txn_type = ANY (ARRAY['ADJUSTMENT'::private.movement_type, 'RETURN'::private.movement_type])) AND (qty_delta <> 0))))
);


--
-- Name: TABLE stock_ledger; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.stock_ledger IS 'Append-only record of every stock movement. UPDATE and DELETE are rejected by trigger for every role including the owner, so a mistake is corrected with a compensating movement rather than an edit that destroys the evidence.';


--
-- Name: CONSTRAINT stock_ledger_sign_matches_type ON stock_ledger; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON CONSTRAINT stock_ledger_sign_matches_type ON public.stock_ledger IS 'Binds the sign of qty_delta to txn_type. Without it a mis-signed ISSUE would silently inflate stock rather than fail.';


--
-- Name: stock_ledger_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.stock_ledger ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.stock_ledger_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: v_inventory_by_batch; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_inventory_by_batch WITH (security_invoker='true') AS
 SELECT sb.tenant_id,
    sb.batch_id,
    sb.product_id,
    sb.location_id,
    l.facility_id,
    l.code AS location_code,
    l.kind AS location_kind,
    bt.lot_number,
    bt.mfg_date,
    bt.expiry_date,
    bt.status AS batch_status,
    bt.unit_cost_minor,
    COALESCE(sb.qty_on_hand, (0)::bigint) AS qty_on_hand,
    COALESCE(sb.qty_reserved, (0)::bigint) AS qty_reserved,
    (COALESCE(sb.qty_on_hand, (0)::bigint) - COALESCE(sb.qty_reserved, (0)::bigint)) AS qty_available,
    (bt.expiry_date - CURRENT_DATE) AS days_to_expiry,
    (COALESCE(sb.qty_on_hand, (0)::bigint) * bt.unit_cost_minor) AS stock_value_minor,
    sb.updated_at
   FROM ((public.stock_balances sb
     JOIN public.batches bt ON ((bt.id = sb.batch_id)))
     JOIN public.storage_locations l ON ((l.id = sb.location_id)))
  WHERE (bt.deleted_at IS NULL);


--
-- Name: VIEW v_inventory_by_batch; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON VIEW public.v_inventory_by_batch IS 'Stock by batch and location, with days to expiry and stock value. The grain an admin, a pharmacist and an FEFO allocator all need.';


--
-- Name: v_expiry_report; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_expiry_report WITH (security_invoker='true') AS
 SELECT v.tenant_id,
    v.product_id,
    p.sku,
    p.name_en,
    p.name_ar,
    v.batch_id,
    v.lot_number,
    v.location_id,
    v.facility_id,
    v.expiry_date,
    v.days_to_expiry,
    v.qty_on_hand,
    v.qty_available,
    v.unit_cost_minor,
    v.stock_value_minor,
        CASE
            WHEN (v.days_to_expiry < 0) THEN 'EXPIRED'::text
            WHEN (v.days_to_expiry <= 30) THEN 'CRITICAL'::text
            WHEN (v.days_to_expiry <= 90) THEN 'WARNING'::text
            ELSE 'OK'::text
        END AS expiry_band
   FROM (public.v_inventory_by_batch v
     JOIN public.products p ON ((p.id = v.product_id)))
  WHERE ((v.qty_available > 0) OR (v.qty_on_hand <> 0));


--
-- Name: VIEW v_expiry_report; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON VIEW public.v_expiry_report IS 'Batches with stock, banded by remaining shelf life. Bands are the GDP alert windows: 30 days operational, 90 days planning.';


--
-- Name: v_inventory_by_product; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_inventory_by_product WITH (security_invoker='true') AS
 SELECT tenant_id,
    product_id,
    facility_id,
    location_id,
    (sum(qty_on_hand))::bigint AS qty_on_hand,
    (sum(qty_reserved))::bigint AS qty_reserved,
    (sum(qty_available))::bigint AS qty_available,
    count(*) FILTER (WHERE (qty_available > 0)) AS batch_count,
    count(*) FILTER (WHERE ((batch_status = 'RELEASED'::private.batch_status) AND (qty_available > 0))) AS released_batches,
    min(expiry_date) FILTER (WHERE (qty_available > 0)) AS earliest_expiry,
    min(days_to_expiry) FILTER (WHERE (qty_available > 0)) AS days_to_earliest_expiry,
    (sum(stock_value_minor))::bigint AS stock_value_minor
   FROM public.v_inventory_by_batch
  GROUP BY tenant_id, product_id, facility_id, location_id;


--
-- Name: v_product_stock_total; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_product_stock_total WITH (security_invoker='true') AS
 SELECT tenant_id,
    product_id,
    (sum(qty_on_hand))::bigint AS qty_on_hand,
    (sum(qty_reserved))::bigint AS qty_reserved,
    (sum(qty_available))::bigint AS qty_available,
    min(expiry_date) FILTER (WHERE (qty_available > 0)) AS earliest_expiry,
    min(days_to_expiry) FILTER (WHERE (qty_available > 0)) AS days_to_earliest_expiry,
    (sum(stock_value_minor))::bigint AS stock_value_minor
   FROM public.v_inventory_by_batch
  GROUP BY tenant_id, product_id;


--
-- Name: v_stock_valuation; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_stock_valuation WITH (security_invoker='true') AS
 SELECT v.tenant_id,
    v.product_id,
    p.sku,
    p.name_en,
    p.name_ar,
    (sum(v.qty_on_hand))::bigint AS qty_on_hand,
    (sum(v.stock_value_minor))::bigint AS value_minor,
        CASE
            WHEN (sum(v.qty_on_hand) > (0)::numeric) THEN ((sum(v.stock_value_minor) / sum(v.qty_on_hand)))::bigint
            ELSE (0)::bigint
        END AS avg_unit_cost_minor
   FROM (public.v_inventory_by_batch v
     JOIN public.products p ON ((p.id = v.product_id)))
  GROUP BY v.tenant_id, v.product_id, p.sku, p.name_en, p.name_ar;


--
-- Name: alert_events alert_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alert_events
    ADD CONSTRAINT alert_events_pkey PRIMARY KEY (id);


--
-- Name: audit_logs audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);


--
-- Name: batches batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batches
    ADD CONSTRAINT batches_pkey PRIMARY KEY (id);


--
-- Name: batches batches_tenant_id_product_id_lot_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batches
    ADD CONSTRAINT batches_tenant_id_product_id_lot_number_key UNIQUE (tenant_id, product_id, lot_number);


--
-- Name: cold_chain_readings cold_chain_readings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cold_chain_readings
    ADD CONSTRAINT cold_chain_readings_pkey PRIMARY KEY (id);


--
-- Name: delivery_returns delivery_returns_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_returns
    ADD CONSTRAINT delivery_returns_pkey PRIMARY KEY (id);


--
-- Name: delivery_returns delivery_returns_stop_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_returns
    ADD CONSTRAINT delivery_returns_stop_id_key UNIQUE (stop_id);


--
-- Name: delivery_stops delivery_stops_leg; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_stops
    ADD CONSTRAINT delivery_stops_leg UNIQUE (tenant_id, trip_id, facility_id);


--
-- Name: delivery_stops delivery_stops_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_stops
    ADD CONSTRAINT delivery_stops_pkey PRIMARY KEY (id);


--
-- Name: dosage_forms dosage_forms_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dosage_forms
    ADD CONSTRAINT dosage_forms_pkey PRIMARY KEY (id);


--
-- Name: dosage_forms dosage_forms_tenant_id_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dosage_forms
    ADD CONSTRAINT dosage_forms_tenant_id_code_key UNIQUE (tenant_id, code);


--
-- Name: dosage_forms dosage_forms_tenant_id_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dosage_forms
    ADD CONSTRAINT dosage_forms_tenant_id_id_key UNIQUE (tenant_id, id);


--
-- Name: facilities facilities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facilities
    ADD CONSTRAINT facilities_pkey PRIMARY KEY (id);


--
-- Name: facilities facilities_tenant_id_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facilities
    ADD CONSTRAINT facilities_tenant_id_code_key UNIQUE (tenant_id, code);


--
-- Name: invitations invitations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations
    ADD CONSTRAINT invitations_pkey PRIMARY KEY (id);


--
-- Name: live_positions live_positions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.live_positions
    ADD CONSTRAINT live_positions_pkey PRIMARY KEY (id);


--
-- Name: live_positions live_positions_trip_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.live_positions
    ADD CONSTRAINT live_positions_trip_unique UNIQUE (trip_id);


--
-- Name: products products_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (id);


--
-- Name: products products_tenant_id_sku_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_tenant_id_sku_key UNIQUE (tenant_id, sku);


--
-- Name: profiles profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);


--
-- Name: proofs_of_delivery proofs_of_delivery_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proofs_of_delivery
    ADD CONSTRAINT proofs_of_delivery_pkey PRIMARY KEY (id);


--
-- Name: reorder_policies reorder_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_policies
    ADD CONSTRAINT reorder_policies_pkey PRIMARY KEY (id);


--
-- Name: reorder_policies reorder_policies_product_facility_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_policies
    ADD CONSTRAINT reorder_policies_product_facility_key UNIQUE (product_id, facility_id);


--
-- Name: requisition_allocations requisition_allocations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_pkey PRIMARY KEY (id);


--
-- Name: requisition_allocations requisition_allocations_row_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_row_key UNIQUE (requisition_line_id, location_id, batch_id);


--
-- Name: requisition_lines requisition_lines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_lines
    ADD CONSTRAINT requisition_lines_pkey PRIMARY KEY (id);


--
-- Name: requisition_lines requisition_lines_tenant_product_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_lines
    ADD CONSTRAINT requisition_lines_tenant_product_key UNIQUE (tenant_id, requisition_id, product_id);


--
-- Name: requisitions requisitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisitions
    ADD CONSTRAINT requisitions_pkey PRIMARY KEY (id);


--
-- Name: requisitions requisitions_tenant_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisitions
    ADD CONSTRAINT requisitions_tenant_code_key UNIQUE (tenant_id, code);


--
-- Name: stock_balances stock_balances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_balances
    ADD CONSTRAINT stock_balances_pkey PRIMARY KEY (tenant_id, location_id, product_id, batch_id);


--
-- Name: stock_daily_snapshots stock_daily_snapshots_day_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_daily_snapshots
    ADD CONSTRAINT stock_daily_snapshots_day_key UNIQUE (product_id, facility_id, snapshot_on);


--
-- Name: stock_ledger stock_ledger_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_ledger
    ADD CONSTRAINT stock_ledger_pkey PRIMARY KEY (id);


--
-- Name: storage_locations storage_locations_facility_id_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_locations
    ADD CONSTRAINT storage_locations_facility_id_code_key UNIQUE (facility_id, code);


--
-- Name: storage_locations storage_locations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_locations
    ADD CONSTRAINT storage_locations_pkey PRIMARY KEY (id);


--
-- Name: tenants tenants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);


--
-- Name: tenants tenants_slug_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT tenants_slug_key UNIQUE (slug);


--
-- Name: trips trips_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.trips
    ADD CONSTRAINT trips_pkey PRIMARY KEY (id);


--
-- Name: trips trips_vehicle_day_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.trips
    ADD CONSTRAINT trips_vehicle_day_key UNIQUE (tenant_id, vehicle_id, run_date);


--
-- Name: vehicles vehicles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vehicles
    ADD CONSTRAINT vehicles_pkey PRIMARY KEY (id);


--
-- Name: vehicles vehicles_tenant_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vehicles
    ADD CONSTRAINT vehicles_tenant_code_key UNIQUE (tenant_id, code);


--
-- Name: alert_events_one_open_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX alert_events_one_open_idx ON public.alert_events USING btree (tenant_id, type, entity_type, COALESCE(entity_id, ''::text)) WHERE (status = 'OPEN'::private.alert_status);


--
-- Name: alert_events_tenant_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX alert_events_tenant_status_idx ON public.alert_events USING btree (tenant_id, status, severity, created_at DESC);


--
-- Name: audit_logs_actor_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_logs_actor_idx ON public.audit_logs USING btree (tenant_id, actor_user_id);


--
-- Name: audit_logs_entity_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_logs_entity_idx ON public.audit_logs USING btree (tenant_id, entity_type, entity_id);


--
-- Name: audit_logs_tenant_time_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_logs_tenant_time_idx ON public.audit_logs USING btree (tenant_id, occurred_at DESC);


--
-- Name: batches_active_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX batches_active_idx ON public.batches USING btree (tenant_id, status, expiry_date) WHERE (deleted_at IS NULL);


--
-- Name: batches_product_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX batches_product_idx ON public.batches USING btree (tenant_id, product_id);


--
-- Name: batches_tenant_expiry_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX batches_tenant_expiry_idx ON public.batches USING btree (tenant_id, expiry_date);


--
-- Name: cold_chain_readings_excursion_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cold_chain_readings_excursion_idx ON public.cold_chain_readings USING btree (tenant_id, read_at DESC) WHERE is_excursion;


--
-- Name: cold_chain_readings_location_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cold_chain_readings_location_idx ON public.cold_chain_readings USING btree (location_id, read_at DESC);


--
-- Name: cold_chain_readings_tenant_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cold_chain_readings_tenant_idx ON public.cold_chain_readings USING btree (tenant_id, read_at DESC);


--
-- Name: facilities_geo_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX facilities_geo_idx ON public.facilities USING btree (tenant_id, latitude, longitude) WHERE (is_active AND (latitude IS NOT NULL));


--
-- Name: facilities_tenant_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX facilities_tenant_idx ON public.facilities USING btree (tenant_id);


--
-- Name: invitations_email_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX invitations_email_idx ON public.invitations USING btree (email);


--
-- Name: invitations_tenant_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX invitations_tenant_id_idx ON public.invitations USING btree (tenant_id);


--
-- Name: live_positions_recorded_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX live_positions_recorded_idx ON public.live_positions USING btree (recorded_at DESC);


--
-- Name: live_positions_tenant_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX live_positions_tenant_idx ON public.live_positions USING btree (tenant_id);


--
-- Name: products_dosage_form_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX products_dosage_form_idx ON public.products USING btree (tenant_id, dosage_form_id) WHERE (dosage_form_id IS NOT NULL);


--
-- Name: products_name_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX products_name_idx ON public.products USING btree (tenant_id, lower(name_en), lower(name_ar));


--
-- Name: products_search_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX products_search_idx ON public.products USING gin ((((((((((((((((COALESCE(name_en, ''::text) || ' '::text) || COALESCE(name_ar, ''::text)) || ' '::text) || COALESCE(generic_name_en, ''::text)) || ' '::text) || COALESCE(generic_name_ar, ''::text)) || ' '::text) || COALESCE(brand, ''::text)) || ' '::text) || COALESCE(sku, ''::text)) || ' '::text) || COALESCE(atc_code, ''::text)) || ' '::text) || COALESCE(gtin, ''::text))) extensions.gin_trgm_ops);


--
-- Name: products_tenant_gtin_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX products_tenant_gtin_idx ON public.products USING btree (tenant_id, gtin) WHERE (gtin IS NOT NULL);


--
-- Name: products_tenant_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX products_tenant_idx ON public.products USING btree (tenant_id);


--
-- Name: profiles_tenant_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX profiles_tenant_id_idx ON public.profiles USING btree (tenant_id);


--
-- Name: reorder_policies_tenant_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX reorder_policies_tenant_idx ON public.reorder_policies USING btree (tenant_id);


--
-- Name: requisition_allocations_requisition_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX requisition_allocations_requisition_idx ON public.requisition_allocations USING btree (tenant_id, requisition_id);


--
-- Name: requisition_allocations_trip_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX requisition_allocations_trip_idx ON public.requisition_allocations USING btree (trip_id) WHERE (trip_id IS NOT NULL);


--
-- Name: stock_daily_snapshots_product_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX stock_daily_snapshots_product_idx ON public.stock_daily_snapshots USING btree (product_id, snapshot_on DESC);


--
-- Name: stock_daily_snapshots_tenant_day_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX stock_daily_snapshots_tenant_day_idx ON public.stock_daily_snapshots USING btree (tenant_id, snapshot_on DESC);


--
-- Name: stock_ledger_balance_key_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX stock_ledger_balance_key_idx ON public.stock_ledger USING btree (tenant_id, location_id, product_id, batch_id);


--
-- Name: stock_ledger_batch_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX stock_ledger_batch_idx ON public.stock_ledger USING btree (tenant_id, batch_id, occurred_at DESC);


--
-- Name: stock_ledger_recent_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX stock_ledger_recent_idx ON public.stock_ledger USING btree (tenant_id, occurred_at DESC);


--
-- Name: storage_locations_facility_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX storage_locations_facility_idx ON public.storage_locations USING btree (facility_id) WHERE is_active;


--
-- Name: alert_events alert_events_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER alert_events_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.alert_events FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: alert_events alert_events_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER alert_events_touch_updated_at BEFORE UPDATE ON public.alert_events FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: audit_logs audit_logs_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit_logs_immutable BEFORE DELETE OR UPDATE ON public.audit_logs FOR EACH ROW EXECUTE FUNCTION private.deny_audit_mutation();


--
-- Name: batches batches_audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batches_audit AFTER INSERT OR UPDATE ON public.batches FOR EACH ROW EXECUTE FUNCTION private.audit_row_change();


--
-- Name: batches batches_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batches_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.batches FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: batches batches_shelf_life_check; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batches_shelf_life_check BEFORE INSERT OR UPDATE OF mfg_date, expiry_date ON public.batches FOR EACH ROW EXECUTE FUNCTION private.check_shelf_life_sane();


--
-- Name: batches batches_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER batches_touch_updated_at BEFORE UPDATE ON public.batches FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: delivery_returns delivery_returns_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER delivery_returns_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.delivery_returns FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: delivery_stops delivery_stops_set_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER delivery_stops_set_tenant BEFORE INSERT ON public.delivery_stops FOR EACH ROW EXECUTE FUNCTION private.set_m4_tenant();


--
-- Name: delivery_stops delivery_stops_touch; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER delivery_stops_touch BEFORE UPDATE ON public.delivery_stops FOR EACH ROW EXECUTE FUNCTION private.touch_m4_updated_at();


--
-- Name: dosage_forms dosage_forms_audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dosage_forms_audit AFTER INSERT OR UPDATE ON public.dosage_forms FOR EACH ROW EXECUTE FUNCTION private.audit_row_change();


--
-- Name: dosage_forms dosage_forms_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dosage_forms_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.dosage_forms FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: dosage_forms dosage_forms_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dosage_forms_touch_updated_at BEFORE UPDATE ON public.dosage_forms FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: facilities facilities_audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER facilities_audit AFTER INSERT OR UPDATE ON public.facilities FOR EACH ROW EXECUTE FUNCTION private.audit_row_change();


--
-- Name: facilities facilities_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER facilities_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.facilities FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: facilities facilities_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER facilities_touch_updated_at BEFORE UPDATE ON public.facilities FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: products products_audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER products_audit AFTER INSERT OR UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION private.audit_row_change();


--
-- Name: products products_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER products_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.products FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: products products_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER products_touch_updated_at BEFORE UPDATE ON public.products FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: profiles profiles_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER profiles_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.profiles FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: profiles profiles_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER profiles_touch_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: proofs_of_delivery proofs_of_delivery_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER proofs_of_delivery_immutable BEFORE UPDATE ON public.proofs_of_delivery FOR EACH ROW EXECUTE FUNCTION private.proofs_of_delivery_are_immutable();


--
-- Name: proofs_of_delivery proofs_set_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER proofs_set_tenant BEFORE INSERT ON public.proofs_of_delivery FOR EACH ROW EXECUTE FUNCTION private.set_m4_tenant();


--
-- Name: requisition_allocations requisition_allocations_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER requisition_allocations_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.requisition_allocations FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: requisition_allocations requisition_allocations_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER requisition_allocations_touch_updated_at BEFORE UPDATE ON public.requisition_allocations FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: requisition_lines requisition_lines_set_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER requisition_lines_set_tenant BEFORE INSERT ON public.requisition_lines FOR EACH ROW EXECUTE FUNCTION private.set_requisition_line_tenant();


--
-- Name: requisitions requisitions_set_actor; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER requisitions_set_actor BEFORE INSERT ON public.requisitions FOR EACH ROW EXECUTE FUNCTION private.set_requisition_actor();


--
-- Name: requisitions requisitions_set_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER requisitions_set_tenant BEFORE INSERT ON public.requisitions FOR EACH ROW EXECUTE FUNCTION private.set_requisition_tenant();


--
-- Name: requisitions requisitions_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER requisitions_touch_updated_at BEFORE UPDATE ON public.requisitions FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: stock_ledger stock_ledger_apply_to_balance; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER stock_ledger_apply_to_balance AFTER INSERT ON public.stock_ledger FOR EACH ROW EXECUTE FUNCTION private.apply_movement_to_balance();


--
-- Name: stock_ledger stock_ledger_audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER stock_ledger_audit AFTER INSERT ON public.stock_ledger FOR EACH ROW EXECUTE FUNCTION private.audit_row_change();


--
-- Name: stock_ledger stock_ledger_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER stock_ledger_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.stock_ledger FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: stock_ledger stock_ledger_immutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER stock_ledger_immutable BEFORE DELETE OR UPDATE ON public.stock_ledger FOR EACH ROW EXECUTE FUNCTION private.deny_audit_mutation();


--
-- Name: storage_locations storage_locations_audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER storage_locations_audit AFTER INSERT OR UPDATE ON public.storage_locations FOR EACH ROW EXECUTE FUNCTION private.audit_row_change();


--
-- Name: storage_locations storage_locations_enforce_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER storage_locations_enforce_tenant BEFORE INSERT OR UPDATE OF tenant_id ON public.storage_locations FOR EACH ROW EXECUTE FUNCTION private.assert_single_tenant();


--
-- Name: storage_locations storage_locations_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER storage_locations_touch_updated_at BEFORE UPDATE ON public.storage_locations FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: alert_events tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.alert_events FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: audit_logs tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.audit_logs FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: batches tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.batches FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: cold_chain_readings tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.cold_chain_readings FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: delivery_returns tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.delivery_returns FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: delivery_stops tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.delivery_stops FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: dosage_forms tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.dosage_forms FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: facilities tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.facilities FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: invitations tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.invitations FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: live_positions tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.live_positions FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: products tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.products FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: profiles tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.profiles FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: proofs_of_delivery tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.proofs_of_delivery FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: reorder_policies tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.reorder_policies FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: requisition_allocations tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.requisition_allocations FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: requisition_lines tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.requisition_lines FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: requisitions tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.requisitions FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: stock_balances tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.stock_balances FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: stock_daily_snapshots tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.stock_daily_snapshots FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: stock_ledger tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.stock_ledger FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: storage_locations tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.storage_locations FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: tenants tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.tenants FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: trips tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.trips FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: vehicles tenant_admin_mfa_write_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenant_admin_mfa_write_guard BEFORE INSERT OR DELETE OR UPDATE ON public.vehicles FOR EACH STATEMENT EXECUTE FUNCTION private.enforce_tenant_admin_mfa_write();


--
-- Name: tenants tenants_touch_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tenants_touch_updated_at BEFORE UPDATE ON public.tenants FOR EACH ROW EXECUTE FUNCTION private.touch_updated_at();


--
-- Name: trips trips_set_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trips_set_tenant BEFORE INSERT ON public.trips FOR EACH ROW EXECUTE FUNCTION private.set_m4_tenant();


--
-- Name: trips trips_touch; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trips_touch BEFORE UPDATE ON public.trips FOR EACH ROW EXECUTE FUNCTION private.touch_m4_updated_at();


--
-- Name: vehicles vehicles_set_tenant; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER vehicles_set_tenant BEFORE INSERT ON public.vehicles FOR EACH ROW EXECUTE FUNCTION private.set_m4_tenant();


--
-- Name: vehicles vehicles_touch; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER vehicles_touch BEFORE UPDATE ON public.vehicles FOR EACH ROW EXECUTE FUNCTION private.touch_m4_updated_at();


--
-- Name: alert_events alert_events_acknowledged_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alert_events
    ADD CONSTRAINT alert_events_acknowledged_by_fkey FOREIGN KEY (acknowledged_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: alert_events alert_events_resolved_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alert_events
    ADD CONSTRAINT alert_events_resolved_by_fkey FOREIGN KEY (resolved_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: alert_events alert_events_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.alert_events
    ADD CONSTRAINT alert_events_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: audit_logs audit_logs_actor_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_actor_user_id_fkey FOREIGN KEY (actor_user_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: audit_logs audit_logs_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: batches batches_deleted_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batches
    ADD CONSTRAINT batches_deleted_by_fkey FOREIGN KEY (deleted_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: batches batches_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batches
    ADD CONSTRAINT batches_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE RESTRICT;


--
-- Name: batches batches_released_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batches
    ADD CONSTRAINT batches_released_by_fkey FOREIGN KEY (released_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: batches batches_status_changed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batches
    ADD CONSTRAINT batches_status_changed_by_fkey FOREIGN KEY (status_changed_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: batches batches_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batches
    ADD CONSTRAINT batches_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: cold_chain_readings cold_chain_readings_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cold_chain_readings
    ADD CONSTRAINT cold_chain_readings_location_id_fkey FOREIGN KEY (location_id) REFERENCES public.storage_locations(id) ON DELETE RESTRICT;


--
-- Name: cold_chain_readings cold_chain_readings_recorded_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cold_chain_readings
    ADD CONSTRAINT cold_chain_readings_recorded_by_fkey FOREIGN KEY (recorded_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: cold_chain_readings cold_chain_readings_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cold_chain_readings
    ADD CONSTRAINT cold_chain_readings_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: delivery_returns delivery_returns_recorded_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_returns
    ADD CONSTRAINT delivery_returns_recorded_by_fkey FOREIGN KEY (recorded_by) REFERENCES public.profiles(id);


--
-- Name: delivery_returns delivery_returns_stop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_returns
    ADD CONSTRAINT delivery_returns_stop_id_fkey FOREIGN KEY (stop_id) REFERENCES public.delivery_stops(id) ON DELETE CASCADE;


--
-- Name: delivery_returns delivery_returns_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_returns
    ADD CONSTRAINT delivery_returns_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: delivery_stops delivery_stops_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_stops
    ADD CONSTRAINT delivery_stops_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id);


--
-- Name: delivery_stops delivery_stops_requisition_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_stops
    ADD CONSTRAINT delivery_stops_requisition_id_fkey FOREIGN KEY (requisition_id) REFERENCES public.requisitions(id);


--
-- Name: delivery_stops delivery_stops_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_stops
    ADD CONSTRAINT delivery_stops_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: delivery_stops delivery_stops_trip_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_stops
    ADD CONSTRAINT delivery_stops_trip_id_fkey FOREIGN KEY (trip_id) REFERENCES public.trips(id) ON DELETE CASCADE;


--
-- Name: dosage_forms dosage_forms_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dosage_forms
    ADD CONSTRAINT dosage_forms_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: facilities facilities_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facilities
    ADD CONSTRAINT facilities_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: invitations invitations_invited_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations
    ADD CONSTRAINT invitations_invited_by_fkey FOREIGN KEY (invited_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: invitations invitations_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.invitations
    ADD CONSTRAINT invitations_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: live_positions live_positions_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.live_positions
    ADD CONSTRAINT live_positions_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: live_positions live_positions_trip_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.live_positions
    ADD CONSTRAINT live_positions_trip_id_fkey FOREIGN KEY (trip_id) REFERENCES public.trips(id) ON DELETE CASCADE;


--
-- Name: products products_dosage_form_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_dosage_form_fk FOREIGN KEY (tenant_id, dosage_form_id) REFERENCES public.dosage_forms(tenant_id, id);


--
-- Name: products products_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: profiles profiles_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: profiles profiles_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: proofs_of_delivery proofs_of_delivery_stop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proofs_of_delivery
    ADD CONSTRAINT proofs_of_delivery_stop_id_fkey FOREIGN KEY (stop_id) REFERENCES public.delivery_stops(id) ON DELETE CASCADE;


--
-- Name: proofs_of_delivery proofs_of_delivery_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.proofs_of_delivery
    ADD CONSTRAINT proofs_of_delivery_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: reorder_policies reorder_policies_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_policies
    ADD CONSTRAINT reorder_policies_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON DELETE CASCADE;


--
-- Name: reorder_policies reorder_policies_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_policies
    ADD CONSTRAINT reorder_policies_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE CASCADE;


--
-- Name: reorder_policies reorder_policies_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reorder_policies
    ADD CONSTRAINT reorder_policies_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: requisition_allocations requisition_allocations_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.batches(id);


--
-- Name: requisition_allocations requisition_allocations_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_location_id_fkey FOREIGN KEY (location_id) REFERENCES public.storage_locations(id);


--
-- Name: requisition_allocations requisition_allocations_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: requisition_allocations requisition_allocations_requisition_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_requisition_id_fkey FOREIGN KEY (requisition_id) REFERENCES public.requisitions(id) ON DELETE CASCADE;


--
-- Name: requisition_allocations requisition_allocations_requisition_line_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_requisition_line_id_fkey FOREIGN KEY (requisition_line_id) REFERENCES public.requisition_lines(id) ON DELETE CASCADE;


--
-- Name: requisition_allocations requisition_allocations_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: requisition_allocations requisition_allocations_transit_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_transit_location_id_fkey FOREIGN KEY (transit_location_id) REFERENCES public.storage_locations(id);


--
-- Name: requisition_allocations requisition_allocations_trip_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_allocations
    ADD CONSTRAINT requisition_allocations_trip_id_fkey FOREIGN KEY (trip_id) REFERENCES public.trips(id);


--
-- Name: requisition_lines requisition_lines_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_lines
    ADD CONSTRAINT requisition_lines_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: requisition_lines requisition_lines_requisition_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_lines
    ADD CONSTRAINT requisition_lines_requisition_id_fkey FOREIGN KEY (requisition_id) REFERENCES public.requisitions(id) ON DELETE CASCADE;


--
-- Name: requisition_lines requisition_lines_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisition_lines
    ADD CONSTRAINT requisition_lines_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: requisitions requisitions_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisitions
    ADD CONSTRAINT requisitions_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.profiles(id);


--
-- Name: requisitions requisitions_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisitions
    ADD CONSTRAINT requisitions_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id);


--
-- Name: requisitions requisitions_requested_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisitions
    ADD CONSTRAINT requisitions_requested_by_fkey FOREIGN KEY (requested_by) REFERENCES public.profiles(id);


--
-- Name: requisitions requisitions_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.requisitions
    ADD CONSTRAINT requisitions_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: stock_balances stock_balances_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_balances
    ADD CONSTRAINT stock_balances_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.batches(id) ON DELETE CASCADE;


--
-- Name: stock_balances stock_balances_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_balances
    ADD CONSTRAINT stock_balances_location_id_fkey FOREIGN KEY (location_id) REFERENCES public.storage_locations(id) ON DELETE CASCADE;


--
-- Name: stock_balances stock_balances_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_balances
    ADD CONSTRAINT stock_balances_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE CASCADE;


--
-- Name: stock_balances stock_balances_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_balances
    ADD CONSTRAINT stock_balances_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: stock_daily_snapshots stock_daily_snapshots_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_daily_snapshots
    ADD CONSTRAINT stock_daily_snapshots_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON DELETE CASCADE;


--
-- Name: stock_daily_snapshots stock_daily_snapshots_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_daily_snapshots
    ADD CONSTRAINT stock_daily_snapshots_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE CASCADE;


--
-- Name: stock_daily_snapshots stock_daily_snapshots_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_daily_snapshots
    ADD CONSTRAINT stock_daily_snapshots_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: stock_ledger stock_ledger_actor_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_ledger
    ADD CONSTRAINT stock_ledger_actor_user_id_fkey FOREIGN KEY (actor_user_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: stock_ledger stock_ledger_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_ledger
    ADD CONSTRAINT stock_ledger_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.batches(id) ON DELETE RESTRICT;


--
-- Name: stock_ledger stock_ledger_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_ledger
    ADD CONSTRAINT stock_ledger_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON DELETE RESTRICT;


--
-- Name: stock_ledger stock_ledger_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_ledger
    ADD CONSTRAINT stock_ledger_location_id_fkey FOREIGN KEY (location_id) REFERENCES public.storage_locations(id) ON DELETE RESTRICT;


--
-- Name: stock_ledger stock_ledger_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_ledger
    ADD CONSTRAINT stock_ledger_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id) ON DELETE RESTRICT;


--
-- Name: stock_ledger stock_ledger_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_ledger
    ADD CONSTRAINT stock_ledger_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: storage_locations storage_locations_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_locations
    ADD CONSTRAINT storage_locations_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON DELETE CASCADE;


--
-- Name: storage_locations storage_locations_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.storage_locations
    ADD CONSTRAINT storage_locations_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: trips trips_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.trips
    ADD CONSTRAINT trips_driver_id_fkey FOREIGN KEY (driver_id) REFERENCES public.profiles(id);


--
-- Name: trips trips_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.trips
    ADD CONSTRAINT trips_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: trips trips_vehicle_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.trips
    ADD CONSTRAINT trips_vehicle_id_fkey FOREIGN KEY (vehicle_id) REFERENCES public.vehicles(id);


--
-- Name: vehicles vehicles_tenant_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vehicles
    ADD CONSTRAINT vehicles_tenant_id_fkey FOREIGN KEY (tenant_id) REFERENCES public.tenants(id) ON DELETE CASCADE;


--
-- Name: audit_logs admins and auditors read audit log; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admins and auditors read audit log" ON public.audit_logs FOR SELECT TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'ANALYST'::private.app_role]) AS has_role)));


--
-- Name: invitations admins delete invitations; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admins delete invitations" ON public.invitations FOR DELETE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role]) AS has_role)));


--
-- Name: invitations admins read invitations; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admins read invitations" ON public.invitations FOR SELECT TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role]) AS has_role)));


--
-- Name: profiles admins read tenant profiles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admins read tenant profiles" ON public.profiles FOR SELECT TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role]) AS has_role)));


--
-- Name: invitations admins revoke invitations; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "admins revoke invitations" ON public.invitations FOR UPDATE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role]) AS has_role))) WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role]) AS has_role)));


--
-- Name: alert_events; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.alert_events ENABLE ROW LEVEL SECURITY;

--
-- Name: audit_logs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

--
-- Name: batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.batches ENABLE ROW LEVEL SECURITY;

--
-- Name: cold_chain_readings cold chain readers see readings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "cold chain readers see readings" ON public.cold_chain_readings FOR SELECT TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role, 'ANALYST'::private.app_role]) AS has_role)));


--
-- Name: cold_chain_readings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.cold_chain_readings ENABLE ROW LEVEL SECURITY;

--
-- Name: delivery_returns; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.delivery_returns ENABLE ROW LEVEL SECURITY;

--
-- Name: delivery_stops; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.delivery_stops ENABLE ROW LEVEL SECURITY;

--
-- Name: dosage_forms; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.dosage_forms ENABLE ROW LEVEL SECURITY;

--
-- Name: requisition_lines draft lines are editable; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "draft lines are editable" ON public.requisition_lines FOR UPDATE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role]) AS has_role) AND (EXISTS ( SELECT 1
   FROM public.requisitions r
  WHERE ((r.id = requisition_lines.requisition_id) AND (r.tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND (r.status = 'DRAFT'::text) AND (r.requested_by = ( SELECT auth.uid() AS uid))))))) WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND (EXISTS ( SELECT 1
   FROM public.requisitions r
  WHERE ((r.id = requisition_lines.requisition_id) AND (r.tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND (r.status = 'DRAFT'::text) AND (r.requested_by = ( SELECT auth.uid() AS uid))))) AND (EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = requisition_lines.product_id) AND (p.tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND p.is_active)))));


--
-- Name: requisition_lines draft lines are removable; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "draft lines are removable" ON public.requisition_lines FOR DELETE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role]) AS has_role) AND (EXISTS ( SELECT 1
   FROM public.requisitions r
  WHERE ((r.id = requisition_lines.requisition_id) AND (r.tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND (r.status = 'DRAFT'::text) AND (r.requested_by = ( SELECT auth.uid() AS uid)))))));


--
-- Name: requisitions drafts are editable by warehouse roles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "drafts are editable by warehouse roles" ON public.requisitions FOR UPDATE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND (status = 'DRAFT'::text) AND (requested_by = ( SELECT auth.uid() AS uid)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role]) AS has_role))) WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND (status = 'DRAFT'::text) AND (requested_by = ( SELECT auth.uid() AS uid))));


--
-- Name: facilities; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.facilities ENABLE ROW LEVEL SECURITY;

--
-- Name: invitations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.invitations ENABLE ROW LEVEL SECURITY;

--
-- Name: requisition_lines lines follow their draft; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lines follow their draft" ON public.requisition_lines FOR INSERT TO authenticated WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role]) AS has_role) AND (EXISTS ( SELECT 1
   FROM public.requisitions r
  WHERE ((r.id = requisition_lines.requisition_id) AND (r.tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND (r.status = 'DRAFT'::text) AND (r.requested_by = ( SELECT auth.uid() AS uid))))) AND (EXISTS ( SELECT 1
   FROM public.products p
  WHERE ((p.id = requisition_lines.product_id) AND (p.tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND p.is_active)))));


--
-- Name: live_positions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.live_positions ENABLE ROW LEVEL SECURITY;

--
-- Name: dosage_forms managers create dosage forms; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "managers create dosage forms" ON public.dosage_forms FOR INSERT TO authenticated WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: facilities managers create facilities; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "managers create facilities" ON public.facilities FOR INSERT TO authenticated WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: storage_locations managers create locations; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "managers create locations" ON public.storage_locations FOR INSERT TO authenticated WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: products managers create products; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "managers create products" ON public.products FOR INSERT TO authenticated WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: dosage_forms managers update dosage forms; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "managers update dosage forms" ON public.dosage_forms FOR UPDATE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role))) WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: facilities managers update facilities; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "managers update facilities" ON public.facilities FOR UPDATE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role))) WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: storage_locations managers update locations; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "managers update locations" ON public.storage_locations FOR UPDATE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role))) WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: products managers update products; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "managers update products" ON public.products FOR UPDATE TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role))) WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: alert_events mfa required for tenant admin delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin delete" ON public.alert_events AS RESTRICTIVE FOR DELETE TO authenticated USING ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: facilities mfa required for tenant admin delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin delete" ON public.facilities AS RESTRICTIVE FOR DELETE TO authenticated USING ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: invitations mfa required for tenant admin delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin delete" ON public.invitations AS RESTRICTIVE FOR DELETE TO authenticated USING ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: products mfa required for tenant admin delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin delete" ON public.products AS RESTRICTIVE FOR DELETE TO authenticated USING ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: profiles mfa required for tenant admin delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin delete" ON public.profiles AS RESTRICTIVE FOR DELETE TO authenticated USING ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: requisition_lines mfa required for tenant admin delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin delete" ON public.requisition_lines AS RESTRICTIVE FOR DELETE TO authenticated USING ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: requisitions mfa required for tenant admin delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin delete" ON public.requisitions AS RESTRICTIVE FOR DELETE TO authenticated USING ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: storage_locations mfa required for tenant admin delete; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin delete" ON public.storage_locations AS RESTRICTIVE FOR DELETE TO authenticated USING ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: alert_events mfa required for tenant admin update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin update" ON public.alert_events AS RESTRICTIVE FOR UPDATE TO authenticated USING ((NOT private.tenant_admin_requires_mfa())) WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: facilities mfa required for tenant admin update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin update" ON public.facilities AS RESTRICTIVE FOR UPDATE TO authenticated USING ((NOT private.tenant_admin_requires_mfa())) WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: invitations mfa required for tenant admin update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin update" ON public.invitations AS RESTRICTIVE FOR UPDATE TO authenticated USING ((NOT private.tenant_admin_requires_mfa())) WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: products mfa required for tenant admin update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin update" ON public.products AS RESTRICTIVE FOR UPDATE TO authenticated USING ((NOT private.tenant_admin_requires_mfa())) WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: profiles mfa required for tenant admin update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin update" ON public.profiles AS RESTRICTIVE FOR UPDATE TO authenticated USING ((NOT private.tenant_admin_requires_mfa())) WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: requisition_lines mfa required for tenant admin update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin update" ON public.requisition_lines AS RESTRICTIVE FOR UPDATE TO authenticated USING ((NOT private.tenant_admin_requires_mfa())) WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: requisitions mfa required for tenant admin update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin update" ON public.requisitions AS RESTRICTIVE FOR UPDATE TO authenticated USING ((NOT private.tenant_admin_requires_mfa())) WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: storage_locations mfa required for tenant admin update; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin update" ON public.storage_locations AS RESTRICTIVE FOR UPDATE TO authenticated USING ((NOT private.tenant_admin_requires_mfa())) WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: alert_events mfa required for tenant admin write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin write" ON public.alert_events AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: facilities mfa required for tenant admin write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin write" ON public.facilities AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: invitations mfa required for tenant admin write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin write" ON public.invitations AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: products mfa required for tenant admin write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin write" ON public.products AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: profiles mfa required for tenant admin write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin write" ON public.profiles AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: requisition_lines mfa required for tenant admin write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin write" ON public.requisition_lines AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: requisitions mfa required for tenant admin write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin write" ON public.requisitions AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: storage_locations mfa required for tenant admin write; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "mfa required for tenant admin write" ON public.storage_locations AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK ((NOT private.tenant_admin_requires_mfa()));


--
-- Name: requisitions pharmacy raises its own requisitions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "pharmacy raises its own requisitions" ON public.requisitions FOR INSERT TO authenticated WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role]) AS has_role) AND (requested_by = ( SELECT auth.uid() AS uid))));


--
-- Name: products; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;

--
-- Name: profiles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

--
-- Name: proofs_of_delivery; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.proofs_of_delivery ENABLE ROW LEVEL SECURITY;

--
-- Name: profiles read own profile; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read own profile" ON public.profiles FOR SELECT TO authenticated USING ((id = ( SELECT auth.uid() AS uid)));


--
-- Name: tenants read own tenant; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read own tenant" ON public.tenants FOR SELECT TO authenticated USING ((id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: alert_events read tenant alerts; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant alerts" ON public.alert_events FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: requisition_allocations read tenant allocations; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant allocations" ON public.requisition_allocations FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: batches read tenant batches; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant batches" ON public.batches FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: dosage_forms read tenant dosage forms; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant dosage forms" ON public.dosage_forms FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: facilities read tenant facilities; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant facilities" ON public.facilities FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: storage_locations read tenant locations; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant locations" ON public.storage_locations FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: products read tenant products; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant products" ON public.products FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: proofs_of_delivery read tenant proofs; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant proofs" ON public.proofs_of_delivery FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: requisition_lines read tenant requisition lines; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant requisition lines" ON public.requisition_lines FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: requisitions read tenant requisitions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant requisitions" ON public.requisitions FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: delivery_returns read tenant returns; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant returns" ON public.delivery_returns FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: stock_balances read tenant stock balances; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant stock balances" ON public.stock_balances FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: stock_ledger read tenant stock ledger; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant stock ledger" ON public.stock_ledger FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: delivery_stops read tenant stops; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant stops" ON public.delivery_stops FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: trips read tenant trips; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant trips" ON public.trips FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: vehicles read tenant vehicles; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "read tenant vehicles" ON public.vehicles FOR SELECT TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: reorder_policies reorder readers see policies; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "reorder readers see policies" ON public.reorder_policies FOR SELECT TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role, 'ANALYST'::private.app_role]) AS has_role)));


--
-- Name: reorder_policies reorder readers write policies; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "reorder readers write policies" ON public.reorder_policies TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role]) AS has_role))) WITH CHECK (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role]) AS has_role)));


--
-- Name: reorder_policies; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.reorder_policies ENABLE ROW LEVEL SECURITY;

--
-- Name: requisition_allocations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.requisition_allocations ENABLE ROW LEVEL SECURITY;

--
-- Name: requisition_lines; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.requisition_lines ENABLE ROW LEVEL SECURITY;

--
-- Name: requisitions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.requisitions ENABLE ROW LEVEL SECURITY;

--
-- Name: stock_daily_snapshots stock readers see snapshots; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "stock readers see snapshots" ON public.stock_daily_snapshots FOR SELECT TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'PHARMACY_MANAGER'::private.app_role, 'ANALYST'::private.app_role]) AS has_role)));


--
-- Name: stock_balances; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.stock_balances ENABLE ROW LEVEL SECURITY;

--
-- Name: stock_daily_snapshots; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.stock_daily_snapshots ENABLE ROW LEVEL SECURITY;

--
-- Name: stock_ledger; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.stock_ledger ENABLE ROW LEVEL SECURITY;

--
-- Name: storage_locations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.storage_locations ENABLE ROW LEVEL SECURITY;

--
-- Name: live_positions supervisors read live positions; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "supervisors read live positions" ON public.live_positions FOR SELECT TO authenticated USING (((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)) AND ( SELECT private.has_role(VARIADIC ARRAY['TENANT_ADMIN'::private.app_role, 'WAREHOUSE_MANAGER'::private.app_role, 'DISPATCHER'::private.app_role, 'ANALYST'::private.app_role]) AS has_role)));


--
-- Name: tenants; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;

--
-- Name: trips; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.trips ENABLE ROW LEVEL SECURITY;

--
-- Name: profiles update own profile; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "update own profile" ON public.profiles FOR UPDATE TO authenticated USING ((id = ( SELECT auth.uid() AS uid))) WITH CHECK (((id = ( SELECT auth.uid() AS uid)) AND (role = ( SELECT private."current_role"() AS "current_role")) AND (tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id))));


--
-- Name: alert_events update own tenant alerts; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "update own tenant alerts" ON public.alert_events FOR UPDATE TO authenticated USING ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id))) WITH CHECK ((tenant_id = ( SELECT private.current_tenant_id() AS current_tenant_id)));


--
-- Name: vehicles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.vehicles ENABLE ROW LEVEL SECURITY;

--
-- Name: SCHEMA api; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA api TO authenticated;
GRANT USAGE ON SCHEMA api TO authenticator;
GRANT USAGE ON SCHEMA api TO service_role;


--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA public TO anon;
GRANT USAGE ON SCHEMA public TO authenticated;


--
-- Name: TABLE alert_events; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.alert_events TO authenticated;


--
-- Name: FUNCTION ack_alert(p_alert_id uuid, p_note text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.ack_alert(p_alert_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.ack_alert(p_alert_id uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION api.ack_alert(p_alert_id uuid, p_note text) TO service_role;


--
-- Name: TABLE requisition_lines; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.requisition_lines TO authenticated;


--
-- Name: FUNCTION add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) FROM PUBLIC;
GRANT ALL ON FUNCTION api.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) TO authenticated;
GRANT ALL ON FUNCTION api.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) TO service_role;


--
-- Name: TABLE delivery_stops; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.delivery_stops TO authenticated;
GRANT SELECT,DELETE,UPDATE ON TABLE public.delivery_stops TO service_role;


--
-- Name: FUNCTION add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid, p_sequence integer); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid, p_sequence integer) FROM PUBLIC;
GRANT ALL ON FUNCTION api.add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid, p_sequence integer) TO authenticated;
GRANT ALL ON FUNCTION api.add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid, p_sequence integer) TO service_role;


--
-- Name: FUNCTION adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION api.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text) TO service_role;


--
-- Name: FUNCTION allocate_requisition(p_requisition_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.allocate_requisition(p_requisition_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.allocate_requisition(p_requisition_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.allocate_requisition(p_requisition_id uuid) TO service_role;


--
-- Name: FUNCTION arrive_at_stop(p_stop_id uuid, p_latitude numeric, p_longitude numeric); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.arrive_at_stop(p_stop_id uuid, p_latitude numeric, p_longitude numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION api.arrive_at_stop(p_stop_id uuid, p_latitude numeric, p_longitude numeric) TO authenticated;
GRANT ALL ON FUNCTION api.arrive_at_stop(p_stop_id uuid, p_latitude numeric, p_longitude numeric) TO service_role;


--
-- Name: FUNCTION ci_run_alert_scan(); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.ci_run_alert_scan() FROM PUBLIC;
GRANT ALL ON FUNCTION api.ci_run_alert_scan() TO service_role;


--
-- Name: FUNCTION ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid) TO service_role;


--
-- Name: FUNCTION ci_teardown_fixture(); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.ci_teardown_fixture() FROM PUBLIC;
GRANT ALL ON FUNCTION api.ci_teardown_fixture() TO service_role;


--
-- Name: FUNCTION complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION api.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric) TO authenticated;
GRANT ALL ON FUNCTION api.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric) TO service_role;


--
-- Name: TABLE trips; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.trips TO authenticated;
GRANT SELECT,DELETE,UPDATE ON TABLE public.trips TO service_role;


--
-- Name: FUNCTION complete_trip(p_trip_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.complete_trip(p_trip_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.complete_trip(p_trip_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.complete_trip(p_trip_id uuid) TO service_role;


--
-- Name: TABLE batches; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.batches TO authenticated;


--
-- Name: FUNCTION create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint, p_supplier_name text, p_supplier_ref text, p_release_now boolean); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint, p_supplier_name text, p_supplier_ref text, p_release_now boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION api.create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint, p_supplier_name text, p_supplier_ref text, p_release_now boolean) TO authenticated;
GRANT ALL ON FUNCTION api.create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint, p_supplier_name text, p_supplier_ref text, p_release_now boolean) TO service_role;


--
-- Name: TABLE storage_locations; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.storage_locations TO authenticated;


--
-- Name: FUNCTION create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION api.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) TO authenticated;
GRANT ALL ON FUNCTION api.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) TO service_role;


--
-- Name: TABLE products; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.products TO authenticated;


--
-- Name: FUNCTION create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_sell_price_minor bigint, p_dosage_form_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_sell_price_minor bigint, p_dosage_form_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_sell_price_minor bigint, p_dosage_form_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_sell_price_minor bigint, p_dosage_form_id uuid) TO service_role;


--
-- Name: TABLE requisitions; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.requisitions TO authenticated;


--
-- Name: FUNCTION create_requisition(p_facility_id uuid, p_justification text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.create_requisition(p_facility_id uuid, p_justification text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.create_requisition(p_facility_id uuid, p_justification text) TO authenticated;
GRANT ALL ON FUNCTION api.create_requisition(p_facility_id uuid, p_justification text) TO service_role;


--
-- Name: FUNCTION create_trip(p_run_date date, p_vehicle_id uuid, p_notes text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.create_trip(p_run_date date, p_vehicle_id uuid, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.create_trip(p_run_date date, p_vehicle_id uuid, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION api.create_trip(p_run_date date, p_vehicle_id uuid, p_notes text) TO service_role;


--
-- Name: TABLE vehicles; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.vehicles TO authenticated;
GRANT SELECT,UPDATE ON TABLE public.vehicles TO service_role;


--
-- Name: FUNCTION create_vehicle(p_code text, p_description text, p_plate_number text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.create_vehicle(p_code text, p_description text, p_plate_number text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.create_vehicle(p_code text, p_description text, p_plate_number text) TO authenticated;
GRANT ALL ON FUNCTION api.create_vehicle(p_code text, p_description text, p_plate_number text) TO service_role;


--
-- Name: FUNCTION current_tenant_id(); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.current_tenant_id() FROM PUBLIC;
GRANT ALL ON FUNCTION api.current_tenant_id() TO authenticated;
GRANT ALL ON FUNCTION api.current_tenant_id() TO service_role;


--
-- Name: FUNCTION dispatch_trip(p_trip_id uuid, p_driver_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.dispatch_trip(p_trip_id uuid, p_driver_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.dispatch_trip(p_trip_id uuid, p_driver_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.dispatch_trip(p_trip_id uuid, p_driver_id uuid) TO service_role;


--
-- Name: FUNCTION fail_stop(p_stop_id uuid, p_reason text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.fail_stop(p_stop_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.fail_stop(p_stop_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION api.fail_stop(p_stop_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION get_batch_stock(p_batch_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.get_batch_stock(p_batch_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.get_batch_stock(p_batch_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.get_batch_stock(p_batch_id uuid) TO service_role;


--
-- Name: FUNCTION get_product(p_product_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.get_product(p_product_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.get_product(p_product_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.get_product(p_product_id uuid) TO service_role;


--
-- Name: FUNCTION handoff_trip(p_trip_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.handoff_trip(p_trip_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.handoff_trip(p_trip_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.handoff_trip(p_trip_id uuid) TO service_role;


--
-- Name: FUNCTION issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text, p_reference_id text, p_notes text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text, p_reference_id text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text, p_reference_id text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION api.issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text, p_reference_id text, p_notes text) TO service_role;


--
-- Name: FUNCTION provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text) TO authenticated;
GRANT ALL ON FUNCTION api.provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text) TO service_role;


--
-- Name: FUNCTION quarantine_batch(p_batch_id uuid, p_reason text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.quarantine_batch(p_batch_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.quarantine_batch(p_batch_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION api.quarantine_batch(p_batch_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION recall_batch(p_batch_id uuid, p_reason text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.recall_batch(p_batch_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.recall_batch(p_batch_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION api.recall_batch(p_batch_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION api.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text) TO service_role;


--
-- Name: FUNCTION record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text) TO authenticated;
GRANT ALL ON FUNCTION api.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text) TO service_role;


--
-- Name: FUNCTION reject_requisition(p_requisition_id uuid, p_note text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.reject_requisition(p_requisition_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.reject_requisition(p_requisition_id uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION api.reject_requisition(p_requisition_id uuid, p_note text) TO service_role;


--
-- Name: FUNCTION release_batch(p_batch_id uuid, p_reason text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.release_batch(p_batch_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.release_batch(p_batch_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION api.release_batch(p_batch_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION release_requisition(p_requisition_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.release_requisition(p_requisition_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.release_requisition(p_requisition_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.release_requisition(p_requisition_id uuid) TO service_role;


--
-- Name: FUNCTION remove_requisition_line(p_line_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.remove_requisition_line(p_line_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.remove_requisition_line(p_line_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.remove_requisition_line(p_line_id uuid) TO service_role;


--
-- Name: FUNCTION reorder_needs(p_facility_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.reorder_needs(p_facility_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.reorder_needs(p_facility_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.reorder_needs(p_facility_id uuid) TO service_role;


--
-- Name: FUNCTION report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION api.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone) TO authenticated;
GRANT ALL ON FUNCTION api.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone) TO service_role;


--
-- Name: FUNCTION reset_demo_run(); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.reset_demo_run() FROM PUBLIC;
GRANT ALL ON FUNCTION api.reset_demo_run() TO authenticated;
GRANT ALL ON FUNCTION api.reset_demo_run() TO service_role;


--
-- Name: FUNCTION resolve_alert(p_alert_id uuid, p_note text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.resolve_alert(p_alert_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.resolve_alert(p_alert_id uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION api.resolve_alert(p_alert_id uuid, p_note text) TO service_role;


--
-- Name: TABLE delivery_returns; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.delivery_returns TO authenticated;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.delivery_returns TO service_role;


--
-- Name: FUNCTION return_stop(p_stop_id uuid, p_reason text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.return_stop(p_stop_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.return_stop(p_stop_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION api.return_stop(p_stop_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION run_alert_scan(); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.run_alert_scan() FROM PUBLIC;
GRANT ALL ON FUNCTION api.run_alert_scan() TO authenticated;
GRANT ALL ON FUNCTION api.run_alert_scan() TO service_role;


--
-- Name: FUNCTION run_alert_scan_for_tenant(); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.run_alert_scan_for_tenant() FROM PUBLIC;
GRANT ALL ON FUNCTION api.run_alert_scan_for_tenant() TO service_role;


--
-- Name: FUNCTION search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer) FROM PUBLIC;
GRANT ALL ON FUNCTION api.search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer) TO authenticated;
GRANT ALL ON FUNCTION api.search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer) TO service_role;


--
-- Name: FUNCTION set_product_active(p_id uuid, p_active boolean); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.set_product_active(p_id uuid, p_active boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION api.set_product_active(p_id uuid, p_active boolean) TO authenticated;
GRANT ALL ON FUNCTION api.set_product_active(p_id uuid, p_active boolean) TO service_role;


--
-- Name: FUNCTION snapshot_stock(p_snapshot_on date, p_facility_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.snapshot_stock(p_snapshot_on date, p_facility_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.snapshot_stock(p_snapshot_on date, p_facility_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.snapshot_stock(p_snapshot_on date, p_facility_id uuid) TO service_role;


--
-- Name: FUNCTION start_trip(p_trip_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.start_trip(p_trip_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.start_trip(p_trip_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.start_trip(p_trip_id uuid) TO service_role;


--
-- Name: FUNCTION stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION api.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text) TO service_role;


--
-- Name: FUNCTION submit_requisition(p_requisition_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.submit_requisition(p_requisition_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.submit_requisition(p_requisition_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.submit_requisition(p_requisition_id uuid) TO service_role;


--
-- Name: FUNCTION touch(); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.touch() FROM PUBLIC;
GRANT ALL ON FUNCTION api.touch() TO authenticated;
GRANT ALL ON FUNCTION api.touch() TO service_role;


--
-- Name: FUNCTION transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION api.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) TO service_role;


--
-- Name: FUNCTION update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION api.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) TO authenticated;
GRANT ALL ON FUNCTION api.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) TO service_role;


--
-- Name: TABLE profiles; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,UPDATE ON TABLE public.profiles TO authenticated;


--
-- Name: FUNCTION update_my_notifications(p_expiry boolean, p_deliveries boolean, p_requisitions boolean); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.update_my_notifications(p_expiry boolean, p_deliveries boolean, p_requisitions boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION api.update_my_notifications(p_expiry boolean, p_deliveries boolean, p_requisitions boolean) TO authenticated;
GRANT ALL ON FUNCTION api.update_my_notifications(p_expiry boolean, p_deliveries boolean, p_requisitions boolean) TO service_role;


--
-- Name: FUNCTION update_my_profile(p_full_name text, p_full_name_ar text, p_phone text, p_locale text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.update_my_profile(p_full_name text, p_full_name_ar text, p_phone text, p_locale text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.update_my_profile(p_full_name text, p_full_name_ar text, p_phone text, p_locale text) TO authenticated;
GRANT ALL ON FUNCTION api.update_my_profile(p_full_name text, p_full_name_ar text, p_phone text, p_locale text) TO service_role;


--
-- Name: FUNCTION update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_is_active boolean, p_sell_price_minor bigint, p_dosage_form_id uuid); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_is_active boolean, p_sell_price_minor bigint, p_dosage_form_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION api.update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_is_active boolean, p_sell_price_minor bigint, p_dosage_form_id uuid) TO authenticated;
GRANT ALL ON FUNCTION api.update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_is_active boolean, p_sell_price_minor bigint, p_dosage_form_id uuid) TO service_role;


--
-- Name: TABLE tenants; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.tenants TO authenticated;


--
-- Name: FUNCTION update_tenant_settings(p_patch jsonb); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.update_tenant_settings(p_patch jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION api.update_tenant_settings(p_patch jsonb) TO authenticated;
GRANT ALL ON FUNCTION api.update_tenant_settings(p_patch jsonb) TO service_role;


--
-- Name: FUNCTION whoami(); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.whoami() FROM PUBLIC;
GRANT ALL ON FUNCTION api.whoami() TO authenticated;
GRANT ALL ON FUNCTION api.whoami() TO service_role;


--
-- Name: FUNCTION write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text); Type: ACL; Schema: api; Owner: -
--

REVOKE ALL ON FUNCTION api.write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION api.write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION api.write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) TO service_role;


--
-- Name: FUNCTION enforce_tenant_admin_mfa_write(); Type: ACL; Schema: private; Owner: -
--

REVOKE ALL ON FUNCTION private.enforce_tenant_admin_mfa_write() FROM PUBLIC;


--
-- Name: FUNCTION ack_alert(p_alert_id uuid, p_note text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.ack_alert(p_alert_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ack_alert(p_alert_id uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.ack_alert(p_alert_id uuid, p_note text) TO service_role;


--
-- Name: FUNCTION add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) TO authenticated;
GRANT ALL ON FUNCTION public.add_requisition_line(p_requisition_id uuid, p_product_id uuid, p_qty_requested integer) TO service_role;


--
-- Name: FUNCTION add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid, p_sequence integer); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid, p_sequence integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid, p_sequence integer) TO authenticated;
GRANT ALL ON FUNCTION public.add_trip_stop(p_trip_id uuid, p_facility_id uuid, p_requisition_id uuid, p_sequence integer) TO service_role;


--
-- Name: FUNCTION adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.adjust_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty_delta bigint, p_reason_code text, p_notes text) TO service_role;


--
-- Name: FUNCTION allocate_requisition(p_requisition_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.allocate_requisition(p_requisition_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.allocate_requisition(p_requisition_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.allocate_requisition(p_requisition_id uuid) TO service_role;


--
-- Name: FUNCTION arrive_at_stop(p_stop_id uuid, p_latitude numeric, p_longitude numeric); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.arrive_at_stop(p_stop_id uuid, p_latitude numeric, p_longitude numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.arrive_at_stop(p_stop_id uuid, p_latitude numeric, p_longitude numeric) TO authenticated;
GRANT ALL ON FUNCTION public.arrive_at_stop(p_stop_id uuid, p_latitude numeric, p_longitude numeric) TO service_role;


--
-- Name: FUNCTION ci_run_alert_scan(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.ci_run_alert_scan() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ci_run_alert_scan() TO service_role;


--
-- Name: FUNCTION ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ci_seed_fixture(p_admin uuid, p_pharmacy uuid, p_driver uuid) TO service_role;


--
-- Name: FUNCTION ci_teardown_fixture(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.ci_teardown_fixture() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ci_teardown_fixture() TO service_role;


--
-- Name: FUNCTION complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric) TO authenticated;
GRANT ALL ON FUNCTION public.complete_stop(p_stop_id uuid, p_recipient_name text, p_meaning text, p_signature_data text, p_photo_url text, p_device_id text, p_unsigned_reason text, p_latitude numeric, p_longitude numeric) TO service_role;


--
-- Name: FUNCTION complete_trip(p_trip_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.complete_trip(p_trip_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.complete_trip(p_trip_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.complete_trip(p_trip_id uuid) TO service_role;


--
-- Name: FUNCTION create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint, p_supplier_name text, p_supplier_ref text, p_release_now boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint, p_supplier_name text, p_supplier_ref text, p_release_now boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint, p_supplier_name text, p_supplier_ref text, p_release_now boolean) TO authenticated;
GRANT ALL ON FUNCTION public.create_batch(p_product_id uuid, p_lot_number text, p_mfg_date date, p_expiry_date date, p_unit_cost_minor bigint, p_supplier_name text, p_supplier_ref text, p_release_now boolean) TO service_role;


--
-- Name: FUNCTION create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) TO authenticated;
GRANT ALL ON FUNCTION public.create_location(p_facility_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) TO service_role;


--
-- Name: FUNCTION create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_sell_price_minor bigint); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_sell_price_minor bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_sell_price_minor bigint) TO authenticated;
GRANT ALL ON FUNCTION public.create_product(p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_sell_price_minor bigint) TO service_role;


--
-- Name: FUNCTION create_requisition(p_facility_id uuid, p_justification text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_requisition(p_facility_id uuid, p_justification text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_requisition(p_facility_id uuid, p_justification text) TO authenticated;
GRANT ALL ON FUNCTION public.create_requisition(p_facility_id uuid, p_justification text) TO service_role;


--
-- Name: FUNCTION create_trip(p_run_date date, p_vehicle_id uuid, p_notes text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_trip(p_run_date date, p_vehicle_id uuid, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_trip(p_run_date date, p_vehicle_id uuid, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.create_trip(p_run_date date, p_vehicle_id uuid, p_notes text) TO service_role;


--
-- Name: FUNCTION create_vehicle(p_code text, p_description text, p_plate_number text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_vehicle(p_code text, p_description text, p_plate_number text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_vehicle(p_code text, p_description text, p_plate_number text) TO authenticated;
GRANT ALL ON FUNCTION public.create_vehicle(p_code text, p_description text, p_plate_number text) TO service_role;


--
-- Name: FUNCTION current_tenant_id(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.current_tenant_id() FROM PUBLIC;
GRANT ALL ON FUNCTION public.current_tenant_id() TO authenticated;
GRANT ALL ON FUNCTION public.current_tenant_id() TO service_role;


--
-- Name: FUNCTION dispatch_trip(p_trip_id uuid, p_driver_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.dispatch_trip(p_trip_id uuid, p_driver_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.dispatch_trip(p_trip_id uuid, p_driver_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.dispatch_trip(p_trip_id uuid, p_driver_id uuid) TO service_role;


--
-- Name: FUNCTION fail_stop(p_stop_id uuid, p_reason text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fail_stop(p_stop_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fail_stop(p_stop_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.fail_stop(p_stop_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION get_batch_stock(p_batch_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.get_batch_stock(p_batch_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_batch_stock(p_batch_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.get_batch_stock(p_batch_id uuid) TO service_role;


--
-- Name: FUNCTION get_product(p_product_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.get_product(p_product_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_product(p_product_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.get_product(p_product_id uuid) TO service_role;


--
-- Name: FUNCTION issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text, p_reference_id text, p_notes text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text, p_reference_id text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text, p_reference_id text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.issue_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reference_type text, p_reference_id text, p_notes text) TO service_role;


--
-- Name: FUNCTION provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text) TO authenticated;
GRANT ALL ON FUNCTION public.provision_tenant(p_org_name text, p_full_name text, p_country_code text, p_timezone text) TO service_role;


--
-- Name: FUNCTION quarantine_batch(p_batch_id uuid, p_reason text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.quarantine_batch(p_batch_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.quarantine_batch(p_batch_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.quarantine_batch(p_batch_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION recall_batch(p_batch_id uuid, p_reason text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.recall_batch(p_batch_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.recall_batch(p_batch_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.recall_batch(p_batch_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.receive_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_unit_cost_minor bigint, p_supplier_ref text, p_notes text) TO service_role;


--
-- Name: FUNCTION record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.record_cold_reading(p_location_id uuid, p_temp_c numeric, p_read_at timestamp with time zone, p_source text, p_note text) TO service_role;


--
-- Name: FUNCTION reject_requisition(p_requisition_id uuid, p_note text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.reject_requisition(p_requisition_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.reject_requisition(p_requisition_id uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.reject_requisition(p_requisition_id uuid, p_note text) TO service_role;


--
-- Name: FUNCTION release_batch(p_batch_id uuid, p_reason text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.release_batch(p_batch_id uuid, p_reason text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.release_batch(p_batch_id uuid, p_reason text) TO authenticated;
GRANT ALL ON FUNCTION public.release_batch(p_batch_id uuid, p_reason text) TO service_role;


--
-- Name: FUNCTION release_requisition(p_requisition_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.release_requisition(p_requisition_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.release_requisition(p_requisition_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.release_requisition(p_requisition_id uuid) TO service_role;


--
-- Name: FUNCTION remove_requisition_line(p_line_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.remove_requisition_line(p_line_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.remove_requisition_line(p_line_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.remove_requisition_line(p_line_id uuid) TO service_role;


--
-- Name: FUNCTION reorder_needs(p_facility_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.reorder_needs(p_facility_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.reorder_needs(p_facility_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.reorder_needs(p_facility_id uuid) TO service_role;


--
-- Name: FUNCTION report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone) TO authenticated;
GRANT ALL ON FUNCTION public.report_position(p_trip_id uuid, p_latitude numeric, p_longitude numeric, p_recorded_at timestamp with time zone) TO service_role;


--
-- Name: FUNCTION reset_demo_run(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.reset_demo_run() FROM PUBLIC;
GRANT ALL ON FUNCTION public.reset_demo_run() TO authenticated;
GRANT ALL ON FUNCTION public.reset_demo_run() TO service_role;


--
-- Name: FUNCTION resolve_alert(p_alert_id uuid, p_note text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.resolve_alert(p_alert_id uuid, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.resolve_alert(p_alert_id uuid, p_note text) TO authenticated;
GRANT ALL ON FUNCTION public.resolve_alert(p_alert_id uuid, p_note text) TO service_role;


--
-- Name: FUNCTION run_alert_scan(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.run_alert_scan() FROM PUBLIC;
GRANT ALL ON FUNCTION public.run_alert_scan() TO authenticated;
GRANT ALL ON FUNCTION public.run_alert_scan() TO service_role;


--
-- Name: FUNCTION run_alert_scan_for_tenant(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.run_alert_scan_for_tenant() FROM PUBLIC;
GRANT ALL ON FUNCTION public.run_alert_scan_for_tenant() TO service_role;


--
-- Name: FUNCTION search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer) TO authenticated;
GRANT ALL ON FUNCTION public.search_products(p_query text, p_expiry_band text, p_limit integer, p_offset integer) TO service_role;


--
-- Name: FUNCTION set_product_active(p_id uuid, p_active boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.set_product_active(p_id uuid, p_active boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_product_active(p_id uuid, p_active boolean) TO authenticated;
GRANT ALL ON FUNCTION public.set_product_active(p_id uuid, p_active boolean) TO service_role;


--
-- Name: FUNCTION snapshot_stock(p_snapshot_on date, p_facility_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.snapshot_stock(p_snapshot_on date, p_facility_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.snapshot_stock(p_snapshot_on date, p_facility_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.snapshot_stock(p_snapshot_on date, p_facility_id uuid) TO service_role;


--
-- Name: FUNCTION start_trip(p_trip_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.start_trip(p_trip_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.start_trip(p_trip_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.start_trip(p_trip_id uuid) TO service_role;


--
-- Name: FUNCTION stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.stock_take(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_counted_qty bigint, p_reason_code text, p_notes text) TO service_role;


--
-- Name: FUNCTION submit_requisition(p_requisition_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.submit_requisition(p_requisition_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.submit_requisition(p_requisition_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.submit_requisition(p_requisition_id uuid) TO service_role;


--
-- Name: FUNCTION touch(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.touch() FROM PUBLIC;
GRANT ALL ON FUNCTION public.touch() TO authenticated;
GRANT ALL ON FUNCTION public.touch() TO service_role;


--
-- Name: FUNCTION transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.transfer_stock(p_from_location uuid, p_to_location uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) TO service_role;


--
-- Name: FUNCTION update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) TO authenticated;
GRANT ALL ON FUNCTION public.update_location(p_id uuid, p_code text, p_name_en text, p_name_ar text, p_kind text, p_temp_min_c numeric, p_temp_max_c numeric) TO service_role;


--
-- Name: FUNCTION update_my_notifications(p_expiry boolean, p_deliveries boolean, p_requisitions boolean); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.update_my_notifications(p_expiry boolean, p_deliveries boolean, p_requisitions boolean) TO authenticated;
GRANT ALL ON FUNCTION public.update_my_notifications(p_expiry boolean, p_deliveries boolean, p_requisitions boolean) TO service_role;


--
-- Name: FUNCTION update_my_profile(p_full_name text, p_full_name_ar text, p_phone text, p_locale text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_my_profile(p_full_name text, p_full_name_ar text, p_phone text, p_locale text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.update_my_profile(p_full_name text, p_full_name_ar text, p_phone text, p_locale text) TO authenticated;
GRANT ALL ON FUNCTION public.update_my_profile(p_full_name text, p_full_name_ar text, p_phone text, p_locale text) TO service_role;


--
-- Name: FUNCTION update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_is_active boolean, p_sell_price_minor bigint); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_is_active boolean, p_sell_price_minor bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION public.update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_is_active boolean, p_sell_price_minor bigint) TO authenticated;
GRANT ALL ON FUNCTION public.update_product(p_id uuid, p_sku text, p_name_en text, p_name_ar text, p_generic_name_en text, p_generic_name_ar text, p_brand text, p_form text, p_strength text, p_strength_unit text, p_pack_size integer, p_uom text, p_atc_code text, p_gtin text, p_eda_reg_no text, p_requires_prescription boolean, p_is_controlled boolean, p_is_cold_chain boolean, p_shelf_life_months integer, p_is_active boolean, p_sell_price_minor bigint) TO service_role;


--
-- Name: FUNCTION update_tenant_settings(p_patch jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_tenant_settings(p_patch jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.update_tenant_settings(p_patch jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.update_tenant_settings(p_patch jsonb) TO service_role;


--
-- Name: FUNCTION whoami(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.whoami() FROM PUBLIC;
GRANT ALL ON FUNCTION public.whoami() TO authenticated;
GRANT ALL ON FUNCTION public.whoami() TO service_role;


--
-- Name: FUNCTION write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) TO authenticated;
GRANT ALL ON FUNCTION public.write_off_stock(p_location_id uuid, p_product_id uuid, p_batch_id uuid, p_qty bigint, p_reason_code text, p_notes text) TO service_role;


--
-- Name: TABLE audit_logs; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.audit_logs TO authenticated;


--
-- Name: SEQUENCE audit_logs_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,USAGE ON SEQUENCE public.audit_logs_id_seq TO authenticated;


--
-- Name: TABLE dosage_forms; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.dosage_forms TO authenticated;


--
-- Name: TABLE facilities; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.facilities TO authenticated;


--
-- Name: TABLE invitations; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,DELETE,UPDATE ON TABLE public.invitations TO authenticated;


--
-- Name: TABLE proofs_of_delivery; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.proofs_of_delivery TO authenticated;
GRANT SELECT,DELETE ON TABLE public.proofs_of_delivery TO service_role;


--
-- Name: TABLE requisition_allocations; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.requisition_allocations TO authenticated;
GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.requisition_allocations TO service_role;


--
-- Name: TABLE stock_balances; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.stock_balances TO authenticated;


--
-- Name: TABLE stock_ledger; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.stock_ledger TO authenticated;


--
-- Name: TABLE v_inventory_by_batch; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.v_inventory_by_batch TO authenticated;


--
-- Name: TABLE v_expiry_report; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.v_expiry_report TO authenticated;


--
-- Name: TABLE v_inventory_by_product; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.v_inventory_by_product TO authenticated;


--
-- Name: TABLE v_product_stock_total; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.v_product_stock_total TO authenticated;


--
-- Name: TABLE v_stock_valuation; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT ON TABLE public.v_stock_valuation TO authenticated;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: api; Owner: -
--



--
-- PostgreSQL database dump complete
--

\unrestrict rVjDAQvXMYEzTQ5POP7jLHzqAnY772FKHv5D9CuZdOJW3Ih3mmaqpcOxCSfHXJ8

