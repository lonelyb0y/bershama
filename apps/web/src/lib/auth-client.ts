'use client';

// Browser-side Better Auth client.
//
// It talks to this app's own /api/auth handler - no database credentials ever
// reach the browser. baseURL defaults to the page origin, so the same code
// works on localhost, preview and production.

import { createAuthClient } from 'better-auth/react';
import { twoFactorClient } from 'better-auth/client/plugins';

export const authClient = createAuthClient({
  // The 2FA plugin adds twoFactor.verifyTotp / verifyBackupCode. Sign-in
  // returns twoFactorRedirect instead of a session until one of them succeeds.
  plugins: [twoFactorClient()],
});
