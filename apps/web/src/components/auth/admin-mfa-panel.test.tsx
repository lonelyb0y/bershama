// @vitest-environment jsdom
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { NextIntlClientProvider } from 'next-intl';
import { beforeEach, expect, it, vi } from 'vitest';
import en from '@/i18n/messages/en.json';
import ar from '@/i18n/messages/ar.json';
import { getSupabaseBrowserClient } from '@/lib/supabase/client';
import { AdminMfaPanel } from './admin-mfa-panel';

vi.mock('@/lib/supabase/client', () => ({ getSupabaseBrowserClient: vi.fn() }));
const { refresh } = vi.hoisted(() => ({ refresh: vi.fn() }));
vi.mock('next/navigation', () => ({ useRouter: () => ({ refresh }) }));

const assurance = (currentLevel = 'aal1') => ({
  data: { currentLevel, nextLevel: 'aal2', currentAuthenticationMethods: [] },
  error: null,
});
const factor = (status = 'verified') => ({
  id: 'existing-totp', factor_type: 'totp', status,
  created_at: '2026-01-01', updated_at: '2026-01-01',
});
const mfa = {
  getAuthenticatorAssuranceLevel: vi.fn(),
  listFactors: vi.fn(),
  enroll: vi.fn(),
  unenroll: vi.fn(),
  challengeAndVerify: vi.fn(),
};

beforeEach(() => {
  vi.clearAllMocks();
  mfa.getAuthenticatorAssuranceLevel.mockResolvedValue(assurance());
  mfa.listFactors.mockResolvedValue({ data: { all: [], totp: [], phone: [] }, error: null });
  mfa.enroll.mockResolvedValue({
    data: {
      id: 'new-totp', type: 'totp',
      totp: {
        secret: '<private-setup-secret>',
        qr_code: 'data:image/svg+xml;utf-8,<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>',
        uri: 'otpauth://totp/test',
      },
    },
    error: null,
  });
  mfa.challengeAndVerify.mockResolvedValue({ data: {}, error: null });
  mfa.unenroll.mockResolvedValue({ data: {}, error: null });
  vi.mocked(getSupabaseBrowserClient).mockReturnValue({ auth: { mfa } } as never);
});

function show(locale: 'en' | 'ar' = 'en') {
  return render(
    <NextIntlClientProvider locale={locale} messages={locale === 'ar' ? ar : en}>
      <AdminMfaPanel />
    </NextIntlClientProvider>,
  );
}

function existing(status = 'verified') {
  mfa.listFactors.mockResolvedValue({
    data: { all: [factor(status)], totp: status === 'verified' ? [factor()] : [], phone: [] },
    error: null,
  });
}

it('enrolls only on request and displays the QR as an image, never injected SVG', async () => {
  const { container } = show();
  const setup = await screen.findByRole('button', { name: 'Set up authenticator' });
  expect(mfa.enroll).not.toHaveBeenCalled();
  await userEvent.setup().click(setup);
  expect(mfa.enroll).toHaveBeenCalledWith({ factorType: 'totp' });
  expect(await screen.findByTestId('mfa-setup-secret')).toBeVisible();
  const qr = screen.getByRole('img', { name: 'Authenticator setup QR code' });
  expect(qr.getAttribute('src')).toMatch(/^data:image\/svg\+xml;charset=utf-8,%3Csvg/);
  expect(container.querySelector('svg, script, private-setup-secret')).toBeNull();
});

it('reuses a verified factor and confirms the persisted assurance before success', async () => {
  existing();
  mfa.getAuthenticatorAssuranceLevel
    .mockResolvedValueOnce(assurance())
    .mockResolvedValue(assurance('aal2'));
  show();
  const input = await screen.findByRole('textbox', { name: '6-digit authenticator code' });
  const user = userEvent.setup();
  await user.type(input, '012345');
  await user.keyboard('{Enter}');
  expect(mfa.challengeAndVerify).toHaveBeenCalledWith({ factorId: 'existing-totp', code: '012345' });
  expect(await screen.findByText('This session is verified. Admin changes are enabled.')).toBeVisible();
  expect(mfa.enroll).not.toHaveBeenCalled();
  expect(refresh).toHaveBeenCalledOnce();
  expect(screen.queryByRole('textbox')).toBeNull();
});

