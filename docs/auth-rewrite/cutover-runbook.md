# Phase 6 cutover runbook: Supabase → Better Auth + Neon + R2

Status: **prepared and rehearsed 2026-12-19; not executed.** No production switch
happens without the owner's explicit go-ahead. The authoritative plan is
`REWRITE-PLAN.md` (phases 6-7); this file is the procedure.

Owner / go-no-go: **Taha**. Single writer during the window: one operator.

## Environment facts (verified 2026-12-19)

| Thing | Fact |
| --- | --- |
| Neon project | `Bershama` `gentle-art-44106754`, AWS `eu-central-1`, PG 18 |
| Neon branches | `production` `br-damp-resonance-bgz7uzhf` (default, **empty**: 0 tables), `rehearsal` `br-soft-field-bgerrpto`, `auth-rehearsal` `br-tiny-credit-bgqjp3dk` |
| Neon roles on production branch | only `neondb_owner` + built-ins. **Missing: `anon`, `authenticated`, `authenticator`, `service_role`** |
| Neon extensions on production branch | `plpgsql` only; the dump creates the rest |
| Vercel | team `S1mpll3's` `team_mx8QVTtGt8HvIRUmLj13OouJ`, project `bershama` `prj_1jzVWyHBgYvlVG2jQ5Dp4dBvMAkh`, functions `fra1` |
| Vercel env today | all Supabase (`NEXT_PUBLIC_SUPABASE_*`, `SUPABASE_*`, `POSTGRES_*`) + recaptcha/maps/Gemini/`BETTER_AUTH_API_KEY`. **No `DATABASE_URL`, `BETTER_AUTH_SECRET`, `BETTER_AUTH_URL` or `R2_*`** |
| Supabase production | `kswdttkwtqqlabcjsgcy`, `eu-central-1`. Direct host is IPv6-only; from this machine reach it through the IPv4 pooler (`aws-0-eu-central-1.pooler.supabase.com:5432`, session mode) |
| Production baseline (from the 2026-12-19 dump) | 24 public tables, 3 tenants, 5 profiles, 2 products, 8 auth users, 0 requisitions, 2 stock_ledger rows |
| Local env | `.env.local` points `DATABASE_URL`/`DIRECT_URL` at the **rehearsal** branch (`NEON_BRANCH=rehearsal`); Better Auth and R2 variables present |

## Rehearsal evidence (2026-12-19, no production writes)

1. **DB-backed suites on the rehearsal branch** (`apps/web`):
   `auth.integration`, `db-session`, `api/rpc.integration`, `app/pages.integration`
   → **4 files / 7 tests passed** (sign-in incl. imported bcrypt hash, session
   claims, RLS via `withSession`, every ported page).
2. **MFA cycle over HTTP against the dev server** (throwaway user, then deleted):
   sign-up → TOTP enable (10 backup codes) → verify → sign-out → sign-in returns
   `twoFactorRedirect` → verify → disable → plain sign-in. All 200.
3. **Dump/restore/count check** (rehearsal branch → scratch DB on the same
   branch): `pg_dump -Fc --no-owner --no-privileges` → `pg_restore` exit 0, zero
   errors, **56/56 tables and 603 rows identical**, scratch DB dropped.
4. **Production dump taken read-only** (0.9 MB, scratch only, never committed)
   and restored. Counts match the baseline above. Exactly 5 non-fatal restore
   errors, all Supabase-only: `supabase_vault` extension (x2), `vault.secrets`
   COPY (the table is **empty**), and two `realtime.list_changes*` functions
   that set `log_min_messages`. No app data is lost.
5. **Full dress rehearsal**: production dump → scratch DB → the post-restore SQL
   sequence below → counts (`user` 8, `profiles` 5, `tenants` 3, FK retargeted)
   → the same 4 DB-backed suites **green**.

## Procedure

Variables (values never typed in chat or committed; export them in the shell):

```bash
export PROD_SUPABASE_PG='...'   # pooler session URL for kswdttkwtqqlabcjsgcy
export NEON_PROD_DIRECT='...'   # Neon production branch, direct (neondb_owner)
export NEON_PROD_POOLED='...'   # Neon production branch, pooled
```

### Gate 0 - owner go-ahead

Owner approves the window and the rollback rule (§ Rollback). Announce a
maintenance window: the app is read-only or erroring while writes are frozen.

