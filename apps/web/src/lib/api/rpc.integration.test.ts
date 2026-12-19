// Runtime proof for the Drizzle data-access layer: the api function calls,
// the SQL idioms the ported pages use, and the error translation.
//
// Needs the domain schema and data (the Neon rehearsal branch), so it runs only
// when DATABASE_URL is set:
//   node --env-file=../../.env.local node_modules/vitest/vitest.mjs run src/lib/api/rpc.integration.test.ts
import { sql } from 'drizzle-orm';
import { describe, expect, it } from 'vitest';

const run = process.env.DATABASE_URL ? describe : describe.skip;

run('data access through Drizzle', () => {
  it('calls api functions, runs page-style SQL, and translates raised errors', async () => {
    // Imported here, not at the top: db.ts refuses to load without
    // DATABASE_URL, and a skipped file must still be able to load.
    const { db } = await import('../db');
    const { withSession } = await import('../db-session');
    const { apiRows, toDbError } = await import('./rpc');

    const profiles = await db.execute<{ id: string; tenant_id: string }>(
      sql`select id, tenant_id from public.profiles order by tenant_id, id limit 1`,
    );
    const profile = profiles.rows[0];
    expect(profile).toBeDefined();

    const claims = { sub: profile.id, role: 'authenticated', aal: 'aal2' };

    const result = await withSession(claims, async (tx) => {
      // A row-returning api function.
      const who = await apiRows(tx, 'whoami');

      // A set-returning api function, with named arguments.
      const hits = await apiRows(tx, 'search_products', {
        p_limit: 5,
        p_offset: 0,
      });

      // The count idiom: count(*)::int comes back as a JS number, not a string.
      const counts = await tx.execute<{ count: number }>(
        sql`select count(*)::int as count from public.batches where deleted_at is null`,
      );

      // The array idiom the ported pages use for `in (...)` lists.
      const owned = await tx.execute<{ id: string }>(sql`select id from public.products limit 2`);
      const ids = owned.rows.map((r) => r.id);
      const echoed =
        ids.length === 0
          ? { rows: [] as Array<{ id: string }> }
          : await tx.execute<{ id: string }>(
              sql`select id from public.products where id in (${sql.join(
                ids.map((id) => sql`${id}`),
                sql`, `,
              )})`,
            );

      // The embedded-relation port: a batch with its product, as a join.
      const joined = await tx.execute<{ lot_number: string; name_en: string | null }>(
        sql`select b.lot_number, p.name_en
            from public.batches b
            left join public.products p on p.id = b.product_id
            where b.deleted_at is null
            limit 1`,
      );

      return { who, hits, counts, ids, echoed, joined };
    });

    // A raised error, in its own transaction as in the app: a failed statement
    // aborts the transaction, and withSession rolls it back.
    let caught: unknown;
    try {
      await withSession(claims, (tx) =>
        apiRows(tx, 'reject_requisition', {
          p_requisition_id: '00000000-0000-4000-8000-000000000000',
          p_note: 'integration test',
        }),
      );
    } catch (error) {
      caught = error;
    }

    expect(result.who[0]).toHaveProperty('tenant_id', profile.tenant_id);
    expect(result.hits.length).toBeLessThanOrEqual(5);
    expect(typeof result.counts.rows[0].count).toBe('number');
    expect(result.echoed.rows.length).toBe(result.ids.length);
    expect(result.joined.rows.length).toBeLessThanOrEqual(1);

    expect(caught).toBeDefined();
    const translated = toDbError(caught);
    expect(translated.message).toMatch(/SUBMITTED requisition/i);
    expect(translated.code).toBeTruthy();
  });

  it('writes through RLS as the session user and rolls back cleanly', async () => {
    const { db } = await import('../db');
    const { withSession } = await import('../db-session');

    const profiles = await db.execute<{ id: string; tenant_id: string; full_name: string }>(
      sql`select id, tenant_id, full_name from public.profiles order by tenant_id, id limit 1`,
    );
    const profile = profiles.rows[0];
    const claims = { sub: profile.id, role: 'authenticated', aal: 'aal2' };
    const marker = new Error('rollback');

    await expect(
      withSession(claims, async (tx) => {
        const updated = await tx.execute(
          sql`update public.profiles set full_name = ${`${profile.full_name} (it)`}
              where id = ${profile.id}
              returning id`,
        );
        expect(updated.rows).toHaveLength(1);
        throw marker;
      }),
    ).rejects.toBe(marker);

    const after = await db.execute<{ full_name: string }>(
      sql`select full_name from public.profiles where id = ${profile.id}`,
    );
    expect(after.rows[0].full_name).toBe(profile.full_name);
  });
});
