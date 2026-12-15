import { expect, test } from '@playwright/test';

const locales = [
  { locale: 'en', dir: 'ltr', google: 'Continue with Google', email: 'Email address', password: 'Password' },
  { locale: 'ar', dir: 'rtl', google: 'المتابعة باستخدام Google', email: 'البريد الإلكتروني', password: 'كلمة المرور' },
] as const;

for (const { locale, dir, google, email, password } of locales) {
  for (const width of [360, 1280]) {
    test(`${locale}: sign-in controls fit and are usable at ${width}px`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 });
      await page.goto(`/${locale}/login`);
      await expect(page.locator('html')).toHaveAttribute('dir', dir);
      await expect(page.locator('html')).toHaveAttribute('lang', locale);
      await expect(page.getByLabel(email, { exact: true })).toBeEditable();
      await expect(page.getByLabel(password, { exact: true })).toBeEditable();
      const button = page.getByRole('button', { name: google, exact: true });
      await expect(button).toBeEnabled();
      expect((await button.boundingBox())?.height).toBeGreaterThanOrEqual(44);
      await button.focus();
      await expect(button).toBeFocused();
      await expect(button).toHaveCSS('outline-style', 'solid');
      expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(width);
    });
  }

  test(`${locale}: signed-out operator routes land on the matching login`, async ({ page }) => {
    for (const route of ['admin/inventory', 'pharmacy', 'driver', 'distributor']) {
      await page.goto(`/${locale}/${route}`);
      await expect(page).toHaveURL(new RegExp(`/${locale}/login(?:\\?|$)`));
    }
  });
}
