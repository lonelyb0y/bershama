import { beforeEach, describe, expect, it, vi } from 'vitest';

const { rpc, insert } = vi.hoisted(() => ({
  rpc: vi.fn(),
  insert: vi.fn(),
}));
vi.mock('@/lib/supabase/server', () => ({
  getSupabaseApi: async () => ({ rpc }),
  getSupabase: async () => ({ from: () => ({ insert }) }),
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
  insert.mockReturnValue({
    select: () => ({
      single: async () => ({
        data: { id: '12345678-1234-4234-8234-123456789abc', name_en: 'Custom', name_ar: 'مخصص' },
        error: null,
      }),
    }),
  });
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
    expect(insert).not.toHaveBeenCalled();
  });

  it('accepts and trims names at the length bound', async () => {
    expect((await addDosageForm({ nameEn: ` ${'x'.repeat(200)} `, nameAr: ' مخصص ' })).ok).toBe(true);
    expect(insert).toHaveBeenCalledWith(expect.objectContaining({
      name_en: 'x'.repeat(200), name_ar: 'مخصص',
    }));
  });
});
