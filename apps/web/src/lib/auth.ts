// Better Auth server instance.
//
// This is the replacement for Supabase GoTrue. It talks to Postgres directly
// through a pg pool, so DATABASE_URL is required; there is no fallback because
// an auth server that silently starts without a database is worse than one
// that refuses to boot.

import { randomUUID } from 'node:crypto';

import { dash } from '@better-auth/infra';
import bcrypt from 'bcryptjs';
import { drizzleAdapter } from '@better-auth/drizzle-adapter';
import { betterAuth } from 'better-auth';
import { nextCookies } from 'better-auth/next-js';
import { twoFactor } from 'better-auth/plugins';

import { account, session, twoFactor as twoFactorTable, user, verification } from './auth-schema';
import { db } from './db';
import { sendPasswordResetEmail, sendVerificationEmail } from './email';

export const auth = betterAuth({
  appName: 'Bershama',
  secret: process.env.BETTER_AUTH_SECRET,
  baseURL: process.env.BETTER_AUTH_URL,
  // The Drizzle adapter maps model fields (emailVerified) to our snake_case columns.
  database: drizzleAdapter(db, {
    provider: 'pg',
    schema: { user, session, account, verification, twoFactor: twoFactorTable },
  }),
  emailAndPassword: {
    enabled: true,
    // GoTrue stored bcrypt hashes, so imported users must keep verifying with
    // bcrypt. New passwords are hashed the same way rather than mixing schemes.
    password: {
      hash: (password) => bcrypt.hash(password, 12),
      verify: ({ hash, password }) => bcrypt.compare(password, hash),
    },
    // Sent by the reset endpoint; the sender never throws into the flow.
    sendResetPassword: async ({ user: account, url }) => {
      await sendPasswordResetEmail({ user: account, url });
    },
  },
  emailVerification: {
    sendVerificationEmail: async ({ user: account, url }) => {
      await sendVerificationEmail({ user: account, url });
    },
  },
  // UUIDs so Better Auth users can share keys with imported GoTrue users and profiles.
  advanced: { database: { generateId: () => randomUUID() } },
  socialProviders: {
    google: {
      // Placeholders until the Google Cloud OAuth client exists. With these the
      // button fails with its localized retry message instead of crashing at
      // boot; replace both env vars and the real flow works.
      clientId: process.env.GOOGLE_CLIENT_ID ?? 'GOOGLE_CLIENT_ID-not-set',
      clientSecret: process.env.GOOGLE_CLIENT_SECRET ?? 'GOOGLE_CLIENT_SECRET-not-set',
    },
  },
  // baseURL is trusted implicitly; these are the extra origins (local dev, Vercel deployments).
  trustedOrigins: [
    'http://localhost:3000',
    ...(process.env.VERCEL_URL ? [`https://${process.env.VERCEL_URL}`] : []),
  ],
  // nextCookies must stay last: it rewrites Set-Cookie headers for server actions.
  plugins: [dash({ apiKey: process.env.BETTER_AUTH_API_KEY }), twoFactor({ allowPasswordless: true }), nextCookies()],
});
