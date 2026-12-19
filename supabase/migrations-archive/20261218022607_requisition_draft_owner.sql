-- Adding a line must respect the same draft ownership as removing/submitting.
create or replace function api.add_requisition_line(
  p_requisition_id uuid,
  p_product_id uuid,
  p_qty_requested integer
)
returns public.requisition_lines
language plpgsql security definer
set search_path = ''
as $$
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
  where r.id = p_requisition_id and r.tenant_id = v_tenant;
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

notify pgrst, 'reload schema';
