-- Tenant-defined dosage forms (migration 0084).
--
-- Ordinary tenant catalogue data: any member reads it, warehouse-capable roles
-- write it, and a product can only reference a form from its own tenant --
-- through the RPC and through a direct table write alike.

begin;

select plan(21);

insert into public.tenants (id, slug, name_en, currency_code, vat_rate, timezone)
values
  ('66666666-0000-4000-8000-000000000001', 'dosage-a', 'Dosage A', 'EGP', 0.14, 'Africa/Cairo'),
  ('66666666-0000-4000-8000-000000000002', 'dosage-b', 'Dosage B', 'EGP', 0.14, 'Africa/Cairo');

insert into auth.users (id, email, aud, role)
values
  ('66666666-0000-4000-8000-000000000011', 'manager-a@dosage.local', 'authenticated', 'authenticated'),
  ('66666666-0000-4000-8000-000000000012', 'pharmacist-a@dosage.local', 'authenticated', 'authenticated'),
  ('66666666-0000-4000-8000-000000000013', 'manager-b@dosage.local', 'authenticated', 'authenticated');

insert into public.profiles (id, tenant_id, full_name, role, is_active)
values
  ('66666666-0000-4000-8000-000000000011', '66666666-0000-4000-8000-000000000001', 'Manager A', 'WAREHOUSE_MANAGER', true),
  ('66666666-0000-4000-8000-000000000012', '66666666-0000-4000-8000-000000000001', 'Pharmacist A', 'PHARMACY_MANAGER', true),
  ('66666666-0000-4000-8000-000000000013', '66666666-0000-4000-8000-000000000002', 'Manager B', 'WAREHOUSE_MANAGER', true);

set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000011';
set role authenticated;

-- ── a manager adds a form; tenant_id is never the caller's to choose ─────────

select lives_ok(
  $$insert into public.dosage_forms (code, name_en, name_ar)
    values ('EFF', 'Effervescent', 'فوار')$$,
  'a warehouse manager adds a dosage form'
);

select is(
  (select tenant_id from public.dosage_forms where code = 'EFF'),
  '66666666-0000-4000-8000-000000000001'::uuid,
  'tenant_id was filled from the session, not supplied'
);

-- ── a non-manager reads but cannot write ─────────────────────────────────────

set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000012';

select throws_ok(
  $$insert into public.dosage_forms (code, name_en, name_ar)
    values ('CAP', 'Capsule', 'كبسول')$$,
  '42501', null,
  'a pharmacy manager cannot add a dosage form'
);

update public.dosage_forms set name_en = 'hijacked' where code = 'EFF';

select is(
  (select name_en from public.dosage_forms where code = 'EFF'),
  'Effervescent',
  'a pharmacy manager update changes nothing'
);

-- ── tenant isolation ────────────────────────────────────────────────────────

set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000013';

select is_empty(
  $$select id from public.dosage_forms where code = 'EFF'$$,
  'tenant B cannot see tenant A''s forms'
);

select throws_ok(
  $$insert into public.dosage_forms (tenant_id, code, name_en, name_ar)
    values ('66666666-0000-4000-8000-000000000001', 'X', 'X', 'X')$$,
  '42501', null,
  'tenant B cannot write into tenant A'
);

select lives_ok(
  $$insert into public.dosage_forms (id, code, name_en, name_ar)
    values ('66666666-0000-4000-8000-0000000000b1', 'B-ONLY', 'B only', 'ب فقط')$$,
  'tenant B adds its own form'
);

-- ── the RPC accepts only the caller's active forms ──────────────────────────

set local request.jwt.claim.sub = '66666666-0000-4000-8000-000000000011';

select lives_ok(
  $$select api.create_product(
      p_sku            => 'DF-1',
      p_name_en        => 'Form One',
      p_name_ar        => 'شكل واحد',
      p_form           => 'TABLET',
      p_strength       => '10',
      p_pack_size      => 1,
      p_dosage_form_id => (select id from public.dosage_forms where code = 'EFF')
    )$$,
  'api.create_product accepts a dosage form of the caller tenant'
);

select is(
  (select dosage_form_id from public.products where sku = 'DF-1'),
  (select id from public.dosage_forms where code = 'EFF'),
  'the product stored the chosen form'
);

