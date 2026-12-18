import { getTranslations, setRequestLocale } from 'next-intl/server';
import { notFound } from 'next/navigation';

import { getSupabase } from '@/lib/supabase/server';
import { getSession } from '@/lib/session';
import { ROLES_BY_SURFACE } from '@/lib/roles';
import { Link, type Locale } from '@/i18n/routing';
import { RequisitionDecisions } from '@/components/inventory/requisition-decisions';
import { RemoveLineButton } from '@/components/inventory/requisition-line-editor';
import { RequisitionLineEditorWithRefresh } from '@/components/inventory/requisition-line-editor-refresh';

export default async function PharmacyRequisitionPage({
  params, searchParams,
}: {
  params: Promise<{ locale: Locale }>;
  searchParams: Promise<{ open?: string }>;
}) {
  const { locale } = await params;
  setRequestLocale(locale);
  const session = await getSession();
  if (!session || !ROLES_BY_SURFACE.pharmacy.includes(session.role)) notFound();
  const { open } = await searchParams;
  if (!open) notFound();

  const t = await getTranslations('requisitions');
  const supabase = await getSupabase();
  const { data: request, error } = await supabase.from('requisitions')
    .select('id, code, facility_id, status, justification, requested_by')
    .eq('tenant_id', session.tenantId).eq('id', open).maybeSingle();
  if (error || !request) notFound();

  const [lines, products, facility] = await Promise.all([
    supabase.from('requisition_lines')
      .select('id, product_id, qty_requested')
      .eq('tenant_id', session.tenantId).eq('requisition_id', request.id),
    supabase.from('products').select('id, sku, name_en, name_ar')
      .eq('tenant_id', session.tenantId).eq('is_active', true),
    supabase.from('facilities').select('name_en, name_ar')
      .eq('tenant_id', session.tenantId).eq('id', request.facility_id).maybeSingle(),
  ]);
  if (lines.error || products.error || facility.error) throw new Error('Unable to load requisition');
  const lineList = lines.data ?? [];
  const productList = products.data ?? [];
  const productNames = new Map(productList.map((product) => [
    product.id, locale === 'ar' ? product.name_ar : product.name_en,
  ]));
  const canWrite = request.status === 'DRAFT' && request.requested_by === session.userId;

  return (
    <section className="mx-auto max-w-3xl space-y-4 px-4 py-6">
      <Link href="/pharmacy" className="text-sm underline underline-offset-2">{t('title')}</Link>
      <header className="space-y-2">
        <h1 className="pf-display text-xl font-semibold">{request.code}</h1>
        <p role="status">{t(`status.${request.status}`)}</p>
        <p>{locale === 'ar' ? (facility.data?.name_ar ?? facility.data?.name_en) : facility.data?.name_en}</p>
        {request.justification && <p>{request.justification}</p>}
      </header>

      <ul className="space-y-2">
        {lineList.map((line) => (
          <li key={line.id} className="flex items-center justify-between gap-3 rounded-lg border p-3">
            <span>{productNames.get(line.product_id) ?? line.product_id}</span>
            <span>{line.qty_requested}</span>
            {canWrite && <RemoveLineButton
              lineId={line.id}
              labels={{ remove: t('editor.remove'), removeLine: t('editor.removeLine') }}
            />}
          </li>
        ))}
      </ul>
      {lineList.length === 0 && <p>{t('editor.noLines')}</p>}
      {canWrite && <RequisitionLineEditorWithRefresh
        requisitionId={request.id}
        products={productList.map((product) => ({
          id: product.id, sku: product.sku, nameEn: product.name_en, nameAr: product.name_ar,
          alreadyOnRequest: lineList.some((line) => line.product_id === product.id),
        }))}
        canWrite={canWrite}
        labels={{
          add: t('editor.add'), product: t('editor.product'), quantity: t('editor.quantity'),
          searchProducts: t('editor.searchProducts'), noProducts: t('editor.noProducts'),
          remove: t('editor.remove'), removeLine: t('editor.removeLine'),
          qtyRequired: t('editor.qtyRequired'), qtyPositive: t('editor.qtyPositive'),
          productRequired: t('editor.productRequired'), duplicate: t('editor.duplicate'),
          errorSummary: t('editor.errorSummary'), lineAdded: t('editor.lineAdded'),
          lineRemoved: t('editor.lineRemoved'),
          errorForm: t('editor.errorForm'), errorMfaRequired: t('editor.errorMfaRequired'),
        }}
      />}
      <RequisitionDecisions
        id={request.id}
        status={request.status}
        canSubmit={canWrite}
        canApprove={false}
        labels={{
          submit: t('detail.submit'), approve: t('detail.approve'),
          approveHint: t('detail.approveHint'), reject: t('detail.reject'),
          rejectReason: t('detail.rejectReason'),
        }}
        messages={{
          emptyRequest: t('detail.errorEmpty'), notYourDraft: t('detail.errorNotYourDraft'),
          forbidden: t('detail.errorForbidden'), unknown: t('detail.errorUnknown'),
          mfaRequired: t('detail.errorMfaRequired'),
        }}
      />
    </section>
  );
}
