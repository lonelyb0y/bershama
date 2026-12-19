// @vitest-environment jsdom
import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';

const { getSession, queryRows, notFound } = vi.hoisted(() => ({
  getSession: vi.fn(), queryRows: vi.fn(),
  notFound: vi.fn(() => { throw new Error('NOT_FOUND'); }),
}));
vi.mock('@/lib/session', () => ({ getSession }));
vi.mock('@/lib/data', () => ({
  withUserSession: async (fn: (tx: unknown) => Promise<unknown>) => fn({}),
  queryRows,
}));
vi.mock('next/navigation', () => ({ notFound }));
vi.mock('next-intl/server', () => ({
  setRequestLocale: vi.fn(), getTranslations: async () => (key: string) => key,
}));
vi.mock('@/i18n/routing', () => ({
  Link: ({ href, children }: { href: string; children: React.ReactNode }) => <a href={href}>{children}</a>,
}));
vi.mock('@/components/inventory/requisition-line-editor-refresh', () => ({
  RequisitionLineEditorWithRefresh: ({ canWrite }: { canWrite: boolean }) =>
    canWrite ? <div data-testid="line-editor" /> : null,
}));
vi.mock('@/components/inventory/requisition-line-editor', () => ({
  RemoveLineButton: () => <button>Remove line</button>,
}));
vi.mock('@/components/inventory/requisition-decisions', () => ({
  RequisitionDecisions: ({ status, canSubmit, canApprove }: {
    status: string; canSubmit: boolean; canApprove: boolean;
  }) => <>
    {status === 'DRAFT' && canSubmit && <button>Submit</button>}
    {canApprove && <button>Approve</button>}
  </>,
}));

import PharmacyRequisitionPage from './page';

const session = { role: 'PHARMACY_MANAGER', tenantId: 'tenant-a', userId: 'requester' };
let request: Record<string, unknown>;
const queried: string[] = [];
let tables: Record<string, Record<string, unknown>[]>;

beforeEach(() => {
  vi.clearAllMocks();
  getSession.mockResolvedValue(session);
  request = {
    id: 'draft-id', code: 'REQ-001', tenant_id: 'tenant-a', requested_by: 'requester',
    status: 'DRAFT', facility_id: 'pharmacy', justification: 'Restock',
  };
  tables = {
    requisitions: [request],
    requisition_lines: [{
      id: 'line', tenant_id: 'tenant-a', requisition_id: 'draft-id',
      product_id: 'product', qty_requested: 2,
    }],
    products: [{
      id: 'product', tenant_id: 'tenant-a', name_en: 'Medicine', name_ar: 'دواء', sku: 'SKU', is_active: true,
    }],
    facilities: [{ id: 'pharmacy', tenant_id: 'tenant-a', name_en: 'Pharmacy A', name_ar: 'صيدلية' }],
  };
  // The reads are SQL now: the literal chunks name the table, and the bound
  // parameters carry tenant + the row id. Mirrors the statements in the page.
  queried.length = 0;
  queryRows.mockImplementation(
    async (_tx: unknown, query: { queryChunks: Array<{ value: unknown }> }) => {
      const text = query.queryChunks
        .filter((chunk) => Array.isArray(chunk.value))
        .map((chunk) => (chunk.value as string[]).join(''))
        .join(' ');
      const params = query.queryChunks
        .filter((chunk) => !Array.isArray(chunk.value))
        .map((chunk) => String(chunk));
      const table = ['requisition_lines', 'requisitions', 'products', 'facilities'].find(
        (name) => text.includes(`from ${name}`),
      );
      queried.push(table ?? '');
      const [tenantId, value] = params;
      return (tables[table ?? ''] ?? [])
        .filter(
          (row) =>
            row.tenant_id === tenantId &&
            (value === undefined || row.id === value || row.requisition_id === value),
        )
        .slice(0, text.includes('limit 1') ? 1 : undefined);
    },
  );
});
afterEach(cleanup);

const page = (open = 'draft-id') => PharmacyRequisitionPage({
  params: Promise.resolve({ locale: 'en' }), searchParams: Promise.resolve({ open }),
});

it.each([null, { ...session, role: 'DRIVER' }, { ...session, role: 'ANALYST' }])(
  'denies an absent or wrong-role session before querying (%j)', async (identity) => {
    getSession.mockResolvedValue(identity);
    await expect(page()).rejects.toThrow('NOT_FOUND');
    expect(queryRows).not.toHaveBeenCalled();
  },
);

it('denies another tenant request even when its ID is known', async () => {
  request.tenant_id = 'tenant-b';
  await expect(page()).rejects.toThrow('NOT_FOUND');
  expect(queried).toEqual(['requisitions']);
});

it('loads a request directly, shows its real lines and offers draft submission without approval', async () => {
  render(await page());
  expect(screen.getByRole('heading', { name: 'REQ-001' })).toBeInTheDocument();
  expect(screen.getByText('status.DRAFT')).toBeInTheDocument();
  expect(screen.getByText('Medicine')).toBeInTheDocument();
  expect(screen.getByTestId('line-editor')).toBeInTheDocument();
  expect(screen.getByRole('button', { name: 'Submit' })).toBeInTheDocument();
  expect(screen.queryByRole('button', { name: 'Approve' })).not.toBeInTheDocument();
  expect(screen.getByRole('link')).toHaveAttribute('href', '/pharmacy');
});

it('shows submitted status and lines without any mutation controls', async () => {
  request.status = 'SUBMITTED';
  render(await page());
  expect(screen.getByText('status.SUBMITTED')).toBeInTheDocument();
  expect(screen.getByText('Medicine')).toBeInTheDocument();
  expect(screen.queryByTestId('line-editor')).not.toBeInTheDocument();
  expect(screen.queryByRole('button')).not.toBeInTheDocument();
});

it('keeps tenant-visible requests readable without pretending another requester draft is yours', async () => {
  request.requested_by = 'other-requester';
  render(await page());
  expect(screen.getByText('Medicine')).toBeInTheDocument();
  expect(screen.queryByRole('button')).not.toBeInTheDocument();
  expect(screen.queryByTestId('line-editor')).not.toBeInTheDocument();
});