select throws_ok(
  $$select api.create_product(
      p_sku            => 'DF-X',
      p_name_en        => 'Cross',
      p_name_ar        => 'عبر',
      p_form           => 'TABLET',
      p_strength       => '10',
      p_dosage_form_id => '66666666-0000-4000-8000-0000000000b1'
    )$$,
  '22023', null,
  'a form from another tenant is refused by the RPC'
);

-- Full replace, like every other argument: omitting it clears it.
select lives_ok(
  $$select api.update_product(
      p_id      => (select id from public.products where sku = 'DF-1'),
      p_sku     => 'DF-1',
      p_name_en => 'Form One',
      p_name_ar => 'شكل واحد',
      p_strength => '10'
    )$$,
  'api.update_product runs without the form argument'
);

select is(
  (select dosage_form_id from public.products where sku = 'DF-1'),
  null::uuid,
  'omitting the form on update clears it'
);

-- The composite FK is the guard for every direct write path, not just the RPC.
select throws_ok(
  $$insert into public.products (sku, name_en, name_ar, form, strength, dosage_form_id)
    values ('DF-FK', 'FK', 'اف كي', 'TABLET', '10',
            '66666666-0000-4000-8000-0000000000b1')$$,
  '23503', null,
  'a direct product write cannot reference another tenant''s form'
);

select lives_ok(
  $$select api.update_product(
      p_id => (select id from public.products where sku = 'DF-1'),
      p_sku => 'DF-1', p_name_en => 'Form One', p_name_ar => 'شكل واحد',
      p_strength => '10',
      p_dosage_form_id => (select id from public.dosage_forms where code = 'EFF')
    )$$,
  'an existing product can choose an active form'
);

select api.create_product(
  p_sku => 'DF-2', p_name_en => 'Form Two', p_name_ar => 'شكل اثنان', p_strength => '20'
);

update public.dosage_forms set is_active = false where code = 'EFF';

select throws_ok(
  $$select api.create_product(
      p_sku            => 'DF-INACTIVE',
      p_name_en        => 'Inactive',
      p_name_ar        => 'غير مفعل',
      p_form           => 'TABLET',
      p_strength       => '10',
      p_dosage_form_id => (select id from public.dosage_forms where code = 'EFF')
    )$$,
  '22023', null,
  'an inactive form is refused by the RPC'
);

select lives_ok(
  $$select api.update_product(
      p_id => (select id from public.products where sku = 'DF-1'),
      p_sku => 'DF-1', p_name_en => 'Form One Renamed', p_name_ar => 'شكل واحد',
      p_strength => '10',
      p_dosage_form_id => (select id from public.dosage_forms where code = 'EFF')
    )$$,
  'an unrelated edit may preserve the existing inactive form'
);

select is(
  (select dosage_form_id from public.products where sku = 'DF-1'),
  (select id from public.dosage_forms where code = 'EFF'),
  'the inactive form remains referenced after the edit'
);

select throws_ok(
  $$select api.update_product(
      p_id => (select id from public.products where sku = 'DF-2'),
      p_sku => 'DF-2', p_name_en => 'Form Two', p_name_ar => 'شكل اثنان',
      p_strength => '20',
      p_dosage_form_id => (select id from public.dosage_forms where code = 'EFF')
    )$$,
  '22023', null,
  'an unrelated product cannot newly choose an inactive form'
);

-- ── a tenant delete still cascades ──────────────────────────────────────────
--
-- products references dosage_forms with NO ACTION on purpose: the tenant
-- cascade must remove both in one statement, and RESTRICT could fire first.

reset role;

-- Test fixture cleanup only: the append-only audit guard deliberately prevents
-- tenant erasure. Disable it transaction-locally; rollback restores the guard.
alter table public.audit_logs disable trigger audit_logs_immutable;

select lives_ok(
  $$delete from public.tenants where id = '66666666-0000-4000-8000-000000000001'$$,
  'deleting a tenant cascades past products and dosage forms'
);

select is_empty(
  $$select id from public.products where tenant_id = '66666666-0000-4000-8000-000000000001'$$,
  'the tenant deletion removed the product that still referenced its form'
);

select is_empty(
  $$select id from public.dosage_forms where tenant_id = '66666666-0000-4000-8000-000000000001'$$,
  'the tenant deletion removed its referenced form'
);

select * from finish();

rollback;