it('validates six ASCII digits, associates the error, and focuses the code field', async () => {
  existing();
  show();
  const input = await screen.findByRole('textbox', { name: '6-digit authenticator code' });
  const user = userEvent.setup();
  await user.type(input, '123ab');
  await user.click(screen.getByRole('button', { name: 'Verify code' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('Enter the 6-digit code from your authenticator.');
  expect(input).toHaveAttribute('aria-invalid', 'true');
  expect(input).toHaveAccessibleDescription(expect.stringContaining('Enter the 6-digit code'));
  expect(input).toHaveFocus();
  expect(mfa.challengeAndVerify).not.toHaveBeenCalled();
});

it('keeps setup available after a verification failure without exposing raw SDK errors', async () => {
  mfa.challengeAndVerify.mockResolvedValue({ data: null, error: new Error('secret token should not render') });
  show();
  const user = userEvent.setup();
  await user.click(await screen.findByRole('button', { name: 'Set up authenticator' }));
  await user.type(screen.getByRole('textbox', { name: '6-digit authenticator code' }), '123456');
  await user.click(screen.getByRole('button', { name: 'Verify code' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('Could not verify the code');
  expect(screen.getByTestId('mfa-setup-secret')).toBeVisible();
  expect(screen.queryByText(/secret token/)).toBeNull();
  expect(screen.getByRole('button', { name: 'Verify code' })).toBeEnabled();
  expect(refresh).not.toHaveBeenCalled();
});

it('does not claim success if the saved session is still aal1', async () => {
  existing();
  show();
  const user = userEvent.setup();
  await user.type(await screen.findByRole('textbox', { name: '6-digit authenticator code' }), '123456');
  await user.click(screen.getByRole('button', { name: 'Verify code' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('The code was accepted, but this session was not upgraded');
  expect(refresh).not.toHaveBeenCalled();
});

it('offers a fresh start when a previous setup was never verified', async () => {
  existing('unverified');
  show();
  const user = userEvent.setup();
  // The code form stays for a secret that was saved; Start over is for one that was not.
  expect(await screen.findByRole('textbox', { name: '6-digit authenticator code' })).toBeInTheDocument();
  await user.click(screen.getByRole('button', { name: 'Start over' }));
  expect(mfa.unenroll).toHaveBeenCalledWith({ factorId: 'existing-totp' });
  expect(await screen.findByRole('button', { name: 'Set up authenticator' })).toBeInTheDocument();
  expect(screen.queryByRole('textbox')).toBeNull();
});

it('clears the setup secret after successful enrollment verification', async () => {
  mfa.getAuthenticatorAssuranceLevel
    .mockResolvedValueOnce(assurance())
    .mockResolvedValue(assurance('aal2'));
  show();
  const user = userEvent.setup();
  await user.click(await screen.findByRole('button', { name: 'Set up authenticator' }));
  await user.type(screen.getByRole('textbox', { name: '6-digit authenticator code' }), '123456');
  await user.click(screen.getByRole('button', { name: 'Verify code' }));
  expect(await screen.findByText('This session is verified. Admin changes are enabled.')).toBeVisible();
  expect(screen.queryByTestId('mfa-setup-secret')).toBeNull();
  expect(screen.queryByRole('img')).toBeNull();
  expect(mfa.challengeAndVerify).toHaveBeenCalledWith({ factorId: 'new-totp', code: '123456' });
});

it('detects aal2 on reload without enrollment or showing setup material', async () => {
  mfa.getAuthenticatorAssuranceLevel.mockResolvedValue(assurance('aal2'));
  show();
  expect(await screen.findByText('This session is verified. Admin changes are enabled.')).toBeVisible();
  expect(mfa.enroll).not.toHaveBeenCalled();
  expect(screen.queryByRole('textbox')).toBeNull();
  expect(screen.queryByRole('img')).toBeNull();
});

it('can continue an unverified factor after reload instead of enrolling again', async () => {
  existing('unverified');
  show();
  expect(await screen.findByRole('textbox', { name: '6-digit authenticator code' })).toBeVisible();
  expect(screen.queryByRole('button', { name: 'Set up authenticator' })).toBeNull();
  expect(mfa.enroll).not.toHaveBeenCalled();
});

it('announces a localized Arabic enrollment error and allows retry', async () => {
  mfa.enroll.mockRejectedValue(new Error('network unavailable'));
  show('ar');
  const user = userEvent.setup();
  const button = await screen.findByRole('button', { name: 'إعداد تطبيق المصادقة' });
  await user.click(button);
  expect(await screen.findByRole('alert')).toHaveTextContent('تعذّر إعداد تطبيق المصادقة. حاول مرة أخرى.');
  expect(button).toBeEnabled();
});

it('disables duplicate enrollment while the request is in flight', async () => {
  let resolve!: (value: unknown) => void;
  mfa.enroll.mockImplementationOnce(() => new Promise((done) => { resolve = done; }));
  show();
  const user = userEvent.setup();
  await user.click(await screen.findByRole('button', { name: 'Set up authenticator' }));
  expect(screen.getByRole('button', { name: 'Working…' })).toBeDisabled();
  await act(async () => { resolve({ data: null, error: new Error('failed') }); });
  expect(await screen.findByRole('alert')).toBeVisible();
});

it('announces an assurance load failure and retries without enrolling blindly', async () => {
  mfa.getAuthenticatorAssuranceLevel.mockResolvedValueOnce({ data: null, error: new Error('expired') });
  show();
  expect(await screen.findByRole('alert')).toHaveTextContent('Could not check session security');
  mfa.getAuthenticatorAssuranceLevel.mockResolvedValue(assurance());
  await userEvent.setup().click(screen.getByRole('button', { name: 'Try again' }));
  await waitFor(() => expect(screen.getByRole('button', { name: 'Set up authenticator' })).toBeEnabled());
  expect(mfa.enroll).not.toHaveBeenCalled();
});
