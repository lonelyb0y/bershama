// @vitest-environment jsdom
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { beforeEach, expect, it, vi } from 'vitest';
import type { Database } from '@/lib/database.types';

const fixtures = vi.hoisted(() => ({
  products: [] as Record<string, unknown>[],
  forms: [] as Record<string, unknown>[],
  rpc: vi.fn(),
}));

vi.mock('@/lib/supabase/server', () => ({
  getSupabaseApi: async () => ({ rpc: fixtures.rpc }),
  getSupabase: async () => ({
    from: (table: string) => {
      let columns = '*';
      const filters: [string, unknown][] = [];
      const result = () => {
        const rows = table === 'products' ? fixtures.products : table === 'dosage_forms' ? fixtures.forms : [];
        return { data: rows.filter((row) => filters.every(([key, value]) => row[key] === value))
          .map((row) => columns === '*' ? row : Object.fromEntries(
            columns.split(',').map((key) => [key.trim(), row[key.trim()]]),
          )), error: null };
      };
      const query = {
        select: (value: string) => { columns = value; return query; },
        eq: (key: string, value: unknown) => { filters.push([key, value]); return query; },
        order: () => query,
        limit: async () => result(),
        then: (resolve: (value: ReturnType<typeof result>) => unknown) => Promise.resolve(result()).then(resolve),
      };
      return query;
    },
  }),
}));
vi.mock('@/lib/session', () => ({ getSession: async () => ({ role: 'TENANT_ADMIN' }) }));
vi.mock('next-intl/server', () => ({
  getLocale: async () => 'en',
  getTranslations: async () => (key: string) => key,
  setRequestLocale: vi.fn(),
}));
vi.mock('next/cache', () => ({ revalidatePath: vi.fn() }));
vi.mock('@/i18n/routing', () => ({
  Link: ({ href, children, ...props }: React.ComponentProps<'a'>) => <a href={href} {...props}>{children}</a>,
}));
vi.mock('@/components/inventory/location-form', () => ({ LocationForm: () => null }));
vi.mock('@/components/inventory/register-lookup', () => ({ RegisterLookup: () => null }));

import ProductsPage from './page';

const firstId = '12345678-1234-4234-8234-123456789abc';
const secondId = '22345678-1234-4234-8234-123456789abc';
const inactiveId = '32345678-1234-4234-8234-123456789abc';
const otherInactiveId = '42345678-1234-4234-8234-123456789abc';
const product: Database['public']['Tables']['products']['Row'] = {
  id: firstId, tenant_id: 'tenant', sku: 'SKU-1', name_en: 'Product one', name_ar: 'منتج',
  generic_name_en: 'Generic', generic_name_ar: 'عام', brand: 'Brand', form: 'UNSPECIFIED',
  dosage_form_id: inactiveId, strength: '250', strength_unit: 'mg', pack_size: 12, uom: 'STRIP',
  atc_code: 'N02BE01', gtin: '12345678', eda_reg_no: 'EDA-123',
  requires_prescription: true, is_controlled: true, is_cold_chain: true,
  shelf_life_months: 36, sell_price_minor: 12345, is_active: true,
  created_at: '', updated_at: '', drug_class: null, is_serialised: false,
  manufacturer: null, source: null,
};
const page = (edit = firstId) => ProductsPage({
  params: Promise.resolve({ locale: 'en' }), searchParams: Promise.resolve({ edit }),
});

beforeEach(() => {
  fixtures.products = [product, { ...product, id: secondId, sku: 'SKU-2', name_en: 'Product two', dosage_form_id: null, form: 'CAPSULE' }];
  fixtures.forms = [
    { id: inactiveId, name_en: 'Retired form', name_ar: 'قديم', is_active: false },
    { id: otherInactiveId, name_en: 'Other retired form', name_ar: 'آخر', is_active: false },
    { id: '52345678-1234-4234-8234-123456789abc', name_en: 'Active form', name_ar: 'نشط', is_active: true },
  ];
  vi.clearAllMocks();
  fixtures.rpc.mockResolvedValue({ error: null });
});

it.each([true, false])('preserves every non-default edit field through a name-only save (is_active=%s)', async (isActive) => {
  fixtures.products[0] = { ...product, is_active: isActive };
  render(await page());
  expect(screen.getByRole('checkbox', { name: 'form.isActive' })).toHaveProperty('checked', isActive);
  fireEvent.change(screen.getByLabelText(/form.nameEn/), { target: { value: 'Renamed' } });
  fireEvent.click(screen.getByRole('button', { name: 'form.submit' }));
  await waitFor(() => expect(fixtures.rpc).toHaveBeenCalledWith('update_product', expect.objectContaining({
    p_id: firstId, p_name_en: 'Renamed', p_brand: 'Brand', p_pack_size: 12,
    p_atc_code: 'N02BE01', p_gtin: '12345678', p_eda_reg_no: 'EDA-123',
    p_is_controlled: true, p_shelf_life_months: 36, p_sell_price_minor: 12345,
    p_dosage_form_id: inactiveId, p_form: 'UNSPECIFIED', p_is_active: isActive,
  })));
});

it('remounts the form when navigating to a different product or to new', async () => {
  const view = render(await page());
  const select = screen.getAllByRole('combobox')[0];
  fireEvent.change(select, { target: { value: 'DROPS' } });
  view.rerender(await page(secondId));
  expect(screen.getByLabelText(/form.sku/)).toHaveValue('SKU-2');
  expect(screen.getByRole('combobox', { name: 'form.form' })).toHaveValue('CAPSULE');
  view.rerender(await page('new'));
  expect(screen.getByLabelText(/form.sku/)).toHaveValue('');
  expect(screen.getByRole('combobox', { name: 'form.form' })).toHaveValue('TABLET');
  // Create cannot set Active or sell price (create_product does not accept
  // them), so those controls are edit-only rather than silently discarded.
  expect(screen.queryByRole('checkbox', { name: 'form.isActive' })).toBeNull();
  expect(screen.queryByLabelText(/form.sellPrice/)).toBeNull();
});

it('keeps inactive reference labels and selection but prevents newly assigning inactive forms', async () => {
  const view = render(await page());
  expect(screen.getByRole('cell', { name: 'Retired form' })).toBeInTheDocument();
  const select = screen.getByRole('combobox', { name: 'form.form' });
  expect(select).toHaveValue(`custom:${inactiveId}`);
  expect(screen.getByRole('option', { name: 'Retired form · قديم' })).not.toBeDisabled();
  expect(screen.getByRole('option', { name: 'Other retired form · آخر' })).toBeDisabled();
  view.rerender(await page('new'));
  expect(screen.getByRole('option', { name: 'Retired form · قديم' })).toBeDisabled();
});

it('shows a rejected save and associates the error with the labeled picker', async () => {
  fixtures.rpc.mockResolvedValue({ error: { code: '23514', message: 'Dosage form is inactive' } });
  // Avoid unrelated legacy ATC validation masking the database failure.
  fixtures.products[0] = { ...product, atc_code: null };
  render(await page());
  fireEvent.click(screen.getByRole('button', { name: 'form.submit' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('Dosage form is inactive');
  const select = screen.getByRole('combobox', { name: 'form.form' });
  expect(select).toHaveAttribute('aria-invalid', 'true');
  expect(select).toHaveAccessibleDescription('Dosage form is inactive');
  expect(select.closest('details')).toHaveAttribute('open');
});
