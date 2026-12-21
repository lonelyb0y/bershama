import { readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { createHmac } from 'node:crypto';

/**
 * Where globalSetup leaves the TOTP secret it enrolled, and the reader for it.
 *
 * The administrator is MFA-enrolled because tenant-admin writes require `aal2`
 * -- the alert scan is one of them. Better Auth encrypts the TOTP secret with
 * the server's own secret, so the fixture cannot insert one straight into the
 * database; it enrolls through the API instead (e2e/global-setup.ts) and writes
 * the plaintext secret here for the workers. Workers are separate processes, so
 * a file, not an environment variable.
 *
 * This is a test fixture secret, never a real credential.
 */
export const TOTP_SECRET_FILE =
  process.env.E2E_TOTP_SECRET_FILE ?? join(tmpdir(), 'bershama-e2e-totp-secret');

export function adminTotpSecret(): string {
  return (
    process.env.E2E_ADMIN_TOTP_SECRET ?? readFileSync(TOTP_SECRET_FILE, 'utf8').trim()
  );
}

/** RFC 6238 TOTP: the 6-digit code an authenticator app shows. */
export function authenticatorCode(secret: string, now: number): string {
  const bits = [...secret.replace(/=+$/, '').toUpperCase()]
    .map((letter) =>
      'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(letter).toString(2).padStart(5, '0'),
    )
    .join('');
  const key = Buffer.from((bits.match(/.{8}/g) ?? []).map((part) => parseInt(part, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(now / 30_000)));
  const digest = createHmac('sha1', key).update(counter).digest();
  return String(
    (digest.readUInt32BE(digest[digest.length - 1] & 15) & 0x7fffffff) % 1_000_000,
  ).padStart(6, '0');
}
