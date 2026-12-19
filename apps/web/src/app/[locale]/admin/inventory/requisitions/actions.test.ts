import { beforeEach, describe, expect, it, vi } from 'vitest';

const { rpc, getSession, queryRows, revalidatePath } = vi.hoisted(() => ({
  rpc: vi.fn(), getSession: vi.fn(), queryRows: vi.fn(), revalidatePath: vi.fn(),
}));
vi.mock('@/lib/api/rpc', () => ({ getApiClient: async () => ({ rpc }) }));
vi.mock('@/lib/data', () => ({
  withUserSession: async (fn: (tx: unknown) => Promise<unknown>) => fn({}),
  queryRows,
}));
vi.mock('@/lib/session', () => ({ getSession }));
vi.mock('next-intl/server', () => ({ getLocale: async () => 'en' }));
vi.mock('next/cache', () => ({ revalidatePath }));

import {
  addRequisitionLine, approveRequisition, createRequisition,
  rejectRequisition, removeRequisitionLine, submitRequisition,
} from './actions';

const initial = { ok: false, errors: [] };
const session = { role: 'PHARMACY_MANAGER', tenantId: 'tenant-a', userId: 'requester' };
const facilities = [
  { id: 'pharmacy', tenant_id: 'tenant-a', kind: 'PHARMACY', is_active: true },
  { id: 'warehouse', tenant_id: 'tenant-a', kind: 'WAREHOUSE', is_active: true },
  { id: 'inactive', tenant_id: 'tenant-a', kind: 'PHARMACY', is_active: false },
  { id: 'foreign', tenant_id: 'tenant-b', kind: 'PHARMACY', is_active: true },
];

function form(values: Record<string, string>) {
  const data = new FormData();
  Object.entries(values).forEach(([key, value]) => data.set(key, value));
  return data;
}

beforeEach(() => {
  vi.clearAllMocks();
  getSession.mockResolvedValue(session);
  rpc.mockResolvedValue({ data: { id: 'draft-id' }, error: null });
  // The facility lookup is SQL now, so the fake reads the query: the literal
  // chunks decide which conditions apply and the bound parameters carry the
  // values. Dropping a condition from the statement makes the fake looser, and
  // the tests below fail - which is the point.
  queryRows.mockImplementation(
    async (_tx: unknown, query: { queryChunks: Array<{ value: unknown }> }) => {
      const text = query.queryChunks
        .filter((chunk) => Array.isArray(chunk.value))
        .map((chunk) => (chunk.value as string[]).join(''))
        .join(' ');
      const [id, tenantId] = query.queryChunks
        .filter((chunk) => !Array.isArray(chunk.value))
        .map((chunk) => String(chunk));
      const row = facilities.find(
        (f) =>
          f.id === id &&
          (!text.includes('tenant_id =') || f.tenant_id === tenantId) &&
          (!text.includes("kind = 'PHARMACY'") || f.kind === 'PHARMACY') &&
          (!text.includes('is_active') || f.is_active),
      );
      return row ? [{ id: row.id }] : [];
    },
  );
});

describe('pharmacy create boundary', () => {
  it.each(['', 'warehouse', 'inactive', 'foreign', 'unknown'])(
    'refuses an unavailable pharmacy facility (%s) before the RPC', async (facilityId) => {
      expect((await createRequisition(initial, form({ facilityId }))).code).toBe('facilityRequired');
      expect(rpc).not.toHaveBeenCalled();
    },
  );

  it.each([null, { ...session, role: 'DRIVER' }, { ...session, role: 'ANALYST' }])(
    'refuses an absent or unauthorized session (%j)', async (identity) => {
      getSession.mockResolvedValue(identity);
      expect((await createRequisition(initial, form({ facilityId: 'pharmacy' }))).code).toBe('forbidden');
      expect(rpc).not.toHaveBeenCalled();
    },
  );

  it('creates only a draft through the existing RPC using the explicit facility', async () => {
    expect(await createRequisition(initial, form({ facilityId: 'pharmacy', justification: 'Restock' })))
      .toEqual({ ok: true, errors: [], code: 'draft-id' });
    expect(rpc).toHaveBeenCalledExactlyOnceWith('create_requisition', {
      p_facility_id: 'pharmacy', p_justification: 'Restock',
    });
  });

  it.each(['TENANT_ADMIN', 'WAREHOUSE_MANAGER'])('keeps the admin %s create contract', async (role) => {
    getSession.mockResolvedValue({ ...session, role });
    expect((await createRequisition(initial, form({ facilityId: 'warehouse' }))).ok).toBe(true);
    expect(rpc).toHaveBeenCalledWith('create_requisition', { p_facility_id: 'warehouse' });
  });
});

describe('request mutations refresh both surfaces', () => {
  it.each([
    ['create', createRequisition, { facilityId: 'pharmacy' }],
    ['add', addRequisitionLine, { requisitionId: 'draft-id', productId: 'product', qty: '2' }],
    ['submit', submitRequisition, { requisitionId: 'draft-id' }],
    ['approve', approveRequisition, { requisitionId: 'draft-id' }],
    ['reject', rejectRequisition, { requisitionId: 'draft-id', note: 'Unavailable' }],
  ] as const)('%s invalidates dashboard, editor and admin queue', async (_name, action, values) => {
    await action(initial, form(values));
    expect(revalidatePath).toHaveBeenCalledWith('/en/pharmacy');
    expect(revalidatePath).toHaveBeenCalledWith('/en/pharmacy/requisitions');
    expect(revalidatePath).toHaveBeenCalledWith('/en/admin/inventory/requisitions');
  });

  it('removal also invalidates both surfaces', async () => {
    await removeRequisitionLine(undefined, form({ lineId: 'line' }));
    expect(revalidatePath).toHaveBeenCalledWith('/en/pharmacy');
    expect(revalidatePath).toHaveBeenCalledWith('/en/pharmacy/requisitions');
    expect(revalidatePath).toHaveBeenCalledWith('/en/admin/inventory/requisitions');
  });

  it('keeps a denied submission failed rather than claiming it was submitted', async () => {
    rpc.mockResolvedValue({ error: { message: 'no DRAFT requisition foreign owned by you in this tenant' } });
    expect((await submitRequisition(initial, form({ requisitionId: 'foreign' }))).code).toBe('notYourDraft');
    expect(revalidatePath).not.toHaveBeenCalled();
  });

  it('maps the admin MFA write guard to a friendly code', async () => {
    rpc.mockResolvedValue({
      error: { code: '42501', message: 'MFA required for tenant admin writes' },
    });
    const result = await submitRequisition(initial, form({ requisitionId: 'draft-id' }));
    expect(result.code).toBe('mfaRequired');
    expect(result.ok).toBe(false);
    expect(revalidatePath).not.toHaveBeenCalled();
  });
});
