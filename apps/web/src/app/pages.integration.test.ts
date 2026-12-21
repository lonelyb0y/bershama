// Runtime smoke for every ported page: calls each page function against the
// real database, as a real tenant user, so every SQL statement in the port is
// parsed and planned by Postgres. Child components are not rendered - a React
// element tree is built, not executed - which keeps this about data access.
//
// Needs the domain schema and data (the Neon rehearsal branch), so it runs only
// when DATABASE_URL is set:
//   node --env-file=../../.env.local node_modules/vitest/vitest.mjs run src/app/pages.integration.test.ts
import { describe, expect, it, vi } from 'vitest';

import { StatTile } from '@/components/ui/stat-tile';
import { CountSheet } from '@/components/stocktake/count-sheet';

const state = vi.hoisted(() => ({
  session: null as Record<string, unknown> | null,
  claims: null as Record<string, unknown> | null,
}));

vi.mock('@/lib/session', () => ({
  getSession: async () => state.session,
  getSessionClaims: async () => state.claims,
}));
vi.mock('next/navigation', () => ({
  notFound: () => {
    throw new Error('NOT_FOUND');
  },
  redirect: (url: string) => {
    throw new Error(`REDIRECT:${url}`);
  },
}));
vi.mock('next-intl/server', () => {
  const t = (key: string) => key;
  Object.assign(t, { rich: (key: string) => key, raw: (key: string) => key });
  return {
    getTranslations: async () => t,
    setRequestLocale: () => undefined,
    getLocale: async () => 'en',
  };
});
vi.mock('@/i18n/routing', () => ({
  Link: () => null,
  redirect: () => undefined,
  isLocale: () => true,
  routing: {},
}));
vi.mock('next/cache', () => ({ revalidatePath: () => undefined }));

const run = process.env.DATABASE_URL ? describe : describe.skip;

/** Every React element in a server-rendered tree, without executing anything. */
type ElementLike = { type: unknown; props: Record<string, unknown> };

function collectElements(node: unknown, out: ElementLike[] = []): ElementLike[] {
  if (Array.isArray(node)) {
    for (const child of node) collectElements(child, out);
  } else if (node && typeof node === 'object' && 'props' in node) {
    const element = node as ElementLike;
    out.push(element);
    collectElements(element.props.children, out);
  }
  return out;
}

type PageFn = (props: {
  params: Promise<{ locale: string }>;
  searchParams?: Promise<Record<string, string | undefined>>;
}) => Promise<unknown>;

function session(role: string, userId: string, tenantId: string, slug: string) {
  return {
    userId,
    tenantId,
    role,
    fullName: 'Smoke User',
    fullNameAr: null,
    phone: null,
    notifications: { expiry: true, deliveries: true, requisitions: true },
    locale: 'en',
    tenantSlug: slug,
    currencyCode: 'EGP',
    vatRate: 14,
    timezone: 'Africa/Cairo',
  };
}

