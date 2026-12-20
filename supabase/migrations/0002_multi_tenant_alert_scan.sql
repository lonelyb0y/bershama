-- ============================================================================
-- Multi-tenant nightly alert scan.
--
-- api.run_alert_scan_for_tenant() used to impersonate one constant demo tenant
-- (11111111-...-0001). Production has no demo tenant -- tenants there are real
-- organisations -- so the Vercel cron job failed with "no tenant for the current
-- session" while the stock snapshot in the same request succeeded. Demo
-- accounts are for tests only; production must never depend on one.
--
-- The scan now iterates every tenant and impersonates one active manager in
-- each, which is the same mechanism the single-tenant version used. Tenants
-- with no active TENANT_ADMIN / WAREHOUSE_MANAGER are skipped, not fatal: a
-- tenant that cannot run the scan must not stop the others.
--
-- api.run_alert_scan() is untouched and remains the single implementation of
-- what counts as an alert. This wrapper only decides whose session to run it in.
--
-- SECURITY DEFINER, service_role only. It is a machine job with no user
-- session; a signed-in user must not be able to raise alerts in other tenants.
-- ============================================================================

create or replace function api.run_alert_scan_for_tenant()
returns table(raised integer, skipped integer)
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_role    private.app_role;
  v_tenant  record;
  v_result  record;
  v_raised  integer := 0;
  v_skipped integer := 0;
begin
  -- service_role has no profile, so both checks are null for it. A deactivated
  -- user also has a null current_role(), which is why auth.uid() is checked too:
  -- "no user" means no user, not "no role lookup happened to succeed".
  v_role := private.current_role();
  if v_role is not null or (select auth.uid()) is not null then
    raise exception 'only the service role may run the nightly alert scan'
      using errcode = '42501';
  end if;

  for v_tenant in
    select t.id as tenant_id,
           (
             select p.id
               from public.profiles p
              where p.tenant_id = t.id
                and p.is_active
                and p.role in ('TENANT_ADMIN', 'WAREHOUSE_MANAGER')
              order by (p.role = 'TENANT_ADMIN') desc, p.created_at, p.id
              limit 1
           ) as profile_id
      from public.tenants t
     order by t.id
  loop
    if v_tenant.profile_id is null then
      raise notice 'alert scan: tenant % has no active manager; skipped', v_tenant.tenant_id;
      continue;
    end if;

    -- Scoped to this transaction and this tenant; overwritten each iteration
    -- and cleared at the end so no impersonation survives the function.
    perform set_config('request.jwt.claims', json_build_object(
      'sub', v_tenant.profile_id::text,
      -- aal2 so the MFA restrictive policies do not block the job's own
      -- writes. This is a machine, not a session that skipped a factor.
      'aal', 'aal2',
      'role', 'authenticated'
    )::text, true);

    select * into v_result from api.run_alert_scan();
    v_raised  := v_raised  + coalesce(v_result.raised, 0);
    v_skipped := v_skipped + coalesce(v_result.skipped, 0);
  end loop;

  perform set_config('request.jwt.claims', '{}', true);

  raised  := v_raised;
  skipped := v_skipped;
  return next;
end;
$$;

comment on function api.run_alert_scan_for_tenant() is
  'Nightly alert scan for every tenant, for a scheduler that has no user session. Impersonates one active manager per tenant and delegates to api.run_alert_scan(), so the scan itself has a single implementation. Skips tenants without an active manager. Service role only.';

-- `create or replace` keeps the old ACL, and production was restored with broad
-- EXECUTE grants on api functions, so revoking PUBLIC alone is not enough.
revoke all on function api.run_alert_scan_for_tenant() from public, anon, authenticated;
grant execute on function api.run_alert_scan_for_tenant() to service_role;