### Step 1 - pre-flight (5 min)

- [ ] `git status` clean in the worktree; deployed commit recorded (`git rev-parse HEAD`).
- [ ] Record the current Vercel production deployment id (`vercel ls --prod`) for rollback.
- [ ] Fresh backup right before the freeze: `scripts/backup.sh --encrypt`
      (independent JSON/REST backup) **or** a fresh `pg_dump` as in Step 3.
- [ ] Neon production branch reachable; `NEON_PROD_DIRECT`/`NEON_PROD_POOLED` exported.
- [ ] Owner confirms all seven role accounts can sign in on production today.

### Step 2 - freeze writes on Supabase

```bash
psql "$PROD_SUPABASE_PG" -v ON_ERROR_STOP=1 <<'SQL'
begin;
revoke insert, update, delete on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema api from anon, authenticated;
commit;
SQL
```

Why both: table DML alone does not stop `api.*` because those RPCs are
SECURITY DEFINER (they write as their owner). Re-granting is the exact reverse:

```bash
psql "$PROD_SUPABASE_PG" -v ON_ERROR_STOP=1 <<'SQL'
grant all on all tables in schema public to anon, authenticated;
grant execute on all functions in schema api to anon, authenticated;
SQL
```

Verify the freeze: attempt one write as a normal user in the UI (must fail) and
`select has_function_privilege('authenticated','api.whoami()','execute');` → false.
The `worker/` alert scanner uses `service_role` and is **not** frozen; stop it or
accept its writes.

### Step 3 - final dump

```bash
STAMP=$(date +%Y%m%d-%H%M%S)
pg_dump "$PROD_SUPABASE_PG" --format=custom --no-owner --no-privileges \
  --file "$HOME/second-brain/scratch/bershama-cutover/prod-final-$STAMP.dump"
sha256sum "$HOME/second-brain/scratch/bershama-cutover/prod-final-$STAMP.dump"
```

Verify before restoring: restore it into a scratch DB on the rehearsal branch
and compare counts (`restore-check.sh` in the scratch dir) - tenants/profiles/
products must match the baseline plus any change since 2026-12-19.

### Step 4 - prepare the Neon production branch

Create the four app roles once (the Supabase dump does not carry roles):

```bash
psql "$NEON_PROD_DIRECT" -v ON_ERROR_STOP=1 <<'SQL'
do $$ begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname='authenticator') then create role authenticator nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role nologin noinherit bypassrls; end if;
end $$;
SQL
```

### Step 5 - restore

```bash
pg_restore --no-owner --no-privileges -d "$NEON_PROD_DIRECT" prod-final-$STAMP.dump
```

Expected: exit 1 with **exactly** the 5 known errors (vault x3, realtime x2).
Any other error = stop and roll back. Then apply the post-restore SQL **in this
order** (the order is load-bearing; the dress rehearsal found the import must
run before the FK swap):

```bash
ROOT=$(git rev-parse --show-toplevel); cd apps/web
for f in better-auth-schema.sql auth-schema-grants.sql rehearsal-grants.sql \
         import-gotrue-users.sql profiles-fk-better-auth.sql \
         better-auth-id-uuid.sql provision-tenant-better-auth.sql; do
  psql "$NEON_PROD_DIRECT" -v ON_ERROR_STOP=1 -f "$ROOT/docs/auth-rewrite/$f" || break
done
```

`rehearsal-grants.sql` now also grants USAGE on `api`/`private` and EXECUTE on
their functions - without it every RPC fails 42501.

### Step 6 - verify the restored production branch (gate)

```bash
cd apps/web
psql "$NEON_PROD_DIRECT" -At -c "select (select count(*) from public.\"user\"), (select count(*) from public.profiles), (select count(*) from public.tenants)"
# expected: user = auth.users count (8 at the 2026-12-19 dump), profiles 5, tenants 3
DATABASE_URL="$NEON_PROD_POOLED" node --env-file=../../.env.local node_modules/vitest/vitest.mjs run \
  src/lib/auth.integration.test.ts src/lib/db-session.test.ts \
  src/lib/api/rpc.integration.test.ts src/app/pages.integration.test.ts
```

All four files green, or roll back. This is also the schema-compatibility gate:
the dump is production's schema, not the repo baseline, and these suites are
what prove the app works on it.