run('every ported page runs its SQL against the real database', () => {
  it('renders each page as the right surface', async () => {
    const { db } = await import('@/lib/db');
    const { sql } = await import('drizzle-orm');

    // The three CI profiles (admin, driver, pharmacy) plus their tenant.
    const profiles = await db.execute<{ id: string; tenant_id: string; role: string }>(
      sql`select id, tenant_id, role from public.profiles where role in ('TENANT_ADMIN','DRIVER','PHARMACY_MANAGER') order by role`,
    );
    const byRole = (role: string) => profiles.rows.find((p) => p.role === role)!;
    const admin = byRole('TENANT_ADMIN');
    const driver = byRole('DRIVER');
    const pharmacy = byRole('PHARMACY_MANAGER');

    const tenants = await db.execute<{ id: string; slug: string }>(
      sql`select id, slug from public.tenants`,
    );
    const slugOf = (tenantId: string) => tenants.rows.find((t) => t.id === tenantId)?.slug ?? 'smoke';

    const trip = await db.execute<{ id: string; driver_id: string | null }>(
      sql`select id, driver_id from public.trips limit 1`,
    );
    const product = await db.execute<{ id: string }>(sql`select id from public.products limit 1`);
    const location = await db.execute<{ id: string }>(
      sql`select id from public.storage_locations where kind <> 'IN_TRANSIT' limit 1`,
    );

    // One draft requisition, through the real api, for the detail page to open.
    // Reused across runs so the rehearsal does not accumulate drafts.
    const { withSession } = await import('@/lib/db-session');
    const facility = await db.execute<{ id: string }>(
      sql`select id from public.facilities where tenant_id = ${pharmacy.tenant_id} and kind = 'PHARMACY' limit 1`,
    );
    const existing = await db.execute<{ id: string }>(
      sql`select id from public.requisitions where tenant_id = ${pharmacy.tenant_id} limit 1`,
    );
    let requisitionId: string | null = existing.rows[0]?.id ?? null;
    if (!requisitionId && facility.rows[0]) {
      const created = await withSession(
        { sub: pharmacy.id, role: 'authenticated', aal: 'aal2' },
        async (tx) =>
          tx.execute<{ id: string }>(
            sql`select * from api.create_requisition(p_facility_id => ${facility.rows[0].id})`,
          ),
      );
      requisitionId = (created.rows[0] as { id?: string } | undefined)?.id ?? null;
    }

    const as = (role: string, profile: { id: string; tenant_id: string }) => {
      state.session = session(role, profile.id, profile.tenant_id, slugOf(profile.tenant_id));
      state.claims = { sub: profile.id, role: 'authenticated', aal: 'aal2' };
    };
    const params = Promise.resolve({ locale: 'en' });
    const call = async (
      loader: () => Promise<{ default: unknown }>,
      searchParams: Record<string, string | undefined> = {},
    ) => {
      const Page = (await loader()).default as unknown as PageFn;
      return Page({ params, searchParams: Promise.resolve(searchParams) });
    };

    const cases: Array<[string, () => Promise<unknown>]> = [
      ['admin dashboard', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/page'), { window: '180' }); }],
      ['inventory hub', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/inventory/page')); }],
      ['batches', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/inventory/batches/page'), { status: 'RELEASED' }); }],
      ['products', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/inventory/products/page'), { q: 'a', edit: product.rows[0]?.id }); }],
      ['admin requisitions', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/inventory/requisitions/page')); }],
      ['stocktake', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/inventory/stocktake/page'), { location: location.rows[0]?.id }); }],
      ['alerts', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/alerts/page'), { mode: 'resolved', q: 'a', status: 'all' }); }],
      ['analytics', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/analytics/page'), { range: '7d' }); }],
      ['admin deliveries', async () => { as('TENANT_ADMIN', admin); return call(() => import('@/app/[locale]/admin/deliveries/page'), { run: trip.rows[0]?.id }); }],
      ['pharmacy dashboard', async () => { as('PHARMACY_MANAGER', pharmacy); return call(() => import('@/app/[locale]/pharmacy/page')); }],
      ['pharmacy requisition detail', async () => {
        as('PHARMACY_MANAGER', pharmacy);
        if (!requisitionId) return undefined; // nothing to open on this database
        return call(() => import('@/app/[locale]/pharmacy/requisitions/page'), { open: requisitionId });
      }],
      ['driver console', async () => {
        const driverId = trip.rows[0]?.driver_id;
        as('DRIVER', driverId ? { id: driverId, tenant_id: driver.tenant_id } : driver);
        return call(() => import('@/app/[locale]/driver/page'));
      }],
      ['distributor dashboard', async () => { as('DISTRIBUTOR', admin); return call(() => import('@/app/[locale]/distributor/page')); }],
    ];

    for (const [name, load] of cases) {
      await expect(load(), name).resolves.toBeDefined();
    }

    // The batches figures are one aggregate read now (C6); they must still be
    // the four canonical counts, computed under the same RLS session the page
    // runs in. The page's default expiry window is 90 days.
    as('TENANT_ADMIN', admin);
    const batchesTree = await call(() => import('@/app/[locale]/admin/inventory/batches/page'));
    const shownCounts = collectElements(batchesTree)
      .filter((el) => el.type === StatTile)
      .map((el) => Number(String(el.props.value).replace(/[^0-9.-]/g, '')));
    const expectedCounts = await withSession(
      { sub: admin.id, role: 'authenticated', aal: 'aal2' },
      async (tx) => {
        const today = new Date();
        const todayIso = today.toISOString().slice(0, 10);
        const horizonIso = new Date(today.getTime() + 90 * 86_400_000).toISOString().slice(0, 10);
        const result = await tx.execute<{
          total: number;
          expiring: number;
          expired: number;
          quarantined: number;
        }>(sql`select count(*)::int as total,
                  count(*) filter (
                    where status in ('RELEASED', 'QUARANTINED')
                      and expiry_date >= ${todayIso}
                      and expiry_date <= ${horizonIso}
                  )::int as expiring,
                  count(*) filter (where expiry_date <= ${todayIso})::int as expired,
                  count(*) filter (where status = 'QUARANTINED')::int as quarantined
           from public.batches where deleted_at is null`);
        return result.rows[0];
      },
    );
    expect(shownCounts).toEqual([
      expectedCounts.total,
      expectedCounts.expiring,
      expectedCounts.expired,
      expectedCounts.quarantined,
    ]);

    // The stocktake sheet is one join now (C10); it must still show exactly the
    // rows the old three-query composition produced (balances -> batches IN ->
    // products IN), under the same RLS session.
    as('TENANT_ADMIN', admin);
    const tenantLocation = await db.execute<{ id: string }>(
      sql`select id from public.storage_locations
          where tenant_id = ${admin.tenant_id} and is_active and kind <> 'IN_TRANSIT'
          limit 1`,
    );
    const stocktakeLocationId = tenantLocation.rows[0]?.id;
    if (stocktakeLocationId) {
      const stocktakeTree = await call(
        () => import('@/app/[locale]/admin/inventory/stocktake/page'),
        { location: stocktakeLocationId },
      );
      const sheet = collectElements(stocktakeTree).find((el) => el.type === CountSheet);
      const expectedSheetRows = await withSession(
        { sub: admin.id, role: 'authenticated', aal: 'aal2' },
        async (tx) => {
          const balances = await tx.execute<{ batch_id: string; qty_on_hand: unknown }>(
            sql`select batch_id, qty_on_hand from public.stock_balances
                where location_id = ${stocktakeLocationId} and qty_on_hand > 0`,
          );
          const batchIds = balances.rows.map((b) => b.batch_id);
          const batchRows = batchIds.length
            ? (
                await tx.execute<{
                  id: string;
                  lot_number: string;
                  expiry_date: string;
                  product_id: string;
                }>(sql`select id, lot_number, expiry_date, product_id from public.batches
                       where deleted_at is null
                         and id in (${sql.join(batchIds.map((id) => sql`${id}`), sql`, `)})`)
              ).rows
            : [];
          const productIds = batchRows.map((b) => b.product_id);
          const productRows = productIds.length
            ? (
                await tx.execute<{ id: string; name_en: string }>(
                  sql`select id, name_en from public.products
                      where id in (${sql.join(productIds.map((id) => sql`${id}`), sql`, `)})`,
                )
              ).rows
            : [];
          const nameById = new Map(productRows.map((p) => [p.id, p.name_en]));
          return balances.rows.map((balance) => {
            const batch = batchRows.find((b) => b.id === balance.batch_id);
            return {
              batchId: batch?.id ?? balance.batch_id,
              productId: batch?.product_id ?? balance.batch_id,
              lotNumber: batch?.lot_number ?? '—',
              productName: nameById.get(batch?.product_id ?? '') ?? '—',
              expiryDate: batch?.expiry_date ?? '',
              qtyOnHand: balance.qty_on_hand,
            };
          });
        },
      );
      const shownSheetRows = (sheet?.props.rows ?? []) as typeof expectedSheetRows;
      // Same rows, same values; neither the old composition nor the join has an
      // ORDER BY, so compare as a multiset rather than pinning an arbitrary order.
      const byBatch = (a: { batchId: string }, b: { batchId: string }) => a.batchId.localeCompare(b.batchId);
      expect([...shownSheetRows].sort(byBatch)).toEqual([...expectedSheetRows].sort(byBatch));
    }
  }, 120_000);
});
