-- The direct-write policies mirror the draft-owner RPC but not its product
-- check: a line could point at another tenant's product, or an inactive one,
-- while api.add_requisition_line refuses both. Mirror it on the table path.
drop policy if exists "lines follow their draft" on public.requisition_lines;
create policy "lines follow their draft"
  on public.requisition_lines for insert
  to authenticated
  with check (
    tenant_id = (select private.current_tenant_id())
    and (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'PHARMACY_MANAGER'))
    and exists (
      select 1 from public.requisitions r
      where r.id = requisition_id
        and r.tenant_id = (select private.current_tenant_id())
        and r.status = 'DRAFT'
        and r.requested_by = (select auth.uid())
    )
    and exists (
      select 1 from public.products p
      where p.id = product_id
        and p.tenant_id = (select private.current_tenant_id())
        and p.is_active
    )
  );

drop policy if exists "draft lines are editable" on public.requisition_lines;
create policy "draft lines are editable"
  on public.requisition_lines for update
  to authenticated
  using (
    tenant_id = (select private.current_tenant_id())
    and (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'PHARMACY_MANAGER'))
    and exists (
      select 1 from public.requisitions r
      where r.id = requisition_id
        and r.tenant_id = (select private.current_tenant_id())
        and r.status = 'DRAFT'
        and r.requested_by = (select auth.uid())
    )
  )
  with check (
    tenant_id = (select private.current_tenant_id())
    and exists (
      select 1 from public.requisitions r
      where r.id = requisition_id
        and r.tenant_id = (select private.current_tenant_id())
        and r.status = 'DRAFT'
        and r.requested_by = (select auth.uid())
    )
    and exists (
      select 1 from public.products p
      where p.id = product_id
        and p.tenant_id = (select private.current_tenant_id())
        and p.is_active
    )
  );

notify pgrst, 'reload schema';
