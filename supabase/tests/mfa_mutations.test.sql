-- AAL is checked at the mutation boundary, including SECURITY DEFINER writes.
begin;
select plan(18);

insert into public.tenants (id, slug, name_en)
values ('88888888-0000-4000-8000-000000000001', 'mfa-mutations-test', 'MFA Test');
insert into auth.users (id, email, aud, role)
values
  ('88888888-0000-4000-8000-000000000011', 'admin@mfa-mutations.local', 'authenticated', 'authenticated'),
  ('88888888-0000-4000-8000-000000000012', 'warehouse@mfa-mutations.local', 'authenticated', 'authenticated');
insert into public.profiles (id, tenant_id, full_name, role, is_active)
values
  ('88888888-0000-4000-8000-000000000011', '88888888-0000-4000-8000-000000000001', 'MFA Admin', 'TENANT_ADMIN', true),
  ('88888888-0000-4000-8000-000000000012', '88888888-0000-4000-8000-000000000001', 'MFA Warehouse', 'WAREHOUSE_MANAGER', true);

select is_empty(
  $$select c.relname
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p') and c.relrowsecurity
      and not exists (
        select 1 from pg_trigger t
        where t.tgrelid = c.oid and t.tgname = 'tenant_admin_mfa_write_guard'
          and t.tgenabled = 'O' and (t.tgtype::integer & 30) = 30
          and (t.tgtype::integer & 1) = 0
      )$$,
  'every RLS-protected application table checks MFA before all write statements'
);

select is_empty(
  $$select n.nspname || '.' || p.proname
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('api', 'public')
      and p.proname in ('ci_seed_fixture', 'ci_teardown_fixture', 'ci_run_alert_scan', 'run_alert_scan_for_tenant')
      and (has_function_privilege('authenticated', p.oid, 'execute')
           or has_function_privilege('anon', p.oid, 'execute'))$$,
  'clients cannot execute maintenance functions that rewrite claims or destroy fixtures'
);

select is_empty(
  $$select n.nspname || '.' || p.proname
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('api', 'public')
      and p.proname in ('ci_seed_fixture', 'ci_teardown_fixture', 'ci_run_alert_scan', 'run_alert_scan_for_tenant')
      and not has_function_privilege('service_role', p.oid, 'execute')$$,
  'the service role retains the maintenance functions'
);

set local request.jwt.claim.sub = '88888888-0000-4000-8000-000000000011';
set local request.jwt.claims = '{"sub":"88888888-0000-4000-8000-000000000011","aal":"aal1","role":"authenticated"}';
set local role authenticated;

select is(
  (select full_name::text from public.profiles where id = (select auth.uid())),
  'MFA Admin'::text,
  'an aal1 admin can still read their own profile'
);
select is(
  (select count(*) from api.whoami()), 1::bigint,
  'an aal1 admin can still resolve their session'
);
select throws_ok(
  $$insert into public.dosage_forms (code, name_en, name_ar) values ('NO', 'No', 'لا')$$,
  '42501', null, 'aal1 cannot directly create a dosage form'
);
select throws_ok(
  $$select api.create_product('MFA-NO', 'No', 'لا', p_strength => '10')$$,
  '42501', null, 'aal1 cannot bypass MFA through a SECURITY DEFINER product RPC'
);
select throws_ok(
  $$select api.update_my_profile(p_full_name => 'Changed')$$,
  '42501', null, 'aal1 cannot change a profile through its RPC'
);
select throws_ok(
  $$select api.update_tenant_settings('{"name_en":"Changed"}'::jsonb)$$,
  '42501', null, 'aal1 cannot change tenant settings through their RPC'
);
select throws_ok(
  $$update public.profiles set is_active = false where id = (select auth.uid())$$,
  '42501', null, 'an admin cannot deactivate their identity to evade the MFA guard'
);
select is(
  (select full_name::text from public.profiles where id = (select auth.uid())),
  'MFA Admin'::text, 'denied mutations leave the profile unchanged'
);
select is(
  (select count(*) from public.products), 0::bigint,
  'denied RPCs leave no partially inserted product'
);

set local request.jwt.claims = '{"sub":"88888888-0000-4000-8000-000000000011","role":"authenticated"}';
select throws_ok(
  $$select api.create_product('MFA-MISSING', 'No', 'لا', p_strength => '10')$$,
  '42501', null, 'an admin token without an aal claim fails closed'
);
set local request.jwt.claims = '{"sub":"88888888-0000-4000-8000-000000000011","aal":"unknown","role":"authenticated"}';
select throws_ok(
  $$select api.create_product('MFA-UNKNOWN', 'No', 'لا', p_strength => '10')$$,
  '42501', null, 'an unrecognized assurance level fails closed'
);
set local request.jwt.claims = '{"sub":"88888888-0000-4000-8000-000000000011","aal":"aal2","role":"authenticated"}';
select lives_ok(
  $$select api.create_product('MFA-YES', 'Yes', 'نعم', p_strength => '10')$$,
  'an aal2 admin can create a product through the same RPC'
);
select lives_ok(
  $$insert into public.dosage_forms (code, name_en, name_ar) values ('YES', 'Yes', 'نعم')$$,
  'an aal2 admin can directly create a dosage form'
);

set local request.jwt.claim.sub = '88888888-0000-4000-8000-000000000012';
set local request.jwt.claims = '{"sub":"88888888-0000-4000-8000-000000000012","aal":"aal1","role":"authenticated"}';
select lives_ok(
  $$select api.create_product('WAREHOUSE-YES', 'Warehouse', 'مستودع', p_strength => '10')$$,
  'an ordinary warehouse role retains its existing write access'
);

reset role;
set local request.jwt.claim.sub = '';
set local request.jwt.claims = '{}';
select lives_ok(
  $$insert into public.dosage_forms (tenant_id, code, name_en, name_ar)
    values ('88888888-0000-4000-8000-000000000001', 'SERVICE', 'Service', 'خدمة')$$,
  'sessionless maintenance retains its existing access'
);

select * from finish();
rollback;