### Step 7 - Vercel env switch (names only)

Add for **production** (values from `.env.local` / the Neon console):

| Name | Value source |
| --- | --- |
| `DATABASE_URL` | Neon production branch, **pooled** URL |
| `BETTER_AUTH_SECRET` | existing `.env.local` value (keep it stable) |
| `BETTER_AUTH_URL` | `https://getbershama.vercel.app` |
| `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET` | `.env.local` (`R2_ENDPOINT` optional) |
| `NEXT_PUBLIC_SITE_URL` | `https://getbershama.vercel.app` |

Keep every existing variable, including all Supabase ones - the previous
deployment needs them for rollback, and phase 7 removes them. Optional:
`GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET` (without them Google sign-in shows its
retryable failure), `BETTER_AUTH_API_KEY` already exists.

### Step 8 - deploy

Deploy the tested commit through the normal production path (push to the branch
Vercel tracks, or `vercel --prod`). Record the new deployment id. The runtime
code is unchanged since `3a1d596`; only SQL/docs changed in this worktree.

### Step 9 - seven-role smoke (gate)

For each role: sign in, open the home dashboard (read), do one allowed write,
attempt one denied write. Record PASS/FAIL per row. Allowed/denied probes are
UI-level; the permission proofs are the SQL and unit suites.

| Role | Home | Read | Allowed write (probe) | Denied write (probe) |
| --- | --- | --- | --- | --- |
| TENANT_ADMIN | /admin | dashboard, inventory | create/edit a product | driver stop sign (/driver blocked) |
| WAREHOUSE_MANAGER | /admin | inventory, stocktake | stocktake adjustment | tenant settings write |
| DISPATCHER | /admin | requisitions queue | requisition handling | product create |
| ANALYST | /admin | analytics, dashboard | *(read-only role)* | product create |
| PHARMACY_MANAGER | /pharmacy | dashboard | create a requisition | product create (/admin write) |
| DISTRIBUTOR | /distributor | dashboard, deliveries | dispatch/update a delivery | tenant settings |
| DRIVER | /driver | run/stop list | sign a stop | product create |

Also confirm: proof upload to R2 (presign PUT/GET) from the driver flow if the UI
exists, and sign-out/sign-in again after MFA is untouched (no MFA enrolment was
migrated; all five users re-enroll TOTP - the admin panel ships in this deploy).

### Step 10 - re-open writes and close out

- [ ] All smoke rows PASS → writes are already open on Neon (the freeze was on
      Supabase only).
- [ ] Keep Supabase frozen/read-only until the rollback window closes (owner
      decides, suggested 24-48 h). Do not run `grant` rollback unless rolling back.
- [ ] Record the deployment id, dump path + sha256, and smoke table in this file
      or the phase-6 log.
- [ ] Phase 7 then removes Supabase code/env and archives the final dump.

## Rollback

Trigger: any failed gate in steps 5/6/9, or the owner's call during the window.

1. Re-promote the previous Vercel deployment (recorded in step 1) - the Supabase
   env vars are still in place, so it serves as before. Or revert the env and
   redeploy.
2. Re-grant on Supabase (the Step 2 rollback SQL) only if the freeze is still on.
3. Supabase was never modified by the cutover, so its data is the pre-cutover
   state.
4. Anything written on Neon after the switch exists only there: export it before
   abandoning the branch if it matters. Rolling back **before** step 10's
   re-open (while writes are frozen) is lossless; after users have written on
   Neon, the owner decides.

## Go/no-go checklist (owner signs each line)

- [ ] **G0** Owner approves the window; rollback rule agreed. (Taha)
- [ ] **G1** Pre-flight: clean tree, deployment id recorded, fresh backup. (Operator)
- [ ] **G2** Supabase writes frozen and verified. (Operator → Taha confirms)
- [ ] **G3** Final dump taken, checksummed, restored+counted on scratch. (Operator)
- [ ] **G4** Neon production branch restored, post-SQL applied, counts correct. (Operator)
- [ ] **G5** The 4 DB-backed suites green against the Neon production branch. (Operator → Taha)
- [ ] **G6** Vercel env added (Supabase vars kept), new deployment live. (Operator)
- [ ] **G7** Seven-role smoke: 7/7 PASS. (Taha or a designated tester per role)
- [ ] **G8** Rollback window agreed; Supabase kept read-only. (Taha)

