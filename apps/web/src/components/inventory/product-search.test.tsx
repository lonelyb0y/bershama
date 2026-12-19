// @vitest-environment jsdom
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { expect, it } from 'vitest';
import { ProductSearch } from './product-search';

it('filters the rendered rows instantly and reveals the empty state', async () => {
  render(
    <>
      <ProductSearch initialQuery="" placeholder="Search products" clearLabel="Clear" />
      <table>
        <tbody>
          <tr data-filter-row data-filter-text="panadol paracetamol PANADOL"><td>Panadol</td></tr>
          <tr data-filter-row data-filter-text="streptoqin streptomycin setro"><td>Streptoqin</td></tr>
          <tr data-filter-empty hidden><td>No products match.</td></tr>
        </tbody>
      </table>
    </>,
  );
  const user = userEvent.setup();
  const rows = () => Array.from(document.querySelectorAll<HTMLElement>('[data-filter-row]'));
  const empty = () => document.querySelector<HTMLElement>('[data-filter-empty]')!;

  await user.type(screen.getByRole('searchbox', { name: 'Search products' }), 'strepto');
  expect(rows()[0].hidden).toBe(true);
  expect(rows()[1].hidden).toBe(false);
  expect(empty().hidden).toBe(true);

  // Case-insensitive and matches SKU too.
  await user.clear(screen.getByRole('searchbox'));
  await user.type(screen.getByRole('searchbox', { name: 'Search products' }), 'setro');
  expect(rows()[1].hidden).toBe(false);

  await user.clear(screen.getByRole('searchbox'));
  await user.type(screen.getByRole('searchbox', { name: 'Search products' }), 'nothing-matches');
  expect(rows().every((row) => row.hidden)).toBe(true);
  expect(empty().hidden).toBe(false);

  await user.click(screen.getByRole('button', { name: 'Clear' }));
  expect(rows().every((row) => !row.hidden)).toBe(true);
  expect(empty().hidden).toBe(true);
});
