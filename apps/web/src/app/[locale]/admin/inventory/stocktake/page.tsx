import { getTranslations, setRequestLocale } from 'next-intl/server';
import { redirect } from 'next/navigation';

import { sql } from 'drizzle-orm';

import { queryRows, withUserSession } from '@/lib/data';
import { getSession } from '@/lib/session';
import { CountSheet } from '@/components/stocktake/count-sheet';
import { submitStocktakeAction } from './actions';
import type { Locale } from '@/i18n/routing';
import type { Database } from '@/lib/database.types';

type BalanceRow = Database['public']['Tables']['stock_balances']['Row'];
type LocationRow = Database['public']['Tables']['storage_locations']['Row'];

export default async function StocktakePage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: Locale }>;
  searchParams: Promise<{ location?: string }>;
}) {
  const { locale } = await params;
  setRequestLocale(locale);

  const t = await getTranslations('stocktake');
  const session = await getSession();

  if (!session) {
    redirect(`/${locale}/login`);
  }

  const { location: locationId } = await searchParams;

  const { locationRows, sheetRows } = await withUserSession(async (tx) => {
    const locationRows = await queryRows<LocationRow>(
      tx,
      sql`select id, code, name_en, name_ar, kind
          from storage_locations
          where is_active and kind <> 'IN_TRANSIT'
          order by code`,
    );

    const selectedLocationId = locationId || locationRows[0]?.id;
    if (!selectedLocationId) return { locationRows, sheetRows: [] };

    // One join instead of balances -> batches IN (...) -> products IN (...):
    // the same rows (a left join keeps a balance whose batch is hidden by RLS
    // or deleted, exactly like the missing map entry did) without building two
    // id lists and paying two extra round trips for them.
    const rows = await queryRows<{
      batch_id: string;
      qty_on_hand: BalanceRow['qty_on_hand'];
      lot_number: string | null;
      expiry_date: string | null;
      product_id: string | null;
      name_en: string | null;
      name_ar: string | null;
    }>(
      tx,
      sql`select sb.batch_id, sb.qty_on_hand,
                 b.lot_number, b.expiry_date, b.product_id,
                 p.name_en, p.name_ar
          from stock_balances sb
          left join batches b on b.id = sb.batch_id and b.deleted_at is null
          left join products p on p.id = b.product_id
          where sb.location_id = ${selectedLocationId} and sb.qty_on_hand > 0`,
    );

    const sheetRows = rows.map((row) => ({
      batchId: row.batch_id,
      productId: row.product_id ?? row.batch_id,
      lotNumber: row.lot_number ?? '—',
      productName: (locale === 'ar' ? row.name_ar : row.name_en) ?? '—',
      expiryDate: row.expiry_date ?? '',
      qtyOnHand: row.qty_on_hand,
    }));

    return { locationRows, sheetRows };
  });

  if (locationRows.length === 0) {
    return (
      <div className="min-h-[100dvh] bg-[var(--surface)] text-[var(--text)] flex items-center justify-center">
        <div className="text-center">
          <h1 className="text-2xl font-semibold">{t('noLocations.title')}</h1>
          <p className="text-[var(--text-muted)] mt-2">{t('noLocations.body')}</p>
        </div>
      </div>
    );
  }

  const selectedLocationId = locationId || locationRows[0].id;
  const selectedLocation = locationRows.find((l) => l.id === selectedLocationId) ?? locationRows[0];

  const totalLines = sheetRows.length;

  return (
    <div className="bg-[var(--surface)] text-[var(--text)] flex flex-col overflow-x-hidden select-none">
      <section id="stocktake" className="flex-1 pt-[56px] pb-[160px] px-4 space-y-4 max-w-lg mx-auto w-full">
        <h1 className="pf-display text-sm font-semibold tracking-tight">{t('title')}</h1>
        {/* ── LOCATION HERO ── */}
        <section className="bg-[var(--surface-raised)] border border-[var(--border)] rounded-xl p-4">
          <div className="flex items-start justify-between gap-2 mb-2">
            <div>
              <div className="flex items-center gap-2">
                <h1 className="font-mono text-[16px] text-[var(--text)] font-semibold tracking-wide">
                  {selectedLocation.name_en ?? selectedLocation.code}
                </h1>
                <span className="bg-[var(--surface-2)] text-[var(--primary)] font-mono text-[11px] px-2 py-1 rounded border border-[var(--border)] font-medium">
                  {selectedLocation.code}
                </span>
              </div>
              <div className="flex items-center gap-2 mt-1">
                <p className="text-[13px] text-sm text-[var(--text-muted)]">
                  {t('location.aria', { name: selectedLocation.name_en ?? selectedLocation.code, shelf: selectedLocation.code })}
                </p>
                <span className="text-[var(--text-muted)]">•</span>
                <span className="text-[var(--text-muted)] font-mono text-[11px] flex items-center gap-1">
                  <span className="w-3 h-3 text-[var(--primary)]" />
                  {t('edaAudited')}
                </span>
              </div>
            </div>
            <div className="text-right">
              <div className="font-mono text-[13px] text-[var(--text)] font-bold">{totalLines} <span className="text-[var(--text-muted)] font-normal">lines</span></div>
            </div>
          </div>



          <div className="grid grid-cols-3 gap-2 mt-2 pt-1 border-t border-[var(--border)]">
            <div className="flex flex-col">
              <span className="text-[11px] font-mono text-[var(--text-muted)]">{t('tempProfile')}</span>
              <span className="font-mono text-[11px] text-[var(--text)] font-bold flex items-center gap-1">
                <span className="w-3 h-3 text-[var(--text-muted)]" /> 21.4°C / 44%
              </span>
            </div>
            <div className="flex flex-col">
              <span className="text-[11px] font-mono text-[var(--text-muted)]">{t('linesRemaining')}</span>
              <span className="font-mono text-[11px] text-[var(--color-stock-warning)] font-bold">
                {totalLines} {t('itemsRemaining')}
              </span>
            </div>
            <div className="flex flex-col text-right">
              <span className="text-[11px] font-mono text-[var(--text-muted)]">{t('palletId')}</span>
              <span className="font-mono text-[11px] text-[var(--text)] font-bold">—</span>
            </div>
          </div>
        </section>

        {/* ── COUNT SHEET ── */}
        <CountSheet
          locationId={selectedLocationId}
          rows={sheetRows}
          submit={submitStocktakeAction}
        />
      </section>

      {/* ── DOCKED BOTTOM NAVIGATION ── */}
      <div className="fixed bottom-0 left-0 w-full z-50 flex justify-around items-center px-3 py-1 bg-[var(--surface-raised)] border-t border-[var(--border)]">
        <a
          className="flex flex-col items-center justify-center bg-[var(--primary)] text-[var(--primary-foreground)] rounded-lg px-3 py-2 min-h-[48px] min-w-[48px] active:scale-95 transition-transform"
          href="#stocktake"
        >
          <span className="w-5 h-5 text-[var(--primary-foreground)]" />
          <span className="font-mono text-[11px] text-[var(--primary-foreground)] font-bold">{t('nav.stocktake')}</span>
        </a>
      </div>

    </div>
  );
}
