'use server';

// Server actions for the auth pages.
//
// They exist so the browser never needs a database client: after sign-in the
// role (and therefore the landing page) is resolved here, and tenant
// provisioning runs here inside an RLS session. Both use the Better Auth
// session cookie, which nextCookies() keeps in sync for server actions.

import { sql } from 'drizzle-orm';
import { headers } from 'next/headers';

import { auth } from '@/lib/auth';
import { withSession } from '@/lib/db-session';
import { homeRouteForRole } from '@/lib/roles';
import { getSession } from '@/lib/session';

/**
 * Where the freshly signed-in user belongs.
 *
 * A signed-in account with no profile (half-created signup) goes to /setup,
 * which is the only page that can finish it; everyone else goes to their
 * role's dashboard. The path is locale-less because next-intl's router
 * prefixes the active locale.
 */
export async function resolveHomeRoute(): Promise<string> {
  const session = await getSession();
  if (session) {
    return homeRouteForRole(session.role);
  }

  const betterSession = await auth.api.getSession({ headers: await headers() });
  return betterSession ? '/setup' : '/login';
}

/**
 * Turn the signed-in Better Auth account into a real user: create the tenant
 * and profile through api.provision_tenant().
 *
 * The tenant id, role and currency are decided by the database function, never
 * by the caller - the only inputs are the two names a person typed.
 */
export async function provisionTenantAction(input: {
  orgName: string;
  fullName: string;
}): Promise<{ ok: true } | { ok: false; reason: 'already' | 'failed' | 'signed-out' }> {
  const betterSession = await auth.api.getSession({ headers: await headers() });
  if (!betterSession) {
    return { ok: false, reason: 'signed-out' };
  }

  try {
    await withSession(
      { sub: betterSession.user.id, role: 'authenticated' },
      async (tx) => {
        await tx.execute(
          sql`select api.provision_tenant(${input.orgName}, ${input.fullName}, 'EG', 'Africa/Cairo')`,
        );
      },
    );
    return { ok: true };
  } catch (error) {
    // Drizzle wraps the Postgres error ("Failed query: ..."), and the useful
    // message - "already belongs to an organisation" - lives on the cause.
    const message =
      error instanceof Error
        ? `${error.message} ${error.cause instanceof Error ? error.cause.message : ''}`
        : '';
    // provision_tenant raises "already belongs to an organisation" for a
    // second attempt; anything else is a real failure worth showing.
    if (/already belongs/i.test(message)) {
      return { ok: false, reason: 'already' };
    }
    return { ok: false, reason: 'failed' };
  }
}
