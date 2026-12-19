# Phase 3 checklist: Better Auth port

Working checklist for the remaining phase 3 work. The authoritative plan is
REWRITE-PLAN.md; this file only tracks execution.

## A. Database

- [x] Import GoTrue users into `public."user"` keeping UUIDs (`import-gotrue-users.sql`)
- [x] Import credential accounts (bcrypt hash) and the Google account
- [x] Repoint `profiles.id` FK to `public."user"(id)` (`profiles-fk-better-auth.sql`)
- [x] Align Better Auth user-id columns to uuid (`better-auth-id-uuid.sql`)
- [x] Patch `api.provision_tenant()` to read the email from `public."user"`
- [x] Verify: 8 users imported, 5 profiles keep their tenant, sign-in with an
      imported bcrypt hash still works (integration test)

## B. App

- [x] `lib/auth-client.ts` (Better Auth React client + twoFactor plugin)
- [x] Login form: `signIn.email`, 2FA code step, remember-device, role routing via a
      server action (browser never touches the DB)
- [x] Signup form: `signUp.email` + `provision_tenant` server action
- [x] Setup form: Better Auth session + `provision_tenant` server action
- [x] `/auth/callback`: post-OAuth role routing (Better Auth owns the exchange)
- [x] `/auth/sign-out`: `auth.api.signOut` (and sign-out-everywhere ->
      `revokeOtherSessions`)
- [x] Google button: `signIn.social` (needs GOOGLE_CLIENT_ID/SECRET)
- [x] Admin MFA panel: `twoFactor.enable/verifyTotp/disable`, backup codes
- [x] Admin layout: two-factor notice from the Better Auth session
- [x] Keep `SessionInfo` shape and reCAPTCHA

## C. Proof

- [x] Update the 4 affected component/route tests (+ a new login-form test)
- [x] `pnpm --filter @bershama/web typecheck`
- [x] `pnpm --filter @bershama/web test`
- [x] DB-backed tests with `node --env-file=../../.env.local node_modules/vitest/vitest.mjs run <file>`
