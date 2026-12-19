import { beforeEach, describe, expect, it, vi } from 'vitest';

const { rpc, queryRows } = vi.hoisted(() => ({
  rpc: vi.fn(),
  queryRows: vi.fn(),
}));
vi.mock('@/lib/api/rpc', () => ({
  getApiClient: async () => ({ rpc }),
  toDbError: (error: { message: string; code?: string }) => error,
}));
vi.mock('@/lib/data', () => ({
  withUserSession: async (fn: (tx: unknown) => Promise<unknown>) => fn({}),
  queryRows,
}));
vi.mock('@/lib/session', () => ({
  getSession: async () => ({ tenantId: 'tenant' }),
}));
vi.mock('next-intl/server', () => ({ getLocale: async () => 'en' }));
vi.mock('next/cache', () => ({ revalidatePath: vi.fn() }));

import { addDosageForm, saveProduct } from './actions';

function productForm() {
  const form = new FormData();
  for (const [key, value] of Object.entries({
    sku: 'SKU-1', nameEn: 'Product', nameAr: 'منتج', packSize: '12',
    shelfLifeMonths: '36', form: 'TABLET', uom: 'BOX', strengthUnit: 'mg',
  })) form.set(key, value);
  return form;
}

beforeEach(() => {
  vi.clearAllMocks();
  rpc.mockResolvedValue({ error: null });
  // Echo the inserted names back, so the test sees the values that would have
  // reached the database rather than the shape of the SQL.
  queryRows.mockImplementation(
    async (_tx: unknown, query: { queryChunks: Array<{ value: unknown }> }) => {
      const params = query.queryChunks
        .filter((chunk) => !Array.isArray(chunk.value))
        // Bound parameters are String wrappers, so String() reads the value.
        .map((chunk) => String(chunk));
      const [, , nameEn, nameAr] = params;
      return [{ id: '12345678-1234-4234-8234-123456789abc', name_en: nameEn, name_ar: nameAr }];
    },
  );
});

describe('product action boundary', () => {
  it.each([
    ['id', 'not-a-uuid'], ['id', ''], ['id', new File(['x'], 'id')],
    ['form', 'custom:'], ['form', 'custom:not-a-uuid'],
    ['form', 'UNKNOWN'], ['form', ''], ['form', new File(['x'], 'form')],
    ['strengthUnit', 'MG'], ['strengthUnit', new File(['x'], 'unit')],
    ['uom', 'unit'], ['uom', ''], ['uom', new File(['x'], 'stock')],
  ])('rejects malformed %s=%s without invoking RPC', async (field, value) => {
    const form = productForm();
    form.set(field, value);
    const result = await saveProduct({ ok: false, errors: [] }, form);
    expect(result.ok).toBe(false);
    expect(result.errors).toEqual(expect.arrayContaining([expect.objectContaining({ field })]));
    expect(rpc).not.toHaveBeenCalled();
  });

  it('passes an explicit custom UUID without inventing a legacy classification', async () => {
    const form = productForm();
    form.set('form', 'custom:12345678-1234-4234-8234-123456789abc');
    form.set('strengthUnit', '');
    expect((await saveProduct({ ok: false, errors: [] }, form)).ok).toBe(true);
    expect(rpc).toHaveBeenCalledWith('create_product', expect.objectContaining({
      p_form: 'UNSPECIFIED', p_dosage_form_id: '12345678-1234-4234-8234-123456789abc',
    }));
    expect(rpc.mock.calls[0][1]).not.toHaveProperty('p_is_active');
  });
});

describe('dosage form action boundary', () => {
  it.each([
    null, undefined, 123, 'name', {}, { nameEn: 123, nameAr: 'مخصص' },
    { nameEn: 'Custom', nameAr: [] }, { nameEn: ' ', nameAr: 'مخصص' },
    { nameEn: 'x'.repeat(201), nameAr: 'مخصص' },
    { nameEn: 'Custom', nameAr: 'س'.repeat(201) },
  ])('rejects malformed or unbounded names (%j) before writing', async (input) => {
    // Server actions receive runtime input, not the caller's TypeScript guarantees.
    const result = await addDosageForm(input as Parameters<typeof addDosageForm>[0]);
    expect(result.ok).toBe(false);
    expect(result.message).toBeTruthy();
    expect(queryRows).not.toHaveBeenCalled();
  });

  it('accepts and trims names at the length bound', async () => {
    const result = await addDosageForm({ nameEn: ` ${'x'.repeat(200)} `, nameAr: ' مخصص ' });
    expect(result.ok).toBe(true);
    expect(result.form).toMatchObject({ nameEn: 'x'.repeat(200), nameAr: 'مخصص' });
  });
});
