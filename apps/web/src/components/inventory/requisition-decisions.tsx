'use client';

import { useActionState } from 'react';

import {
  approveRequisition,
  rejectRequisition,
  submitRequisition,
  type RequisitionActionResult,
} from '@/app/[locale]/admin/inventory/requisitions/actions';

const OK: RequisitionActionResult = { ok: true, errors: [] };

/**
 * The one decision this requisition is waiting for.
 *
 * A draft is submitted by the person who raised it; a submitted request is
 * approved (which is the allocation) or rejected with a reason by the warehouse.
 * The status and role checks here decide which button to offer, never whether the
 * action is allowed -- the database does that, and its refusal is shown rather than
 * swallowed. The previous version rendered forms whose action did nothing, so a
 * manager could click approve all day and the request never moved.
 */
export function RequisitionDecisions({
  id,
  status,
  canSubmit,
  canApprove,
  labels,
  messages,
}: {
  id: string;
  status: string;
  canSubmit: boolean;
  canApprove: boolean;
  labels: {
    submit: string;
    approve: string;
    approveHint: string;
    reject: string;
    rejectReason: string;
  };
  messages: Record<string, string>;
}) {
  const [submitState, submit, submitting] = useActionState(submitRequisition, OK);
  const [approveState, approve, approving] = useActionState(approveRequisition, OK);
  const [rejectState, reject, rejecting] = useActionState(rejectRequisition, OK);

  const errorTextFor = (state: RequisitionActionResult) => {
    if (state.ok) return null;
    const error = state.errors[0];
    if (!error) return null;
    return (
      (state.code ? messages[state.code] : undefined) ??
      messages[error.message] ??
      messages.unknown ??
      error.message
    );
  };

  if (status === 'DRAFT' && canSubmit) {
    const submitError = errorTextFor(submitState);
    return (
      <div className="mt-4">
        {submitError && (
          <p role="alert" className="mb-2 rounded-lg border border-red-500/40 bg-red-500/5 p-3 text-sm text-red-600">
            {submitError}
          </p>
        )}
        <form action={submit}>
          <input type="hidden" name="requisitionId" value={id} />
          <button
            type="submit"
            disabled={submitting}
            className="w-full rounded-xl bg-[var(--color-brand-600)] px-4 py-2 text-sm font-medium text-white disabled:opacity-60"
          >
            {labels.submit}
          </button>
        </form>
      </div>
    );
  }

  if (status === 'SUBMITTED' && canApprove) {
    const approveError = errorTextFor(approveState);
    const rejectError = errorTextFor(rejectState);
    return (
      <div className="mt-4 space-y-3">
        {approveError && (
          <p role="alert" className="rounded-lg border border-red-500/40 bg-red-500/5 p-3 text-sm text-red-600">
            {approveError}
          </p>
        )}
        <form action={approve}>
          <input type="hidden" name="requisitionId" value={id} />
          <button
            type="submit"
            disabled={approving}
            className="w-full rounded-xl bg-[var(--color-brand-600)] px-4 py-2 text-sm font-medium text-white disabled:opacity-60"
          >
            {labels.approve}
          </button>
          <p className="mt-1 text-[11px] leading-snug text-[var(--text-muted)]">{labels.approveHint}</p>
        </form>
        {rejectError && (
          <p role="alert" className="rounded-lg border border-red-500/40 bg-red-500/5 p-3 text-sm text-red-600">
            {rejectError}
          </p>
        )}
        <form action={reject} className="space-y-2">
          <input type="hidden" name="requisitionId" value={id} />
          <label className="pf-field block">
            <span className="pf-field__label">{labels.rejectReason}</span>
            <textarea name="note" required rows={2} className="w-full rounded-2xl border px-3 text-sm" />
          </label>
          <button
            type="submit"
            disabled={rejecting}
            className="w-full rounded-xl border border-[var(--border)] px-4 py-2 text-sm font-medium text-[var(--text)] disabled:opacity-60"
          >
            {labels.reject}
          </button>
        </form>
      </div>
    );
  }

  return null;
}
