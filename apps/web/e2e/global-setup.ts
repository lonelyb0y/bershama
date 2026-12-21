import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

import { request } from '@playwright/test';

import { ADMIN_EMAIL, E2E_PASSWORD } from './helpers/accounts';
import { TOTP_SECRET_FILE, authenticatorCode } from './helpers/totp';

/**
 * Enroll the fixture administrator in TOTP once per run.
 *
 * Tenant-admin writes require `aal2` (the alert scan is one), so the browser
 * suite's administrator has to be MFA-enrolled. Better Auth encrypts the TOTP
 * secret with the server's own secret, which the fixture cannot reproduce --
 * enrolling through the real API is both the only clean way and a check that
 * the enrollment endpoints work.
 */
export default async function globalSetup() {
  if (process.env.E2E_ADMIN_TOTP_SECRET) return;

  const baseURL = process.env.E2E_BASE_URL ?? 'http://localhost:3000';
  const api = await request.newContext({
    baseURL,
    // Better Auth rejects state-changing requests without an Origin.
    extraHTTPHeaders: { origin: baseURL },
  });
  try {
    let res = await api.post('/api/auth/sign-in/email', {
      data: { email: ADMIN_EMAIL, password: E2E_PASSWORD },
    });
    if (!res.ok()) throw new Error(`global setup sign-in failed: ${res.status()}`);
    if ((await res.json()).twoFactorRedirect) {
      // Enrolled by an earlier run against this same database; the secret it
      // wrote is still the one the account holds.
      if (existsSync(TOTP_SECRET_FILE)) return;
      throw new Error(
        'the fixture administrator is already MFA-enrolled but E2E_ADMIN_TOTP_SECRET is not set; re-seed the fixture',
      );
    }

    res = await api.post('/api/auth/two-factor/enable', {
      data: { password: E2E_PASSWORD },
    });
    if (!res.ok()) {
      throw new Error(`two-factor enable failed: ${res.status()} ${await res.text()}`);
    }
    const { totpURI } = await res.json();
    const secret = new URL(totpURI).searchParams.get('secret');
    if (!secret) throw new Error('two-factor enable returned no TOTP secret');

    mkdirSync(dirname(TOTP_SECRET_FILE), { recursive: true });
    writeFileSync(TOTP_SECRET_FILE, secret, { mode: 0o600 });

    // Confirm the enrollment, so later sign-ins challenge against a verified row.
    res = await api.post('/api/auth/two-factor/verify-totp', {
      data: { code: authenticatorCode(secret, Date.now()) },
    });
    if (!res.ok()) {
      throw new Error(
        `verify-totp after enable failed: ${res.status()} ${await res.text()}`,
      );
    }
  } finally {
    await api.dispose();
  }
}
