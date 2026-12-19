// @vitest-environment jsdom
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';

const { queryRows, NewRequisitionForm, RequisitionQueue } = vi.hoisted(() => ({
  queryRows: vi.fn(),
  NewRequisitionForm: vi.fn(() => null),
  RequisitionQueue: vi.fn(() => null),
}));
vi.mock('@/lib/session', () => ({
  getSession: async () => ({ role: 'PHARMACY_MANAGER', tenantId: 'tenant-a', userId: 'requester' }),
}));
vi.mock('@/lib/data', () => ({
  withUserSession: async (fn: (tx: unknown) => Promise<unknown>) => fn({}),
  queryRows,
}));
vi.mock('next/navigation', () => ({ notFound: () => { throw new Error('NOT_FOUND'); } }));
vi.mock('next-intl/server', () => ({
  setRequestLocale: vi.fn(), getTranslations: async () => (key: string) => key,
}));
vi.mock('@/components/inventory/new-requisition-form', () => ({ NewRequisitionForm }));
vi.mock('@/components/inventory/requisition-queue', () => ({ RequisitionQueue }));

import PharmacyDashboard from './page';
afterEach(cleanup);

it('offers only active tenant pharmacies without labelling the first facility as owned', async () => {
  const facilities = [
    { id: 'warehouse', tenant_id: 'tenant-a', name_en: 'Warehouse first', code: 'WH', kind: 'WAREHOUSE', is_active: true },
    { id: 'pharmacy', tenant_id: 'tenant-a', name_en: 'Pharmacy A', name_ar: null, code: 'PA', kind: 'PHARMACY', is_active: true },
    { id: 'inactive', tenant_id: 'tenant-a', kind: 'PHARMACY', is_active: false },
    { id: 'foreign', tenant_id: 'tenant-b', kind: 'PHARMACY', is_active: true },
  ];
  const seenTenant: Array<{ table: string; tenant: unknown }> = [];
  // SQL now: the literal chunks name the table, the first bound parameter is
  // always the tenant. The facility filters are applied only when the statement
  // still contains them, so dropping one from the page fails this test.
  queryRows.mockImplementation(
    async (_tx: unknown, query: { queryChunks: Array<{ value: unknown }> }) => {
      const text = query.queryChunks
        .filter((chunk) => Array.isArray(chunk.value))
        .map((chunk) => (chunk.value as string[]).join(''))
        .join(' ');
      const params = query.queryChunks
        .filter((chunk) => !Array.isArray(chunk.value))
        .map((chunk) => String(chunk));
      const table =
        ['requisitions', 'delivery_stops', 'batches', 'facilities'].find((name) =>
          text.includes(`from ${name}`),
        ) ?? '';
      seenTenant.push({ table, tenant: params[0] });
      if (table !== 'facilities') return [];
      return facilities.filter(
        (row) =>
          row.tenant_id === params[0] &&
          (!text.includes("kind = 'PHARMACY'") || row.kind === 'PHARMACY') &&
          (!text.includes('is_active') || row.is_active),
      );
    },
  );
  render(await PharmacyDashboard({ params: Promise.resolve({ locale: 'en' }) }));
  for (const table of ['requisitions', 'delivery_stops', 'batches']) {
    const calls = seenTenant.filter((entry) => entry.table === table);
    expect(calls.length).toBeGreaterThan(0);
    expect(calls.every((entry) => entry.tenant === 'tenant-a')).toBe(true);
  }
  expect(screen.queryByText('Warehouse first')).not.toBeInTheDocument();
  expect(screen.queryByText('yourFacility')).not.toBeInTheDocument();
  const newFormProps = (NewRequisitionForm.mock.calls[0] as unknown[])[0];
  expect(newFormProps).toEqual(expect.objectContaining({
    requisitionsPath: '/pharmacy/requisitions',
    facilities: [{ id: 'pharmacy', nameEn: 'Pharmacy A', nameAr: null, code: 'PA', kind: 'PHARMACY' }],
  }));
  const queueProps = (RequisitionQueue.mock.calls[0] as unknown[])[0];
  expect(queueProps).toEqual(expect.objectContaining({
    requisitionsPath: '/pharmacy/requisitions', showFilters: false,
  }));
});
