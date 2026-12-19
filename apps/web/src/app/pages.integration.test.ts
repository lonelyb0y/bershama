// Runtime smoke for every ported page: calls each page function against the
// real database, as a real tenant user, so every SQL statement in the port is
// parsed and planned by Postgres. Child components are not rendered - a React
// element tree is built, not executed - which keeps this about data access.
//
// Needs the domain schema and data (the Neon rehearsal branch), so it runs only
// when DATABASE_URL is set:
//   node --env-file=../../.env.local node_modules/vitest/vitest.mjs run src/app/pages.integration.test.ts
import { describe, expect, it, vi } from 'vitest';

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
  }, 120_000);
});
