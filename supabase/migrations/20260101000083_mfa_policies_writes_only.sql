-- ============================================================================
-- Fix migration 74: the MFA restrictive policies must gate writes only.
--
-- Migration 74 created them `for all`, believing (per its own comment) that
-- select "is not restricted". PostgreSQL disagrees: a RESTRICTIVE policy
-- declared FOR ALL is ANDed into SELECT as well. Where GoTrue emits an `aal`
-- claim (hosted Supabase always does), a TENANT_ADMIN at aal1 therefore lost
-- every read on the eight tables -- including their own profile row, which
-- api.whoami() (security invoker) needs to build a session. getSession()
-- returned null, the console bounced the admin to /login in a loop, and the
-- admin could not reach any page (account settings included) at which MFA
-- could be enrolled. Stacks that emit no `aal` claim hit the function's
-- tolerant default and never saw it, which is how it shipped.
--
-- Drop the FOR ALL policies and recreate them per write command, which is
-- what 74 intended: INSERT (with check), UPDATE (using + with check),
-- DELETE (using). Reads stay governed by the existing permissive policies.
-- ============================================================================

do $$
declare
  t text;
begin
  foreach t in array array[
    'alert_events',
    'facilities',
    'invitations',
    'products',
    'profiles',
    'requisition_lines',
    'requisitions',
    'storage_locations'
  ] loop
    execute format(
      'drop policy if exists "mfa required for tenant admin" on public.%I', t);

    execute format(
      'create policy "mfa required for tenant admin write" '
      'on public.%I as restrictive for insert to authenticated '
      'with check (not private.tenant_admin_requires_mfa())',
      t);

    execute format(
      'create policy "mfa required for tenant admin update" '
      'on public.%I as restrictive for update to authenticated '
      'using (not private.tenant_admin_requires_mfa()) '
      'with check (not private.tenant_admin_requires_mfa())',
      t);

    execute format(
      'create policy "mfa required for tenant admin delete" '
      'on public.%I as restrictive for delete to authenticated '
      'using (not private.tenant_admin_requires_mfa())',
      t);
  end loop;
end
$$;
