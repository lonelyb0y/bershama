import { getTranslations, setRequestLocale } from 'next-intl/server';
import { notFound } from 'next/navigation';

import { sql } from 'drizzle-orm';

import { queryRows, withUserSession } from '@/lib/data';
import { getSession } from '@/lib/session';
import { ROLES_BY_SURFACE } from '@/lib/roles';
import { ProductForm } from '@/components/inventory/product-form';
import { LocationForm } from '@/components/inventory/location-form';
import { Link } from '@/i18n/routing';
import type { Locale } from '@/i18n/routing';
import type { Database } from '@/lib/database.types';
import type { Product } from '@/lib/types';

type ProductRow = Database['public']['Tables']['products']['Row'];

const canWrite = (role: string) =>
  role === 'TENANT_ADMIN' || role === 'WAREHOUSE_MANAGER';

export default async function ProductsPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: Locale }>;
  searchParams: Promise<{ q?: string; edit?: string }>;
}) {
  const { locale } = await params;
  setRequestLocale(locale);

  const t = await getTranslations('products');
  const session = await getSession();
  if (!session) notFound();

  if (!ROLES_BY_SURFACE.admin.includes(session.role)) notFound();

  const { q, edit } = await searchParams;
  const query = (q ?? '').trim();
  const editingId = edit === 'new' ? 'new' : edit ?? null;

  const { products, facilities, dosageForms, editingProduct } = await withUserSession(
    async (tx) => {
      const pattern = `%${query.replace(/[%_]/g, (c) => `\\${c}`)}%`;
      const [products, facilities, dosageForms, editingProduct] = await Promise.all([
        queryRows<ProductRow>(
          tx,
          sql`select id, sku, name_en, name_ar, generic_name_en, generic_name_ar, form,
                     dosage_form_id, strength, strength_unit, uom, is_cold_chain,
                     requires_prescription, is_active
              from products
              ${
                query !== ''
                  ? sql`where name_en ilike ${pattern}
                          or name_ar ilike ${pattern}
                          or sku ilike ${pattern}
                          or generic_name_en ilike ${pattern}`
                  : sql``
              }
              order by name_en
              limit 200`,
        ),
        queryRows<{ id: string; code: string; name_en: string; name_ar: string }>(
          tx,
          sql`select id, code, name_en, name_ar from facilities where is_active`,
        ),
        queryRows<{ id: string; name_en: string; name_ar: string; is_active: boolean }>(
          tx,
          sql`select id, name_en, name_ar, is_active from dosage_forms order by name_en`,
        ),
        editingId && editingId !== 'new'
          ? queryRows<ProductRow>(tx, sql`select * from products where id = ${editingId} limit 1`)
          : Promise.resolve(null),
      ]);
      return { products, facilities, dosageForms, editingProduct };
    },
  );

  const toProduct = (row: ProductRow): Product => ({
    id: row.id,
    tenantId: '',
    sku: row.sku,
    nameEn: row.name_en,
    nameAr: row.name_ar,
    genericNameEn: row.generic_name_en ?? null,
    genericNameAr: row.generic_name_ar ?? null,
    brand: row.brand ?? null,
    form: row.form,
    dosageFormId: row.dosage_form_id ?? null,
    strength: row.strength,
    strengthUnit: row.strength_unit ?? '',
    packSize: row.pack_size ?? 1,
    uom: row.uom,
    atcCode: row.atc_code ?? null,
    gtin: row.gtin ?? null,
    edaRegNo: row.eda_reg_no ?? null,
    requiresPrescription: row.requires_prescription,
    isControlled: row.is_controlled,
    isColdChain: row.is_cold_chain,
    shelfLifeMonths: row.shelf_life_months ?? 24,
    sellPriceMinor: row.sell_price_minor ?? 0,
    isActive: row.is_active,
  });

  const editingRow = editingProduct?.at(0) ?? null;
  const editing = editingRow ? toProduct(editingRow) : null;

  const displayName = (p: Pick<ProductRow, 'name_ar' | 'name_en'>) => (locale === 'ar' ? p.name_ar : p.name_en);
  const displayForm = (p: Pick<ProductRow, 'dosage_form_id' | 'form'>) =>
    dosageForms.find((d) => d.id === p.dosage_form_id)?.[locale === 'ar' ? 'name_ar' : 'name_en'] ??
    p.form;

  return (
    <div className="bg-[var(--surface)] text-[var(--text)]">
      {/* ── PAGE HEADER ── */}
      <section className="mx-auto max-w-[1720px] px-6 py-8 flex flex-col gap-4">
        <div className="flex flex-col md:flex-row md:items-end justify-between gap-3">
          <div>
            <div className="flex items-center gap-2">
              <h1 className="pf-display text-[1.5rem] font-semibold tracking-tight">
                {t('title')}
              </h1>
              <span className="px-2 py-0.5 rounded-full border border-[var(--border)]/30 text-[11px] font-mono text-[var(--primary)]">
                {t('activeFormulary')}
              </span>
            </div>
            <p className="text-[13px] text-[var(--text-muted)] mt-0.5 tracking-normal">
              {t('subtitle', { count: products.length })}
            </p>
          </div>

          {/* ── Action Cluster ── */}
          <div className="flex items-center gap-2">
            <form action="" className="relative w-full sm:w-80 flex-shrink-0">
              <span
                aria-hidden="true"
                className="absolute left-3 top-1/2 -translate-y-1/2 text-[18px] text-[var(--text-muted)]"
              >
                <span className="w-5 h-5" />
              </span>
              <input
                type="search"
                name="q"
                defaultValue={query}
                placeholder={t('searchPlaceholder')}
                aria-label={t('searchPlaceholder')}
                className="w-full h-11 pl-9 pr-8 bg-[var(--surface-2)] border border-[var(--border)] rounded-xl font-mono text-[11px] text-[var(--text)] placeholder:[var(--text-muted)]/50 focus:border-[var(--primary)] focus:ring-0 focus:outline-none transition-colors"
              />
              {query !== '' ? (
                <Link
                  href="/admin/inventory/products"
                  className="absolute right-3 top-1/2 -translate-y-1/2 px-2 py-0.5 text-[11px] font-mono rounded bg-[var(--surface-2)] border border-[var(--border)] text-[var(--text-muted)] hover:bg-[var(--surface-muted)]"
                >
                  {t('clear')}
                </Link>
              ) : null}
            </form>
            <Link
              href="/admin/inventory/products?edit=new"
              className="h-11 px-5 rounded-xl bg-[var(--primary)] text-[var(--primary-foreground)] font-mono text-[11px] font-semibold flex items-center gap-2 hover:bg-[color:var(--primary)]/90 transition-colors active:scale-[0.98] whitespace-nowrap"
            >
              <span className="w-4 h-4" />{' '}
              {t('newProduct')}
            </Link>
          </div>
        </div>

        {/* ── DENSE TABLE ── */}
        <div className="mt-4 bg-[var(--surface-raised)] border border-[var(--border)] rounded-xl overflow-hidden flex flex-col flex-1">
          <div className="overflow-x-auto w-full">
            <table data-testid="product-table" className="w-full text-left border-collapse min-w-[960px]">
              <thead>
                <tr className="bg-[var(--surface)]/50 border-b border-[var(--border)] text-[11px] font-mono text-[var(--text-muted)] uppercase tracking-wider">
                  <th className="px-3 py-2 text-left" scope="col">
                    {t('column.product')}
                  </th>
                  <th className="px-3 py-3 text-left font-mono w-28" scope="col">
                    {t('column.sku')}
                  </th>
                  <th className="px-3 py-3 text-left font-mono w-28" scope="col">
                    {t('column.form')}
                  </th>
                  <th className="px-3 py-3 text-left font-mono w-32" scope="col">
                    {t('column.strength')}
                  </th>
                  <th className="px-3 py-3 text-left font-mono w-36" scope="col">
                    {t('column.cold')}
                  </th>
                  <th className="px-3 py-3 text-left font-mono w-32" scope="col">
                    {t('column.status')}
                  </th>
                  <th className="px-3 py-3 w-16 text-right" scope="col">
                    <span className="sr-only">{t('column.actions')}</span>
                  </th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[var(--border)]/30 text-[13px] text-sm">
                {products.map((p) => {
                  const isCold = p.is_cold_chain;
                  const isActive = p.is_active;
                  const status = isActive
                    ? { label: t('status.inFormulary'), tone: 'ok' as const }
                    : { label: t('status.outOfFormulary'), tone: 'neutral' as const };
                  return (
                    <tr
                      key={p.id}
                      className="group hover:bg-[var(--surface-2)]/50 transition-colors duration-100"
                    >
                      <td className="px-3 py-3">
                        <div className="font-mono text-[13px] leading-tight text-[var(--text)] font-semibold truncate">
                          {displayName(p)}
                        </div>
                        <div className="text-[12px] leading-normal text-[var(--text-muted)] truncate">
                          {p.generic_name_en ?? p.generic_name_ar ?? ''}
                        </div>
                      </td>
                      <td className="px-3 py-3 whitespace-nowrap font-mono text-[11px] text-[var(--text-muted)]">
                        <Ltr>{p.sku}</Ltr>
                      </td>
                      <td className="px-3 py-3">
                        <span
                          className="inline-block px-2 py-0.5 rounded text-[10px] font-mono tracking-wider uppercase bg-[var(--surface-2)] text-[var(--text-muted)] border border-[var(--border)]/20"
                        >
                          {displayForm(p)}
                        </span>
                      </td>
                      <td className="px-3 py-3 whitespace-nowrap font-mono text-[11px] text-[var(--text)]">
                        {p.strength} {p.strength_unit ?? ''}
                      </td>
                      <td className="px-3 py-3 whitespace-nowrap">
                        {isCold ? (
                          <span
                            className="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10px] font-mono text-[var(--primary)] border border-[var(--primary)]/30 bg-[var(--primary)]/10"
                          >
                            <span className="w-3 h-3 text-[var(--primary)]" /> {t('coldChain')}
                          </span>
                        ) : (
                          <span className="px-2 py-0.5 text-[10px] text-[var(--text-muted)]">—</span>
                        )}
                      </td>
                      <td className="px-3 py-3 whitespace-nowrap">
                        <span
                          className={`inline-flex items-center gap-2 px-2 py-0.5 rounded-full text-[10px] font-mono ${
                            status.tone === 'ok'
                              ? 'bg-[var(--color-stock-ok)]/15 text-[var(--color-stock-ok)] border border-[var(--color-stock-ok)]/30'
                              : 'bg-[var(--color-stock-critical)]/15 text-[var(--color-stock-critical)] border border-[var(--color-stock-critical)]/30'
                          }`}
                        >
                          <span
                            className="w-1 h-1 rounded-full"
                            style={{ backgroundColor: status.tone === 'ok' ? 'var(--color-stock-ok)' : 'var(--color-stock-critical)' }}
                          />
                          {status.label}
                        </span>
                      </td>
                      <td className="px-3 py-3 text-right">
                        <Link
                          href={`/admin/inventory/products?edit=${p.id}`}
                          className="opacity-0 group-hover:opacity-100 px-3 py-1 rounded bg-[var(--surface-2)] hover:bg-[var(--primary)] hover:text-[var(--primary-foreground)] text-[var(--text)] text-[11px] font-mono transition-all duration-150 border border-[var(--border)]/30"
                          aria-label={`${t('action.edit')} ${displayName(p)}`}
                        >
                          {t('edit')}
                        </Link>
                      </td>
                    </tr>
                  );
                })}
                {products.length === 0 && (
                  <tr>
                    <td colSpan={7} className="px-3 py-6 text-center text-[var(--text-muted)]">
                      {t('empty')}
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>

          {/* ── FOOTER / PAGINATION BAND ── */}
          <div className="mt-auto border-t border-[var(--border)]/20 bg-[var(--surface)] px-4 py-2 flex flex-col sm:flex-row items-center justify-between gap-2">
            <div className="text-[11px] font-mono text-[var(--text-muted)]">
              {t('showing', { count: products.length, total: products.length })} {t('activeProducts')}
            </div>
          </div>
        </div>

        {/* ── PRODUCT / LOCATION FORM ── */}
        <div className="mt-8 max-w-[48rem]">
          <ProductForm
            key={editing?.id ?? 'new'}
            canWrite={canWrite(session.role)}
            editing={editing}
            dosageForms={dosageForms.map((d) => ({
              id: d.id,
              nameEn: d.name_en,
              nameAr: d.name_ar,
              isActive: d.is_active,
            }))}
              labels={{
                titleNew: t('form.newTitle'),
                register: {
                  title: t('form.register.title'),
                  placeholder: t('form.register.placeholder'),
                  searching: t('form.register.searching'),
                  noResults: t('form.register.noResults'),
                  use: t('form.register.use'),
                  provenance: t('form.register.provenance'),
                },
                titleEdit: t('form.editTitle'),
                sku: t('form.sku'),
                nameEn: t('form.nameEn'),
                nameAr: t('form.nameAr'),
                genericNameEn: t('form.genericNameEn'),
                genericNameAr: t('form.genericNameAr'),
                brand: t('form.brand'),
                form: t('form.form'),
                addForm: t('form.addForm'),
                newFormNameEn: t('form.newFormNameEn'),
                newFormNameAr: t('form.newFormNameAr'),
                strength: t('form.strength'),
                strengthUnit: t('form.strengthUnit'),
                packSize: t('form.packSize'),
                uom: t('form.uom'),
                atcCode: t('form.atcCode'),
                gtin: t('form.gtin'),
                edaRegNo: t('form.edaRegNo'),
                requiresPrescription: t('form.requiresPrescription'),
                isControlled: t('form.isControlled'),
                isColdChain: t('form.isColdChain'),
                shelfLifeMonths: t('form.shelfLifeMonths'),
                isActive: t('form.isActive'),
                facility: t('form.facility'),
                code: t('form.code'),
                kind: t('form.kind'),
                tempMinC: t('form.tempMinC'),
                tempMaxC: t('form.tempMaxC'),
                submit: t('form.submit'),
                cancel: t('form.cancel'),
                saved: t('form.saved'),
                created: t('form.created'),
                titleNewLocation: t('form.newLocationTitle'),
                locationSaved: t('form.locationSaved'),
                submitLocation: t('form.submitLocation'),
                sellPrice: t('form.sellPrice'),
                sellPriceHint: t('form.sellPriceHint'),
              }}
            />
            <LocationForm
              canWrite={canWrite(session.role)}
              facilities={facilities.map((f) => ({
                id: f.id,
                label: locale === 'ar' ? f.name_ar : f.name_en,
                code: f.code,
              }))}
              labels={{
                titleNewLocation: t('form.newLocationTitle'),
                locationSaved: t('form.locationSaved'),
                submitLocation: t('form.submitLocation'),
                facility: t('form.facility'),
                code: t('form.code'),
                nameEn: t('form.nameEn'),
                nameAr: t('form.nameAr'),
                kind: t('form.kind'),
                tempMinC: t('form.tempMinC'),
                tempMaxC: t('form.tempMaxC'),
                isActive: t('form.isActive'),
              }}
            />
          </div>
      </section>
    </div>
  );
}

function Ltr({ children, className }: { children: React.ReactNode; className?: string }) {
  return <bdi dir="ltr" className={className}>{children}</bdi>;
}
