// Real-user integration test for the Better Auth server against Postgres.
//
// It walks the flow a person actually performs - create an account, sign in,
// read the session, sign out - and checks the database rows it leaves behind.
// It needs a migrated database (the Neon rehearsal branch), so it runs only when
// DATABASE_URL is set:
//   node --env-file=../../.env.local node_modules/vitest/vitest.mjs run src/lib/auth.integration.test.ts
import { randomUUID } from 'node:crypto';

import bcrypt from 'bcryptjs';
import { eq, sql } from 'drizzle-orm';
import { afterAll, describe, expect, it } from 'vitest';

const run = process.env.DATABASE_URL ? describe : describe.skip;

function cookieHeader(response: { headers: Headers }): string {
  const setCookies = response.headers.getSetCookie?.() ?? [];
  if (setCookies.length > 0) {
    return setCookies.map((c) => c.split(';')[0]).join('; ');
  }
  return (response.headers.get('set-cookie') ?? '').split(';')[0];
}

run('Better Auth as a real user', () => {
  const email = `it-${Date.now()}@bershama.test`;
  const password = 'Integration#2026';

  afterAll(async () => {
    // Imported here, not at the top: db.ts refuses to load without
    // DATABASE_URL, and a skipped file must still be able to load.
    const { db } = await import('./db');
    const { user } = await import('./auth-schema');
    // Cascades to account/session/two_factor.
    await db.delete(user).where(eq(user.email, email));
  });

  it('signs up, signs in, reads the session, then signs out', async () => {
    const { auth } = await import('./auth');
    const signUp = await auth.api.signUpEmail({
      body: { email, password, name: 'Integration User' },
    });
    expect(signUp.user.email).toBe(email);
    expect(signUp.user.id).toMatch(/^[0-9a-f-]{36}$/);

    const signIn = await auth.api.signInEmail({
      body: { email, password },
      returnHeaders: true,
    });
    expect(signIn.response.user.id).toBe(signUp.user.id);

    const cookie = cookieHeader(signIn);
    expect(cookie).toContain('session');

    const session = await auth.api.getSession({ headers: new Headers({ cookie }) });
    expect(session?.user.id).toBe(signUp.user.id);

    await auth.api.signOut({ headers: new Headers({ cookie }) });
    const afterSignOut = await auth.api.getSession({ headers: new Headers({ cookie }) });
    expect(afterSignOut).toBeNull();
  }, 30_000);

  it('signs in a GoTrue-imported user whose password is a bcrypt hash', async () => {
    const { auth } = await import('./auth');
    const { db } = await import('./db');
    const { account, user } = await import('./auth-schema');
    const importedEmail = `it-bcrypt-${Date.now()}@bershama.test`;
    const importedPassword = 'Imported#2026';
    const id = randomUUID();

    try {
      // What the import produces: a Better Auth user plus a credential account
      // carrying GoTrue's bcrypt hash.
      await db.insert(user).values({ id, name: 'Imported User', email: importedEmail, emailVerified: true });
      await db.insert(account).values({
        id: randomUUID(),
        accountId: id,
        providerId: 'credential',
        userId: id,
        password: await bcrypt.hash(importedPassword, 10),
        updatedAt: new Date(),
      });

      const signedIn = await auth.api.signInEmail({ body: { email: importedEmail, password: importedPassword } });
      expect(signedIn.user.id).toBe(id);

      await expect(
        auth.api.signInEmail({ body: { email: importedEmail, password: 'wrong-password' } }),
      ).rejects.toThrow();
    } finally {
      await db.delete(user).where(eq(user.email, importedEmail));
    }
  }, 30_000);

  it('provisions a tenant and profile for a fresh signup through api.provision_tenant', async () => {
    const { auth } = await import('./auth');
    const { db } = await import('./db');
    const { user } = await import('./auth-schema');
    const { withSession } = await import('./db-session');
    const provisionEmail = `it-provision-${Date.now()}@bershama.test`;

    const signUp = await auth.api.signUpEmail({
      body: { email: provisionEmail, password, name: 'Provision User' },
    });

    let tenantId: string | undefined;
    try {
      // The same call the signup server action makes: claims from the Better
      // Auth session, then the SECURITY DEFINER function decides the tenant.
      tenantId = await withSession(
        { sub: signUp.user.id, role: 'authenticated' },
        async (tx) => {
          const result = await tx.execute<{ provision_tenant: string }>(
            sql`select api.provision_tenant('Integration Test Org', 'Provision User', 'EG', 'Africa/Cairo')`,
          );
          return result.rows[0].provision_tenant;
        },
      );

      const profile = await db.execute<{ tenant_id: string; role: string }>(
        sql`select tenant_id, role from public.profiles where id = ${signUp.user.id}`,
      );
      expect(profile.rows[0]?.tenant_id).toBe(tenantId);
      expect(profile.rows[0]?.role).toBe('TENANT_ADMIN');
    } finally {
      if (tenantId) {
        // The tenant cascade removes the profile.
        await db.execute(sql`delete from public.tenants where id = ${tenantId}`);
      }
      await db.delete(user).where(eq(user.email, provisionEmail));
    }
  }, 30_000);
});
