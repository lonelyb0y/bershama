import { getTranslations, setRequestLocale } from 'next-intl/server';
import { notFound } from 'next/navigation';

import { sql } from 'drizzle-orm';

import { queryRows, withUserSession } from '@/lib/data';
import { getSession } from '@/lib/session';
import { ROLES_BY_SURFACE } from '@/lib/roles';
import { RequisitionQueue } from '@/components/inventory/requisition-queue';
import { NewRequisitionForm } from '@/components/inventory/new-requisition-form';
import type { Locale } from '@/i18n/routing';
import type { Database } from '@/lib/database.types';

type RequisitionRow = Database['public']['Tables']['requisitions']['Row'];
type FacilityRow = Database['public']['Tables']['facilities']['Row'];

export default async function PharmacyDashboard({
  params,
}: {
  params: Promise<{ locale: Locale }>;
}) {
  const { locale } = await params;
  setRequestLocale(locale);

  const t = await getTranslations('pharmacy');
  const requests = await getTranslations('requisitions');
  const session = await getSession();
  if (!session) notFound();

  if (!ROLES_BY_SURFACE.pharmacy.includes(session.role)) notFound();

  const today = new Date();
  const todayIso = today.toISOString().slice(0, 10);
  const horizonIso = new Date(today.getTime() + 30 * 86_400_000).toISOString().slice(0, 10);

  const [rows, facilityList, deliveredStops, expiringBatches] = await withUserSession((tx) =>
    Promise.all([
      queryRows<RequisitionRow>(
        tx,
        sql`select id, code, status, justification, requested_at, decided_at, facility_id
            from requisitions
            where tenant_id = ${session.tenantId}
            order by requested_at desc, id
            limit 50`,
      ),
      queryRows<FacilityRow>(
        tx,
        sql`select id, name_en, name_ar, code, kind
            from facilities
            where tenant_id = ${session.tenantId} and kind = 'PHARMACY' and is_active`,
      ),
      // A requisition keeps ALLOCATED after it is delivered: the stop carries the
      // delivery fact. Counting the requisition status would always report zero.
      queryRows<{ requisition_id: string | null }>(
        tx,
        sql`select requisition_id
            from delivery_stops
            where tenant_id = ${session.tenantId}
              and status = 'DELIVERED'
              and requisition_id is not null`,
      ),
      queryRows<{ count: number }>(
        tx,
        sql`select count(*)::int as count
            from batches
            where tenant_id = ${session.tenantId}
              and status = 'RELEASED'
              and deleted_at is null
              and expiry_date >= ${todayIso}
              and expiry_date <= ${horizonIso}`,
      ),
    ]),
  );

  const deliveredIds = new Set(
    deliveredStops
      .map((s) => s.requisition_id)
      .filter((id): id is string => id !== null),
  );

  const waiting = rows.filter((r) => r.status === 'SUBMITTED' || r.status === 'DRAFT').length;
  const allocated = rows.filter((r) => r.status === 'ALLOCATED' && !deliveredIds.has(r.id)).length;
  const delivered = rows.filter((r) => deliveredIds.has(r.id)).length;
  const expiring = expiringBatches[0]?.count ?? 0;

  const facilityNames = new Map(facilityList.map((facility) => [
    facility.id, locale === 'ar' ? (facility.name_ar ?? facility.name_en) : facility.name_en,
  ]));

  return (
    <div className="bg-[var(--surface)] text-[var(--text)]">
      <section className="w-full max-w-[1400px] mx-auto px-4 sm:px-6 py-4 flex-1 flex flex-col gap-4">
        {/* ── HEADLINE & TELEMETRY SUBHEADER ── */}
        <section className="flex flex-col gap-2">
          <div className="flex flex-col md:flex-row md:items-end justify-between gap-2 pb-3 border-b border-[var(--border)]/30">
            <div>
              <div className="flex items-center gap-2 mb-1">
                <span className="font-mono text-[11px] text-[var(--text-muted)] uppercase tracking-wider">{t('console.title')}</span>
                <span className="text-[var(--text-muted)]/50">/</span>
                <span className="font-arabic text-[11px] text-[var(--text-muted)] font-normal">{t('console.arName')}</span>
              </div>
              <h1 className="pf-display text-[1.25rem] font-semibold tracking-[-0.02em] text-[var(--text)]">
                {t('title')}
              </h1>
            </div>
          </div>
        </section>

        <NewRequisitionForm
          facilities={facilityList.map((facility) => ({
            id: facility.id, nameEn: facility.name_en, nameAr: facility.name_ar,
            code: facility.code, kind: facility.kind,
          }))}
          locale={locale}
          requisitionsPath="/pharmacy/requisitions"
          labels={{
            title: requests('new.title'),
            facility: requests('new.facility'),
            justification: requests('new.justification'),
            justificationHint: requests('new.justificationHint'),
            submit: requests('new.submit'),
            facilityRequired: requests('new.facilityRequired'),
            errorSummary: requests('new.errorSummary'),
            created: requests('new.created'),
            mfaRequired: requests('new.mfaRequired'),
          }}
        />

        {/* ── FOUR OPERATIONAL FIGURE PANELS ── */}
        <section className="grid grid-cols-2 lg:grid-cols-4 gap-3">
          <div className="bg-[var(--surface-2)] border border-[var(--border)]/30 rounded-2xl p-3 lg:p-4 flex flex-col justify-between transition-colors hover:border-[var(--border)]/60 relative overflow-hidden group">
            <div className="absolute top-0 left-0 right-0 h-[2px] bg-[var(--primary)]/60" />
            <div className="flex items-center justify-between text-[var(--text-muted)] mb-1">
              <span className="font-mono text-[11px] uppercase tracking-wider font-medium">{t('panel.onOrder')}</span>
              <span className="w-4 h-4 text-[var(--primary)]" />
            </div>
            <div className="my-0.5">
              <div className="font-mono text-[1.25rem] lg:text-[1.75rem] font-bold text-[var(--text)] tracking-tight">{waiting}</div>
            </div>
            <div className="font-mono text-[11px] text-[var(--text-muted)] pt-1 border-t border-[var(--border)]/20 flex items-center gap-1">
              <span className="inline-block w-2 h-2 rounded-full bg-[var(--primary)]" />
              {t('panel.inPacking', { count: waiting })}
            </div>
          </div>
          <div className="bg-[var(--surface-2)] border border-[var(--border)]/30 rounded-2xl p-3 lg:p-4 flex flex-col justify-between transition-colors hover:border-[var(--border)]/60 relative overflow-hidden group">
            <div className="absolute top-0 left-0 right-0 h-[2px] bg-[var(--color-stock-warning)]/70" />
            <div className="flex items-center justify-between text-[var(--text-muted)] mb-1">
              <span className="font-mono text-[11px] uppercase tracking-wider font-medium">{t('panel.inTransit')}</span>
              <span className="w-4 h-4 text-[var(--color-stock-warning)]" />
            </div>
            <div className="my-0.5">
              <div className="font-mono text-[1.25rem] lg:text-[1.75rem] font-bold text-[var(--text)] tracking-tick">{allocated}</div>
            </div>
            <div className="font-mono text-[11px] text-[var(--text-muted)] pt-1 border-t border-[var(--border)]/20 flex items-center gap-1">
              <span className="inline-block w-2 h-2 rounded-full bg-[var(--color-stock-warning)]" />
              {t('panel.vanRoute')}
            </div>
          </div>
          <div className="bg-[var(--surface-2)] border border-[var(--border)]/30 rounded-2xl p-3 lg:p-4 flex flex-col justify-between transition-colors hover:border-[var(--border)]/60 relative overflow-hidden group">
            <div className="absolute top-0 left-0 right-0 h-[2px] bg-[var(--color-stock-ok)]/60" />
            <div className="flex items-center justify-between text-[var(--text-muted)] mb-1">
              <span className="font-mono text-[11px] uppercase tracking-wider font-medium">{t('panel.arrived')}</span>
              <span className="w-4 h-4 text-[var(--color-stock-ok)]" />
            </div>
            <div className="my-0.5">
              <div className="font-mono text-[1.25rem] lg:text-[1.75rem] font-bold text-[var(--color-stock-ok)] tracking-tick">{delivered}</div>
            </div>
            <div className="font-mono text-[11px] text-[var(--text-muted)] pt-1 border-t border-[var(--border)]/20 flex items-center gap-1">
              <span className="inline-block w-2 h-2 rounded-full bg-[var(--color-stock-ok)]" />
              {t('panel.verified')}
            </div>
          </div>
          <div className="bg-[var(--surface-2)] border border-[var(--border)]/30 rounded-2xl p-3 lg:p-4 flex flex-col justify-between transition-colors hover:border-[var(--border)]/60 relative overflow-hidden group">
            <div className="absolute top-0 left-0 right-0 h-[2px] bg-[var(--color-stock-ok)]/40" />
            <div className="flex items-center justify-between text-[var(--text-muted)] mb-1">
              <span className="font-mono text-[11px] uppercase tracking-wider font-medium">{t('panel.expiringSoon')}</span>
              <span className="w-4 h-4 text-[var(--color-stock-ok)]" />
            </div>
            <div className="my-0.5">
              <div className="font-mono text-[1.25rem] lg:text-[1.75rem] font-bold text-[var(--color-stock-ok)] tracking-tick">{expiring}</div>
            </div>
            <div className="font-mono text-[11px] text-[var(--color-stock-ok)] pt-1 border-t border-[var(--border)]/20 flex items-center gap-1">
              <span className="inline-block w-2 h-2 rounded-full bg-[var(--color-stock-ok)]" />
              {expiring === 0 ? t('panel.noCritical') : t('panel.expiringCount')}
            </div>
          </div>
        </section>

        {/* ── TWO-COLUMN WORKING AREA ── */}
        <section className="grid grid-cols-1 lg:grid-cols-12 gap-4 items-start">
          {/* LEFT: MY ORDERS ── */}
          <div className="lg:col-span-8 bg-[var(--surface-2)] border border-[var(--border)] rounded-3xl p-3 lg:p-4 flex flex-col shadow-sm">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-[var(--border)]/20">
              <div className="flex items-center gap-2">
                <h2 className="pf-display text-sm font-semibold tracking-tight text-[var(--text)]">{t('myOrders.title')}</h2>
                <span className="text-[11px] font-mono text-[var(--text-muted)]">{waiting} {t('myOrders.pending')}</span>
              </div>
            </div>

            <div className="overflow-y-auto custom-scroll flex-1">
              <table className="w-full text-left border-collapse">
                <thead>
                  <tr className="border-b border-[var(--border)]/30 text-[11px] font-mono text-[var(--text-muted)] uppercase tracking-wider">
                    <th className="px-3 py-2 text-left">{t('col.code')}</th>
                    <th className="px-3 py-2 text-left">{t('col.status')}</th>
                    <th className="px-3 py-2 text-left">{t('col.requested')}</th>
                    <th className="px-3 py-2 text-right">{t('col.decided')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[var(--border)]/30 text-sm text-[13px]">
                  {rows.map((row) => {
                    const displayStatus = deliveredIds.has(row.id) ? 'DELIVERED' : row.status;

                    return (
                    <tr key={row.id} className="hover:bg-[var(--surface-2)]/60 transition-colors">
                      <td className="px-3 py-2 font-mono text-[11px] font-bold text-[var(--primary)]">{row.code}</td>
                      <td className="px-3 py-2 font-mono text-[11px]">
                        <span
                          className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-mono ${
                            displayStatus === 'ALLOCATED' || displayStatus === 'DELIVERED'
                              ? 'text-[var(--color-stock-ok)] border border-[var(--color-stock-ok)]/30 bg-[var(--color-stock-ok)]/10'
                              : displayStatus === 'SUBMITTED'
                              ? 'text-[var(--color-stock-warning)] border border-[var(--color-stock-warning)]/30 bg-[var(--color-stock-warning)]/10'
                              : 'text-[var(--color-stock-critical)] border border-[var(--color-stock-critical)]/30 bg-[var(--color-stock-critical)]/10'
                          }`}
                        >
                          {t(`status.${displayStatus}`)}
                        </span>
                      </td>
                      <td className="px-3 py-2 font-mono text-[11px] text-[var(--text-muted)]">
                        {new Date(row.requested_at).toLocaleDateString(locale)}
                      </td>
                      <td className="px-3 py-2 font-mono text-[11px] text-[var(--text-muted)] text-right">
                        {row.decided_at ? new Date(row.decided_at).toLocaleDateString(locale) : '—'}
                      </td>
                    </tr>
                    );
                  })}
                  {rows.length === 0 && (
                    <tr>
                      <td colSpan={4} className="px-3 py-6 text-center text-[var(--text-muted)]">
                        {t('myOrders.empty')}
                      </td>
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>

          {/* RIGHT: REQUISITION QUEUE ── */}
          <div className="lg:col-span-4 flex flex-col gap-4">
            <RequisitionQueue
              rows={rows.map((r) => ({
                id: r.id,
                code: r.code,
                facility: facilityNames.get(r.facility_id) ?? r.facility_id.slice(0, 8),
                status: deliveredIds.has(r.id) ? 'DELIVERED' : r.status,
                statusLabel: t(`status.${deliveredIds.has(r.id) ? 'DELIVERED' : r.status}`),
                requestedAgo: '',
                justification: r.justification,
                needsDecision: r.status === 'SUBMITTED' || r.status === 'DRAFT',
              }))}
              labels={{
                code: t('column.code'),
                facility: t('column.facility'),
                status: t('column.status'),
                requested: t('column.requested'),
                justification: t('column.justification'),
                needsAction: t('filter.needsAction'),
                canWait: t('filter.canWait'),
                all: t('filter.all'),
                searchPlaceholder: t('searchPlaceholder'),
                searchLabel: t('searchLabel'),
                emptyNeedsAction: t('emptyNeedsAction'),
                emptyNeedsActionBody: t('emptyNeedsActionBody'),
                emptyAll: t('emptyAll'),
                emptyAllBody: t('emptyAllBody'),
                caption: t('caption'),
                needsActionTitle: t('myOrders.title'),
                canWaitTitle: t('recentlyResolved'),
              }}
              locale={locale}
              showFilters={false}
              requisitionsPath="/pharmacy/requisitions"
            />
          </div>
        </section>
      </section>
    </div>
  );
}