Any unchecked line = do not proceed past its step.

## Execution log

- **2026-12-19, preparation session (no production switch):**
  - Rehearsals above all ran; full dress rehearsal green on a scratch DB.
  - Neon production branch: the four app roles (`anon`, `authenticated`,
    `authenticator`, `service_role`) were created (Gate G4, partial).
  - Rollback target recorded: production deployment
    `dpl_8kQjEZbnageMBNTwJosqzU9ebpEW` (`main` @ `c5dda46`, READY).
  - The `dev` @ `3a1d596` preview deployment is in state ERROR: the build only
    fails on `Missing environment variable DATABASE_URL` - no code problem. It
    will build once Step 7's env vars exist.
  - Blocked before Gate G2: the Neon production connection strings are not
    available to the local shell (only the rehearsal branch is in `.env.local`),
    so the restore and the env switch cannot run yet.
- **2026-12-19 23:30-23:50, cutover executed (owner go-ahead):**
  - G2: Supabase production writes frozen - `revoke insert,update,delete on all
    tables in schema public` and `revoke execute on all functions in schema api`
    from `anon`, `authenticated`; verified `api.whoami()` execute = false.
    Re-grant SQL is in Step 2.
  - G3: final dump `prod-final-20261219-233230.dump` (905,795 B,
    sha256 `874749e2592a2d19d45bc980d56ae33a68add04bdc46d98035a7396e9285718f`),
    restored on scratch: counts match (8 auth users, 5 profiles, 3 tenants,
    2 products, 24 public tables), only the 5 known errors.
  - G4: four app roles created on the Neon production branch; also
    `grant authenticated to neondb_owner with set true, inherit true`
    (without it `set local role authenticated` fails 42501).
  - G5: restored the final dump into the Neon production branch (5 known
    errors), applied the post-restore SQL in order, counts 8/5/3/2, and all
    four DB-backed suites (7 tests) green against the branch.
  - G6: Vercel production env added: `DATABASE_URL` (Neon pooled),
    `BETTER_AUTH_URL`, `BETTER_AUTH_SECRET` (freshly generated), `NEXT_PUBLIC_SITE_URL`.
    `R2_*` still missing (values only exist locally; R2 paths are uncalled in
    the UI). Deployment `dpl_oR5TmcA7sMSVfjRA41Z28g7Tx6yM` (dev @ `3a1d596`)
    created for production.
  - G6 done: deployment READY and live on `getbershama.vercel.app`
    (`/api/auth/ok` → `{"ok":true}`, `/en/login` 200, demo admin signs in 200,
    then signed out).
  - G7: pending the owner's seven-role smoke; Supabase stays frozen until the
    rollback window closes.
  - Google OAuth follow-up: `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET` added in
    Vercel production, redirect URI
    `https://getbershama.vercel.app/api/auth/callback/google` registered (the
    Supabase callback kept for rollback). Redeployed as
    `dpl_8h7BX44bsue7GAtVWddnj7ibufbK` (READY, production); the social sign-in
    endpoint now redirects to `accounts.google.com` with the real client id.

## Known gaps and accepted risks

- **Supabase-only objects are not restored**: `supabase_vault` extension (its
  secrets table is empty in production), and Supabase's `realtime` helper
  functions that set `log_min_messages`. App code does not reference `vault` or
  `realtime`.
- **Google OAuth** has no real credentials in Vercel yet; the button shows its
  retryable failure until `GOOGLE_CLIENT_ID`/`SECRET` are added.
- **The worker/** alert scanner still runs on Supabase; it is out of scope for
  this cutover and keeps the Supabase project alive until phase 7 decides.
- **Rehearsal branches expire 2026-12-25** (7-day TTL). Extend them if the
  cutover slips past that date.
- **Broad grants**: `authenticated` has `grant all` on public, including Better
  Auth tables (`user`, `session`, `account`, `two_factor`). RLS plus the fact that
  no client can open a DB session keep this safe; tighten in phase 7.
- **Direct Supabase host is IPv6-only** from this machine; the pooler session
  URL is the supported dump path here.
- The seven-role matrix is a UI smoke, not a permission audit - permissions are
  proven by the SQL suites and unit tests.
