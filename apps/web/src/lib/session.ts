// Server-side session access.
//
// Every authenticated page goes through here. Three things are deliberate:
//
//   1. auth.api.getSession(), not the cookie alone. It validates the session
//      against the database on every call, so a revoked or tampered cookie is
//      not honoured.
//
//   2. The tenant is never read from the URL, a header, or anything the caller
//      controls. It comes from the session via api.whoami(), inside the
//      database, behind RLS. A client asking for "tenant B's data" by sending a
//      different tenant id gets nothing, because that id never reaches the query.
//
//   3. This module depends on next/headers and is therefore SERVER-ONLY. The
//      role-to-dashboard mapping lives in roles.ts so client components can use
//      it without dragging a server API into the browser bundle.

import { sql } from 'drizzle-orm';
import { headers } from 'next/headers';
import { cache } from 'react';

import { auth } from '@/lib/auth';
import { withSession, type SessionClaims } from '@/lib/db-session';
import { asWhoAmI } from '@/lib/mappers';
import type { SessionInfo } from '@/lib/types';

export { homeRouteForRole, ROLES_BY_SURFACE, type Surface } from './roles';

// One Better Auth lookup per request, shared by getSession and getSessionClaims.
const betterAuthSession = cache(async () => auth.api.getSession({ headers: await headers() }));

/**
 * Current session, or null when signed out.
 *
 * `cache`d, so a layout and three nested components that each need the session
 * share one round trip.
 */
export const getSession = cache(async (): Promise<SessionInfo | null> => {
  const betterSession = await betterAuthSession();

  if (!betterSession) {
    return null;
  }

  // api.whoami stays the single source of identity, tenant and role. It runs
  // through Drizzle inside an RLS session instead of PostgREST. It returns zero
  // rows for a user with no profile yet, or with an inactive profile, both of
  // which must read as "no session" rather than as a broken tenant.
  const row = await withSession(
    { sub: betterSession.user.id, role: 'authenticated' },
    async (tx) => {
      const result = await tx.execute<Record<string, unknown>>(sql`select * from api.whoami()`);
      const who = asWhoAmI(result.rows[0]);
      // Liveness signal for the admin "who is online" view. Best-effort: a
      // failure here must never block the session read. It runs in a nested
      // transaction (savepoint) because a failed statement aborts the whole
      // transaction: the MFA write guard can reject this update for an admin
      // without 2FA, and without the savepoint that would also kill browsing.
      if (who) {
        await tx
          .transaction(async (sp) => {
            await sp.execute(sql`select api.touch()`);
          })
          .catch(() => undefined);
      }
      return who;
    },
  ).catch(() => null);

  if (row) {
    return {
      userId: row.user_id,
      tenantId: row.tenant_id,
      role: row.role,
      fullName: row.full_name,
      fullNameAr: row.full_name_ar,
      phone: row.phone ?? null,
      notifications: {
        expiry: row.notifications?.expiry ?? true,
        deliveries: row.notifications?.deliveries ?? true,
        requisitions: row.notifications?.requisitions ?? true,
      },
      locale: row.locale,
      tenantSlug: row.tenant_slug,
      currencyCode: row.currency_code,
      // Postgres returns numeric as a string to avoid precision loss. Convert
      // here rather than leaking the string type into every consumer.
      vatRate: Number(row.vat_rate),
      timezone: row.timezone,
    };
  }

  // An Auth user still needs an active database profile to use the console.
  return null;
});

/**
 * The claims every RLS transaction runs with.
 *
 * `aal` mirrors GoTrue's assurance claim: a Better Auth session exists only
 * after the second factor (TOTP or a trusted device), so a 2FA-enabled user is
 * aal2 and everyone else aal1. The MFA policies fail closed for tenant-admin
 * writes, so an admin without 2FA is denied writes until they enroll - which is
 * the intended behaviour, not an accident.
 */
export const getSessionClaims = cache(async (): Promise<SessionClaims | null> => {
  const betterSession = await betterAuthSession();
  if (!betterSession) return null;
  return {
    sub: betterSession.user.id,
    role: 'authenticated',
    aal: betterSession.user.twoFactorEnabled ? 'aal2' : 'aal1',
  };
});
