// @vitest-environment jsdom
import type { ReactNode } from 'react';
import { render, screen } from '@testing-library/react';
import { beforeEach, expect, it, vi } from 'vitest';
import SettingsPage from '@/app/[locale]/settings/page';
import AdminLayout from '@/app/[locale]/admin/layout';
import { getSession } from '@/lib/session';
import { getSupabase } from '@/lib/supabase/server';

vi.mock('@/lib/session', () => ({ getSession: vi.fn() }));
vi.mock('@/lib/supabase/server', () => ({ getSupabase: vi.fn() }));
vi.mock('next-intl/server', () => ({
  getTranslations: async () => (key: string) => key,
  setRequestLocale: vi.fn(),
}));
vi.mock('@/i18n/routing', () => ({
  isLocale: (locale: string) => locale === 'en' || locale === 'ar',
  Link: ({ href, children }: { href: string; children: ReactNode }) => <a href={href}>{children}</a>,
}));
// The shell's existing auth guard is not under test; only the additive notice is.
vi.mock('@/components/authenticated-shell', () => ({
  AuthenticatedShell: ({ children }: { children: ReactNode }) => <main>{children}</main>,
}));
vi.mock('@/components/auth/admin-mfa-panel', () => ({
  AdminMfaPanel: () => <section aria-label="MFA settings" />,
}));
vi.mock('@/components/theme-toggle', () => ({ ThemeToggle: () => null }));
vi.mock('@/components/settings/language-picker', () => ({ LanguagePicker: () => null }));
vi.mock('@/components/settings/notifications-form', () => ({ NotificationsForm: () => null }));
vi.mock('@/components/settings/profile-form', () => ({ ProfileForm: () => null }));
vi.mock('@/components/settings/sign-out-everywhere', () => ({ SignOutEverywhere: () => null }));

const level = vi.fn();
beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(getSession).mockResolvedValue({ role: 'TENANT_ADMIN' } as never);
  vi.mocked(getSupabase).mockResolvedValue({ auth: { mfa: { getAuthenticatorAssuranceLevel: level } } } as never);
  level.mockResolvedValue({ data: { currentLevel: 'aal1', nextLevel: 'aal2' }, error: null });
});

it('makes MFA available in settings for tenant admins', async () => {
  render(await SettingsPage({ params: Promise.resolve({ locale: 'en' }) }));
  expect(screen.getByRole('region', { name: 'MFA settings' })).toBeInTheDocument();
});

it.each(['PHARMACY_MANAGER', 'DISTRIBUTOR', 'DRIVER', 'WAREHOUSE_MANAGER', 'DISPATCHER', 'ANALYST'])(
  'does not add admin MFA to %s settings',
  async (role) => {
    vi.mocked(getSession).mockResolvedValue({ role } as never);
    render(await SettingsPage({ params: Promise.resolve({ locale: 'en' }) }));
    expect(screen.queryByRole('region', { name: 'MFA settings' })).toBeNull();
    expect(screen.getByRole('heading', { level: 1 })).toBeInTheDocument();
  },
);

it('offers aal1 admins a settings anchor without removing read content', async () => {
  render(await AdminLayout({ params: Promise.resolve({ locale: 'en' }), children: <p>Readable inventory</p> }));
  expect(screen.getByRole('link', { name: 'settingsLink' })).toHaveAttribute('href', '/settings#admin-mfa');
  expect(screen.getByText('Readable inventory')).toBeVisible();
});

it('does not show the notice when the real assurance is already aal2', async () => {
  level.mockResolvedValue({ data: { currentLevel: 'aal2' }, error: null });
  render(await AdminLayout({ params: Promise.resolve({ locale: 'en' }), children: <p>Readable inventory</p> }));
  expect(screen.queryByRole('link', { name: 'settingsLink' })).toBeNull();
  expect(screen.getByText('Readable inventory')).toBeVisible();
});

it('keeps reads and the settings link when the assurance check fails', async () => {
  level.mockRejectedValue(new Error('auth temporarily unavailable'));
  render(await AdminLayout({ params: Promise.resolve({ locale: 'ar' }), children: <p>Readable inventory</p> }));
  expect(screen.getByRole('link', { name: 'settingsLink' })).toBeVisible();
  expect(screen.getByText('Readable inventory')).toBeVisible();
});

it('does not check MFA or add the notice for other admin-surface roles', async () => {
  vi.mocked(getSession).mockResolvedValue({ role: 'ANALYST' } as never);
  render(await AdminLayout({ params: Promise.resolve({ locale: 'en' }), children: <p>Readable inventory</p> }));
  expect(screen.queryByRole('link', { name: 'settingsLink' })).toBeNull();
  expect(getSupabase).not.toHaveBeenCalled();
  expect(screen.getByText('Readable inventory')).toBeVisible();
});
