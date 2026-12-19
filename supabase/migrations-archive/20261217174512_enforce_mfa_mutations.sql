-- RLS alone does not constrain SECURITY DEFINER writers. Check the original
-- actor before table mutation, including nested ledger/balance/audit writes.
create or replace function private.tenant_admin_requires_mfa()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select (select private.has_role('TENANT_ADMIN'))
     and coalesce((select auth.jwt() ->> 'aal'), '') <> 'aal2'
$$;

comment on function private.tenant_admin_requires_mfa() is
  'An active tenant admin needs exactly aal2 for writes; absent/invalid assurance fails closed. Reads and other roles are unchanged.';

create function private.enforce_tenant_admin_mfa_write()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if (select private.tenant_admin_requires_mfa()) then
    raise exception 'MFA required for tenant admin writes' using errcode = '42501';
  end if;
  return null;
end
$$;

revoke execute on function private.enforce_tenant_admin_mfa_write()
  from public, anon, authenticated;

-- Statement-level checks happen before self-demotion/deactivation and also
-- deny zero-row write attempts. Never exempt definer/trigger/audit execution.
do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles', 'tenants', 'invitations', 'audit_logs',
    'facilities', 'storage_locations', 'products', 'batches', 'alert_events',
    'stock_ledger', 'stock_balances', 'requisitions', 'requisition_lines',
    'vehicles', 'trips', 'delivery_stops', 'proofs_of_delivery',
    'live_positions', 'reorder_policies', 'stock_daily_snapshots',
    'cold_chain_readings', 'requisition_allocations', 'delivery_returns',
    'dosage_forms'
  ] loop
    execute format(
      'create trigger tenant_admin_mfa_write_guard before insert or update or delete '
      'on public.%I for each statement execute function private.enforce_tenant_admin_mfa_write()',
      t
    );
  end loop;
end
$$;

-- These maintenance functions clear/replace claims. They must never turn an
-- authenticated caller into a machine with manufactured aal2.
do $$
declare
  f record;
begin
  for f in
    select p.oid
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('api', 'public')
      and p.proname in (
        'ci_seed_fixture', 'ci_teardown_fixture', 'ci_run_alert_scan',
        'run_alert_scan_for_tenant'
      )
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.oid::regprocedure);
    execute format('grant execute on function %s to service_role', f.oid::regprocedure);
  end loop;
end
$$;

notify pgrst, 'reload schema';
