// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { ComponentProps } from 'react';

const { createRequisition } = vi.hoisted(() => ({ createRequisition: vi.fn() }));
vi.mock('@/app/[locale]/admin/inventory/requisitions/actions', () => ({ createRequisition }));
vi.mock('@/i18n/routing', () => ({
  Link: ({ href, children }: { href: string; children: React.ReactNode }) => <a href={href}>{children}</a>,
}));
import { NewRequisitionForm } from './new-requisition-form';
import { RequisitionQueue, type RequisitionQueueLabels } from './requisition-queue';

const labels = {
  title: 'Raise a request', facility: 'Facility', justification: 'Reason',
  justificationHint: 'Optional', submit: 'Create draft', facilityRequired: 'Choose a facility',
  errorSummary: 'Check the fields', created: 'Request created — add lines',
  mfaRequired: 'Verify your sign-in with your authenticator',
};
const queueLabels = Object.fromEntries([
  'code', 'facility', 'status', 'requested', 'justification', 'needsAction', 'canWait', 'all',
  'searchPlaceholder', 'searchLabel', 'emptyNeedsAction', 'emptyNeedsActionBody', 'emptyAll',
  'emptyAllBody', 'caption', 'needsActionTitle', 'canWaitTitle',
].map((key) => [key, key])) as unknown as RequisitionQueueLabels;
const rows = ['DRAFT', 'SUBMITTED', 'ALLOCATED'].map((status) => ({
  id: status, code: `REQ-${status}`, facility: 'Pharmacy', status, statusLabel: status,
  requestedAgo: '', justification: null, needsDecision: status === 'SUBMITTED',
}));
const routing = { requisitionsPath: '/pharmacy/requisitions' };

beforeEach(() => {
  createRequisition.mockResolvedValue({ ok: true, errors: [], code: 'draft-id' });
});
afterEach(cleanup);

describe('shared request routing', () => {
  it('shows every pharmacy status and links to the pharmacy editor when filters are hidden', () => {
    render(<RequisitionQueue rows={rows} labels={queueLabels} locale="en" showFilters={false} {...routing} />);
    expect([...new Set(screen.getAllByRole('link').map((link) => link.getAttribute('href')))]).toEqual([
      '/pharmacy/requisitions?open=DRAFT',
      '/pharmacy/requisitions?open=SUBMITTED',
      '/pharmacy/requisitions?open=ALLOCATED',
    ]);
  });

  it('preserves the admin decision filter and route by default', () => {
    render(<RequisitionQueue rows={rows} labels={queueLabels} locale="en" />);
    expect([...new Set(screen.getAllByRole('link').map((link) => link.getAttribute('href')))])
      .toEqual(['/admin/inventory/requisitions?open=SUBMITTED']);
  });

  it('requires an explicit facility and offers the pharmacy editor after creation', async () => {
    render(<NewRequisitionForm
      facilities={[{ id: 'pharmacy', nameEn: 'Pharmacy A', nameAr: null, code: 'PA', kind: 'PHARMACY' }]}
      locale="en" labels={labels} {...routing}
    />);
    fireEvent.click(screen.getByText(labels.title));
    const facility = screen.getByRole('combobox', { name: labels.facility });
    expect(facility).toHaveValue('');
    expect(facility).toBeRequired();
    fireEvent.change(facility, { target: { value: 'pharmacy' } });
    fireEvent.submit(facility.closest('form')!);
    expect(await screen.findByRole('link', { name: labels.created }))
      .toHaveAttribute('href', '/pharmacy/requisitions?open=draft-id');
  });

  it('keeps the existing admin success message when no route is supplied', async () => {
    const props: ComponentProps<typeof NewRequisitionForm> = { facilities: [], locale: 'en', labels };
    render(<NewRequisitionForm {...props} />);
    fireEvent.submit(screen.getByRole('button', { name: labels.submit }).closest('form')!);
    expect(await screen.findByRole('status')).toHaveTextContent(labels.created);
    expect(screen.queryByRole('link')).not.toBeInTheDocument();
  });
});
