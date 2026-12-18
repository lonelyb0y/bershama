import { chmodSync, readFileSync, writeFileSync } from 'node:fs';
import { createHmac, randomUUID } from 'node:crypto';
import { expect, test } from '@playwright/test';

import { signIn } from './helpers/session';
import { homeRouteForRole } from '../src/lib/roles';
import type { AppRole } from '../src/lib/types';

type Fixture = {
  projectRef: string;
  password: string;
  cleaned: boolean;
  users: { email: string; role: string }[];
  adminTotpSecret?: string;
};
const fixturePath = process.env.E2E_ROLE_FIXTURE_FILE;
const fixture: Fixture | null = fixturePath ? JSON.parse(readFileSync(fixturePath, 'utf8')) : null;
const roles: AppRole[] = [
  'TENANT_ADMIN', 'WAREHOUSE_MANAGER', 'DISPATCHER', 'DRIVER',
  'PHARMACY_MANAGER', 'DISTRIBUTOR', 'ANALYST',
];

function authenticatorCode(secret: string, now: number) {
  const bits = [...secret.replace(/=+$/, '').toUpperCase()]
    .map((letter) => 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(letter).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from((bits.match(/.{8}/g) ?? []).map((part) => parseInt(part, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(now / 30_000)));
  const digest = createHmac('sha1', key).update(counter).digest();
  return String((digest.readUInt32BE(digest[digest.length - 1] & 15) & 0x7fffffff) % 1_000_000).padStart(6, '0');
}

// A trace records credentials and may later record MFA setup material.
test.use({ trace: 'off', screenshot: 'off' });

test.describe('isolated staging role journeys', () => {
  test.skip(!fixture, 'requires an explicitly provisioned isolated staging fixture');

  test.beforeEach(() => {
    expect(fixture?.projectRef).toBe('hhtxotmbtviwapraesuc');
    expect(fixture?.cleaned).toBe(false);
    expect(process.env.E2E_BASE_URL).toMatch(/^http:\/\/(localhost|127\.0\.0\.1):\d+$/);
  });

  for (const role of roles) {
    test(`${role}: real sign-in, reload and forbidden surface`, async ({ page }) => {
      test.setTimeout(120_000);
      const account = fixture!.users.find((user) => user.role === role)!;
      const home = homeRouteForRole(role);
      await signIn(page, account.email, fixture!.password, `**${home}`);
      await expect(page).toHaveURL(new RegExp(`/en${home}$`));
      await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
      await page.reload({ waitUntil: 'domcontentloaded' });
      await expect(page).toHaveURL(new RegExp(`/en${home}$`));
      await expect(page.getByRole('heading', { level: 1 })).toBeVisible();

      const forbidden = role === 'DRIVER' ? '/en/admin/inventory/products' : '/en/driver';
      const response = await page.goto(forbidden, { waitUntil: 'domcontentloaded' });
      expect(response?.status()).toBe(404);
    });
  }

  test('warehouse catalogue: add and reuse a custom form, edit without losing fields', async ({ page }) => {
    test.setTimeout(180_000);
    const account = fixture!.users.find((user) => user.role === 'WAREHOUSE_MANAGER')!;
    await signIn(page, account.email, fixture!.password);
    const tag = randomUUID().slice(0, 8);
    const customName = `Journey ${tag}`;
    const sku = `UI-${tag.toUpperCase()}`;
    // Fixture is reused across runs; GTIN and EDA must stay unique per created product.
    const gtin = String(parseInt(tag, 16)).padStart(10, '0').slice(-8);
    const eda = `JOURNEY-EDA-${tag}`;
    await page.goto('/en/admin/inventory/products?edit=new');
    await page.getByText('Add a product', { exact: true }).click();
    const form = page.locator('form').filter({ has: page.getByTestId('register-search') });
    await form.getByRole('button', { name: 'Add a form', exact: true }).click();
    await form.getByLabel('New form name (English)').fill(customName);
    await form.getByLabel('New form name (Arabic)').fill(`شكل ${tag}`);
    await form.getByRole('button', { name: 'Add a form', exact: true })
      .filter({ hasText: 'Add a form' }).click();
    const picker = form.getByRole('combobox', { name: 'Form', exact: true });
    await expect(picker).toHaveValue(/^custom:/);
    const customId = await picker.inputValue();
    await form.getByRole('textbox', { name: /^SKU/ }).fill(sku);
    await form.getByRole('textbox', { name: /^Name \(English\)/ }).fill(`Journey Product ${tag}`);
    await form.getByRole('textbox', { name: /^Name \(Arabic\)/ }).fill(`منتج ${tag}`);
    await form.getByRole('textbox', { name: 'Brand', exact: true }).fill('Preserved Brand');
    await form.getByRole('textbox', { name: 'Strength', exact: true }).fill('500');
    await form.getByLabel(/^Pack size/).fill('12');
    await form.getByLabel(/^Shelf life \(months\)/).fill('36');
    await form.getByLabel('ATC code', { exact: true }).fill('N02BE01');
    await form.getByLabel('GTIN / barcode', { exact: true }).fill(gtin);
    await form.getByLabel('EDA registration', { exact: true }).fill(eda);
    await form.getByLabel('Controlled drug', { exact: true }).check();
    await form.getByRole('button', { name: /save|create/i }).click();
    const row = page.getByRole('row').filter({ hasText: sku });
    await expect(row).toBeVisible();
    await expect(row).toContainText(customName);
    await row.hover();
    await row.getByRole('link', { name: /edit/i }).click();
    await expect(picker).toHaveValue(customId);
    await expect(form.getByRole('textbox', { name: 'Brand', exact: true })).toHaveValue('Preserved Brand');
    await expect(form.getByLabel(/^Pack size/)).toHaveValue('12');
    await expect(form.getByLabel(/^Shelf life \(months\)/)).toHaveValue('36');
    await expect(form.getByLabel('ATC code', { exact: true })).toHaveValue('N02BE01');
    await expect(form.getByLabel('GTIN / barcode', { exact: true })).toHaveValue(gtin);
    await expect(form.getByLabel('EDA registration', { exact: true })).toHaveValue(eda);
    await expect(form.getByLabel('Controlled drug', { exact: true })).toBeChecked();
    await form.getByRole('textbox', { name: /^Name \(English\)/ }).fill(`Renamed ${tag}`);
    await form.getByLabel('Active', { exact: true }).uncheck();
    await form.getByRole('button', { name: /save/i }).click();
    await page.reload({ waitUntil: 'domcontentloaded' });
    await expect(picker).toHaveValue(customId);
    await expect(form.getByLabel('Active', { exact: true })).not.toBeChecked();
    await expect(form.getByRole('textbox', { name: /^Name \(English\)/ })).toHaveValue(`Renamed ${tag}`);
    await expect(form.getByRole('textbox', { name: 'Brand', exact: true })).toHaveValue('Preserved Brand');
    await expect(form.getByRole('textbox', { name: 'Strength', exact: true })).toHaveValue('500');
    await expect(form.getByLabel(/^Pack size/)).toHaveValue('12');
    await expect(form.getByLabel(/^Shelf life \(months\)/)).toHaveValue('36');
    await expect(form.getByLabel('ATC code', { exact: true })).toHaveValue('N02BE01');
    await expect(form.getByLabel('GTIN / barcode', { exact: true })).toHaveValue(gtin);
    await expect(form.getByLabel('EDA registration', { exact: true })).toHaveValue(eda);
    await expect(form.getByLabel('Controlled drug', { exact: true })).toBeChecked();

    await page.goto('/en/admin/inventory/products?edit=new');
    await page.getByText('Add a product', { exact: true }).click();
    await picker.selectOption(customId);
    await expect(picker.getByRole('option', { selected: true })).toContainText(customName);
  });

  test('admin MFA: real enrollment, session upgrade and reload persistence', async ({ page }) => {
    test.setTimeout(120_000);
    const account = fixture!.users.find((user) => user.role === 'TENANT_ADMIN')!;
    expect(authenticatorCode('GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ', 59_000)).toBe('287082');
    await signIn(page, account.email, fixture!.password);
    await page.goto('/en/settings#admin-mfa');
    const panel = page.locator('#admin-mfa');
    if (!fixture!.adminTotpSecret) {
      const enrollment = page.waitForResponse((response) =>
        response.request().method() === 'POST' && /\/auth\/v1\/factors$/.test(response.url()));
      await panel.getByRole('button', { name: 'Set up authenticator' }).click();
      await enrollment;
      const secret = (await panel.getByTestId('mfa-setup-secret').textContent())!.trim();
      expect(secret.length > 10).toBe(true);
      // Only synthetic fixture material, owner-readable, never trace/screenshots.
      const state = JSON.parse(readFileSync(fixturePath!, 'utf8'));
      state.adminTotpSecret = secret;
      writeFileSync(fixturePath!, JSON.stringify(state, null, 2));
      chmodSync(fixturePath!, 0o600);
      fixture!.adminTotpSecret = secret;
    }
    const responsePromise = page.waitForResponse((response) =>
      response.request().method() === 'POST' && /\/auth\/v1\/factors\/[^/]+\/verify$/.test(response.url()));
    await panel.getByLabel('6-digit authenticator code').fill(authenticatorCode(fixture!.adminTotpSecret!, Date.now()));
    await panel.getByRole('button', { name: 'Verify code' }).click();
    const response = await responsePromise;
    expect(response.ok()).toBe(true);
    const session = await response.json();
    const claims = JSON.parse(Buffer.from(session.access_token.split('.')[1], 'base64url').toString());
    expect(claims.aal).toBe('aal2');
    await expect(panel.getByRole('status')).toHaveText('This session is verified. Admin changes are enabled.');
    await expect(panel.getByTestId('mfa-setup-secret')).toHaveCount(0);
    await page.reload({ waitUntil: 'domcontentloaded' });
    await expect(panel.getByRole('status')).toHaveText('This session is verified. Admin changes are enabled.');
    // The server-side admin layout reads the session cookie, not the browser SDK.
    await page.goto('/en/admin', { waitUntil: 'domcontentloaded' });
    await expect(page.getByTestId('admin-mfa-notice')).toHaveCount(0);
  });

  test('admin analytics: the lazily mounted chart stays inside its fixed panel', async ({ page }) => {
    test.setTimeout(120_000);
    const account = fixture!.users.find((user) => user.role === 'TENANT_ADMIN')!;
    await signIn(page, account.email, fixture!.password);
    await page.goto('/en/admin/analytics', { waitUntil: 'domcontentloaded' });
    const panel = page.getByTestId('stock-value-chart-panel');
    await panel.scrollIntoViewIfNeeded();
    const chart = page.getByTestId('bar-trend-chart');
    await expect(chart).toBeVisible({ timeout: 30_000 });
    const panelBox = (await panel.boundingBox())!;
    const chartBox = (await chart.boundingBox())!;
    // The 2/1 aspect ratio used to make the chart taller than the 280px panel
    // and paint over the table below once the lazy boundary activated.
    expect(chartBox.y + chartBox.height).toBeLessThanOrEqual(panelBox.y + panelBox.height + 1);
    expect(chartBox.x + chartBox.width).toBeLessThanOrEqual(panelBox.x + panelBox.width + 1);
  });
});
