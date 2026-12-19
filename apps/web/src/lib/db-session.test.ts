// RLS proof: a fake session can read and write its own tenant's rows, and
// cannot see or change another tenant's.
//
// Needs a database with the domain schema and data (the Neon rehearsal branch),
// so it runs only when DATABASE_URL is set:
//   node --env-file=../../.env.local node_modules/vitest/vitest.mjs run src/lib/db-session.test.ts
import { sql } from 'drizzle-orm';
import { describe, expect, it } from 'vitest';

const run = process.env.DATABASE_URL ? describe : describe.skip;

run('withSession RLS', () => {
  it('keeps reads and writes inside the session tenant', async () => {
    // Imported here, not at the top: db.ts refuses to load without
    // DATABASE_URL, and a skipped file must still be able to load.
    const { db } = await import('./db');
    const { withSession } = await import('./db-session');

    // Setup runs as the connection owner (RLS is not forced on table owners).
    const profiles = await db.execute<{ id: string; tenant_id: string; role: string }>(
      sql`select id, tenant_id, role from public.profiles order by tenant_id, id`,
    );
    const admin = profiles.rows.find((p) => p.role === 'TENANT_ADMIN');
    const outsider = profiles.rows.find((p) => p.tenant_id !== admin?.tenant_id);
    expect(admin).toBeDefined();
    expect(outsider).toBeDefined();

    const tenantProfiles = profiles.rows.filter((p) => p.tenant_id === admin!.tenant_id).length;
    const tenantProducts = await db.execute<{ n: number }>(
      sql`select count(*)::int as n from public.products where tenant_id = ${admin!.tenant_id}`,
    );
    const outsiderProduct = await db.execute<{ id: string }>(
      sql`select id from public.products where tenant_id = ${outsider!.tenant_id} limit 1`,
    );

    const result = await withSession(
      { sub: admin!.id, role: 'authenticated', aal: 'aal2' },
      async (tx) => {
        const visibleProfiles = await tx.execute(sql`select id from public.profiles`);
        const visibleProducts = await tx.execute(sql`select id from public.products`);
        const crossTenantProfile = await tx.execute(
          sql`select id from public.profiles where id = ${outsider!.id}`,
        );
        const crossTenantProduct = outsiderProduct.rows[0]
          ? await tx.execute(
              sql`select id from public.products where id = ${outsiderProduct.rows[0].id}`,
            )
          : { rows: [] as unknown[] };
        const allowedWrite = await tx.execute(
          sql`update public.profiles set full_name = full_name where id = ${admin!.id} returning id`,
        );
        const deniedWrite = await tx.execute(
          sql`update public.profiles set full_name = full_name where id = ${outsider!.id} returning id`,
        );
        return {
          profiles: visibleProfiles.rows.length,
          products: visibleProducts.rows.length,
          crossTenantProfile: crossTenantProfile.rows.length,
          crossTenantProduct: crossTenantProduct.rows.length,
          allowedWrite: allowedWrite.rowCount ?? 0,
          deniedWrite: deniedWrite.rowCount ?? 0,
        };
      },
    );

    expect(result.profiles).toBe(tenantProfiles);
    expect(result.products).toBe(tenantProducts.rows[0].n);
    expect(result.crossTenantProfile).toBe(0);
    expect(result.crossTenantProduct).toBe(0);
    expect(result.allowedWrite).toBe(1);
    expect(result.deniedWrite).toBe(0);
  });
});
