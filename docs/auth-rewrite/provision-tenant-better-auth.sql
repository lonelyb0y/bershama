-- patch api.provision_tenant() to source the caller email from Better Auth's user table.
-- Generated from pg_get_functiondef on the rehearsal branch, one lookup changed:
--   auth.users u where u.id = v_uid  ->  public."user" u where u.id = v_uid

CREATE OR REPLACE FUNCTION api.provision_tenant(p_org_name text, p_full_name text, p_country_code text DEFAULT 'EG'::text, p_timezone text DEFAULT 'Africa/Cairo'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid       uuid := auth.uid();
  v_email     text;
  v_slug_base text;
  v_slug      text;
  v_tenant_id uuid;
  v_attempt   int := 0;
begin
  -- 1. Signed in, and signed in as a real person.
  if v_uid is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;

  select u.email into v_email from public."user" u where u.id = v_uid;

  -- A null email means the Better Auth user row is missing or has no address.
  -- Refusing is right: without an address there is nothing to invite later and
  -- nothing to recover an account with.
  if v_email is null then
    raise exception 'account has no email address; cannot provision' using errcode = '42501';
  end if;

  -- 2. One organisation per person, once.
  --
  -- Checked before anything is written. Without this, the function is a "create a tenant"
  -- endpoint that any signed-in user could call in a loop, manufacturing unlimited tenants
  -- on someone else's infrastructure.
  if exists (select 1 from public.profiles p where p.id = v_uid) then
    raise exception 'already belongs to an organisation'
      using errcode = '42501',
            hint = 'To join another organisation, ask an administrator for an invitation.';
  end if;

  -- 3. Validate what a human typed.
  p_org_name  := left(btrim(coalesce(p_org_name, '')), 160);
  p_full_name := left(btrim(coalesce(p_full_name, '')), 120);

  if length(p_org_name) < 2 then
    raise exception 'organisation name is required' using errcode = '22023';
  end if;
  if length(p_full_name) < 2 then
    raise exception 'your name is required' using errcode = '22023';
  end if;

  -- Validated BEFORE any truncation. Truncating first would accept 'EGYPT' by silently
  -- turning it into 'EG', shipping the caller to the wrong currency jurisdiction without
  -- telling it. The assertion in self_serve_signup.test.sql that caught this is why.
  p_country_code := upper(btrim(coalesce(p_country_code, 'EG')));
  if p_country_code !~ '^[A-Z]{2}$' then
    raise exception 'country code must be two letters' using errcode = '22023';
  end if;

  p_timezone := coalesce(nullif(btrim(p_timezone), ''), 'Africa/Cairo');

  -- 4. A slug that satisfies the CHECK and does not collide.
  --
  -- tenants.slug must match ^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]$, so anything not a lowercase
  -- letter or digit collapses to a hyphen. An Arabic or Chinese organisation name
  -- therefore slugifies to nothing, which is exactly why the fallback exists.
  v_slug_base := trim(both '-' from
    regexp_replace(lower(p_org_name), '[^a-z0-9]+', '-', 'g'));

  if length(v_slug_base) < 3 then
    v_slug_base := 'org';
  end if;
  v_slug_base := left(v_slug_base, 55);

  loop
    v_slug := v_slug_base
      || case when v_attempt = 0 then '' else '-' || v_attempt::text end;

    exit when not exists (select 1 from public.tenants t where t.slug = v_slug);

    v_attempt := v_attempt + 1;
    if v_attempt > 200 then
      raise exception 'could not derive a unique organisation slug' using errcode = '40001';
    end if;
  end loop;

  -- 5. Create it.
  --
  -- SECURITY DEFINER, so RLS is bypassed by design: the caller has no tenant, and that is
  -- the situation being resolved. The caller supplies no tenant_id, no role and no
  -- currency -- those come from a fresh uuid and constants, never from the request.
  insert into public.tenants (
    slug, name_en, country_code, currency_code, vat_rate, timezone, locale_default
  )
  values (v_slug, p_org_name, p_country_code, 'EGP', 0, p_timezone, 'en')
  returning id into v_tenant_id;

  insert into public.profiles (id, tenant_id, role, full_name, is_active, locale)
  values (v_uid, v_tenant_id, 'TENANT_ADMIN', p_full_name, true, 'en');

  return v_tenant_id;
end;
$function$

