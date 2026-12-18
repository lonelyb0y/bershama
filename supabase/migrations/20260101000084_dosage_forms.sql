-- Tenant-defined dosage forms.
--
-- products.form is a global enum: it keeps reporting stable, but a pharmacy
-- cannot add "Effervescent" without a migration. This adds a tenant-scoped
-- lookup beside it rather than converting the column -- every existing value,
-- view and consumer keeps working, and the enum stays the report key.
--
-- products.dosage_form_id is the tenant's own classification. NULL means "use
-- the legacy enum only".

create table public.dosage_forms (
  id         uuid primary key default gen_random_uuid(),
  tenant_id  uuid not null references public.tenants (id) on delete cascade,

  -- Stable short code, unique per tenant. Auto-derived by the app from the
  -- English name, and never shown as the primary label.
  code       text not null check (code ~ '^[A-Z0-9][A-Z0-9._-]{1,23}$'),

  name_en    text not null check (length(btrim(name_en)) > 0),
  name_ar    text not null check (length(btrim(name_ar)) > 0),

  -- Deactivated rather than deleted: a product may reference it.
  is_active  boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  unique (tenant_id, code),
  -- Target for the composite FK below, so a product can never reference
  -- another tenant's form even through a direct table write.
  unique (tenant_id, id)
);

comment on table public.dosage_forms is
  'A dosage form a tenant defined at runtime. products.form stays the legacy enum for reporting; products.dosage_form_id references this.';

create trigger dosage_forms_touch_updated_at
  before update on public.dosage_forms
  for each row execute function private.touch_updated_at();

create trigger dosage_forms_enforce_tenant
  before insert or update of tenant_id on public.dosage_forms
  for each row execute function private.assert_single_tenant();

create trigger dosage_forms_audit
  after insert or update on public.dosage_forms
  for each row execute function private.audit_row_change();

revoke all on table public.dosage_forms from anon, authenticated;
grant select, insert, update on table public.dosage_forms to authenticated;

alter table public.dosage_forms enable row level security;

create policy "read tenant dosage forms"
  on public.dosage_forms for select
  to authenticated
  using (tenant_id = (select private.current_tenant_id()));

create policy "managers create dosage forms"
  on public.dosage_forms for insert
  to authenticated
  with check (
    tenant_id = (select private.current_tenant_id())
    and (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER'))
  );

create policy "managers update dosage forms"
  on public.dosage_forms for update
  to authenticated
  using (
    tenant_id = (select private.current_tenant_id())
    and (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER'))
  )
  with check (
    tenant_id = (select private.current_tenant_id())
    and (select private.has_role('TENANT_ADMIN', 'WAREHOUSE_MANAGER'))
  );

-- NO ACTION (the default) is deliberate: deleting a tenant cascades to both
-- products and dosage_forms in one statement, and NO ACTION is checked at the
-- end of it. RESTRICT could fire before the product rows are gone.
alter table public.products
  add column dosage_form_id uuid,
  add constraint products_dosage_form_fk
    foreign key (tenant_id, dosage_form_id)
    references public.dosage_forms (tenant_id, id);

comment on column public.products.dosage_form_id is
  'The tenant-defined dosage form, when one was chosen. NULL falls back to the legacy form enum.';

create index products_dosage_form_idx
  on public.products (tenant_id, dosage_form_id)
  where dosage_form_id is not null;

-- ── write RPCs ──────────────────────────────────────────────────────────────
--
-- The new argument is trailing and defaulted, so old callers keep working;
-- the old overloads are dropped in this same transaction (as in 0059).

create or replace function api.create_product(
  p_sku text,
  p_name_en text,
  p_name_ar text,
  p_generic_name_en text default null,
  p_generic_name_ar text default null,
  p_brand text default null,
  p_form text default null,
  p_strength text default null,
  p_strength_unit text default null,
  p_pack_size integer default null,
  p_uom text default null,
  p_atc_code text default null,
  p_gtin text default null,
  p_eda_reg_no text default null,
  p_requires_prescription boolean default false,
  p_is_controlled boolean default false,
  p_is_cold_chain boolean default false,
  p_shelf_life_months integer default null,
  p_sell_price_minor bigint default 0,
  p_dosage_form_id uuid default null
)
returns public.products
language plpgsql
security definer
set search_path = ''
as $$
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

create or replace function api.update_product(
  p_id uuid,
  p_sku text,
  p_name_en text,
  p_name_ar text,
  p_generic_name_en text default null,
  p_generic_name_ar text default null,
  p_brand text default null,
  p_form text default null,
  p_strength text default null,
  p_strength_unit text default null,
  p_pack_size integer default null,
  p_uom text default null,
  p_atc_code text default null,
  p_gtin text default null,
  p_eda_reg_no text default null,
  p_requires_prescription boolean default false,
  p_is_controlled boolean default false,
  p_is_cold_chain boolean default false,
  p_shelf_life_months integer default null,
  p_is_active boolean default null,
  p_sell_price_minor bigint default null,
  p_dosage_form_id uuid default null
)
returns public.products
language plpgsql
security definer
set search_path = ''
as $$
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

grant execute on function api.create_product(text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, bigint, uuid) to authenticated, service_role;
grant execute on function api.update_product(uuid, text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, boolean, bigint, uuid) to authenticated, service_role;
revoke execute on function api.create_product(text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, bigint, uuid) from public;
revoke execute on function api.create_product(text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, bigint, uuid) from anon;
revoke execute on function api.update_product(uuid, text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, boolean, bigint, uuid) from public;
revoke execute on function api.update_product(uuid, text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, boolean, bigint, uuid) from anon;
drop function if exists api.create_product(text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, bigint);
drop function if exists api.update_product(uuid, text, text, text, text, text, text, text, text, text, integer, text, text, text, text, boolean, boolean, boolean, integer, boolean, bigint);

notify pgrst, 'reload schema';
