// @vitest-environment jsdom
import { cleanup, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, expect, it, vi } from 'vitest';

const { addRequisitionLine, removeRequisitionLine } = vi.hoisted(() => ({
  addRequisitionLine: vi.fn(),
  removeRequisitionLine: vi.fn(),
}));
vi.mock('@/app/[locale]/admin/inventory/requisitions/actions', () => ({
  addRequisitionLine,
  removeRequisitionLine,
}));

import { RequisitionLineEditor } from './requisition-line-editor';

const labels = {
  add: 'Add', product: 'Product', quantity: 'Quantity', searchProducts: 'Search',
  noProducts: 'None', remove: 'Remove', removeLine: 'Remove line',
  qtyRequired: 'Enter a quantity', qtyPositive: 'Above zero',
  productRequired: 'Choose product', duplicate: 'Duplicate',
  errorSummary: 'Could not add', lineAdded: 'Added', lineRemoved: 'Removed',
  errorForm: 'Could not change line', errorMfaRequired: 'Verify with MFA',
};
const products = [
  { id: 'p1', sku: 'SKU-1', nameEn: 'Medicine', nameAr: 'دواء', alreadyOnRequest: false },
];

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

it('announces the MFA guard as its own error, not as a quantity error', async () => {
  addRequisitionLine.mockResolvedValue({
    ok: false,
    errors: [{ field: 'form', message: 'mfaRequired' }],
    code: 'mfaRequired',
  });
  const user = userEvent.setup();
  render(
    <RequisitionLineEditor
      requisitionId="r1"
      products={products}
      canWrite
      onChanged={() => {}}
      labels={labels}
    />,
  );
  await user.click(screen.getByRole('radio'));
  await user.type(screen.getByRole('spinbutton'), '2');
  await user.click(screen.getByRole('button', { name: 'Add' }));

  expect(await screen.findByRole('alert')).toHaveTextContent('Verify with MFA');
  expect(screen.queryByText('Enter a quantity')).toBeNull();
  expect(screen.queryByText('Could not add')).toBeNull();
});
