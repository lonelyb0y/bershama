// @vitest-environment jsdom
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { NextIntlClientProvider } from 'next-intl';
import { beforeEach, expect, it, vi } from 'vitest';
import en from '@/i18n/messages/en.json';
import ar from '@/i18n/messages/ar.json';
import { authClient } from '@/lib/auth-client';
import { AdminMfaPanel } from './admin-mfa-panel';

vi.mock('@/lib/auth-client', () => ({
  authClient: {
    getSession: vi.fn(),
    listAccounts: vi.fn(),
    twoFactor: { enable: vi.fn(), verifyTotp: vi.fn(), disable: vi.fn() },
  },
}));
vi.mock('qrcode', () => ({ default: { toDataURL: vi.fn().mockResolvedValue('data:image/png;base64,qr') } }));
const { refresh } = vi.hoisted(() => ({ refresh: vi.fn() }));
vi.mock('next/navigation', () => ({ useRouter: () => ({ refresh }) }));

const client = authClient as unknown as {
  getSession: ReturnType<typeof vi.fn>;
  listAccounts: ReturnType<typeof vi.fn>;
  twoFactor: {
    enable: ReturnType<typeof vi.fn>;
    verifyTotp: ReturnType<typeof vi.fn>;
    disable: ReturnType<typeof vi.fn>;
  };
};

const signedIn = (twoFactorEnabled = false) => ({
  data: { user: { twoFactorEnabled } },
  error: null,
});

beforeEach(() => {
  vi.clearAllMocks();
  client.getSession.mockResolvedValue(signedIn());
  client.listAccounts.mockResolvedValue({ data: [{ providerId: 'credential' }], error: null });
  client.twoFactor.enable.mockResolvedValue({
    data: {
      method: 'totp',
      totpURI:
        'otpauth://totp/Bershama:admin%40demo.local?secret=JBSWY3DPEHPK3PXP&issuer=Bershama',
      backupCodes: ['backup-one', 'backup-two'],
    },
    error: null,
  });
  client.twoFactor.verifyTotp.mockResolvedValue({ data: {}, error: null });
  client.twoFactor.disable.mockResolvedValue({ data: {}, error: null });
});

function show(locale: 'en' | 'ar' = 'en') {
  return render(
    <NextIntlClientProvider locale={locale} messages={locale === 'ar' ? ar : en}>
      <AdminMfaPanel />
    </NextIntlClientProvider>,
  );
}

async function openSetup() {
  show();
  await screen.findByRole('button', { name: 'Set up authenticator' });
  const user = userEvent.setup();
  await user.type(screen.getByLabelText('Password'), 'correct horse');
  await user.click(screen.getByRole('button', { name: 'Set up authenticator' }));
  return user;
}

it('enrolls only on request and shows the QR, secret and recovery codes', async () => {
  const user = userEvent.setup();
  show();
  const setup = await screen.findByRole('button', { name: 'Set up authenticator' });
  expect(client.twoFactor.enable).not.toHaveBeenCalled();
  await user.type(screen.getByLabelText('Password'), 'correct horse');
  await user.click(setup);
  expect(client.twoFactor.enable).toHaveBeenCalledWith({ password: 'correct horse' });
  expect(await screen.findByTestId('mfa-setup-qr')).toHaveAttribute('src', 'data:image/png;base64,qr');
  expect(await screen.findByTestId('mfa-setup-secret')).toHaveTextContent('JBSWY3DPEHPK3PXP');
  expect(screen.getByTestId('mfa-backup-codes')).toHaveTextContent('backup-one');
});

it('requires the password before enrolling', async () => {
  show();
  await userEvent.setup().click(await screen.findByRole('button', { name: 'Set up authenticator' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('Enter your password.');
  expect(client.twoFactor.enable).not.toHaveBeenCalled();
});

it('enrolls a Google-only account without asking for a password', async () => {
  client.listAccounts.mockResolvedValue({ data: [{ providerId: 'google' }], error: null });
  show();
  const setup = await screen.findByRole('button', { name: 'Set up authenticator' });
  expect(screen.queryByLabelText('Password')).toBeNull();
  await userEvent.setup().click(setup);
  expect(client.twoFactor.enable).toHaveBeenCalledWith({});
});

it('validates six ASCII digits, associates the error, and focuses the code field', async () => {
  const user = await openSetup();
  const input = await screen.findByRole('textbox', { name: '6-digit authenticator code' });
  await user.type(input, '123ab');
  await user.click(screen.getByRole('button', { name: 'Verify code' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('Enter the 6-digit code from your authenticator.');
  expect(input).toHaveAttribute('aria-invalid', 'true');
  expect(input).toHaveAccessibleDescription(expect.stringContaining('Enter the 6-digit code'));
  expect(input).toHaveFocus();
  expect(client.twoFactor.verifyTotp).not.toHaveBeenCalled();
});

it('confirms the persisted factor before claiming success', async () => {
  client.getSession
    .mockResolvedValueOnce(signedIn())
    .mockResolvedValue(signedIn(true));
  const user = await openSetup();
  await user.type(screen.getByRole('textbox', { name: '6-digit authenticator code' }), '012345');
  await user.keyboard('{Enter}');
  expect(client.twoFactor.verifyTotp).toHaveBeenCalledWith({ code: '012345' });
  expect(await screen.findByText('This session is verified. Admin changes are enabled.')).toBeVisible();
  expect(refresh).toHaveBeenCalledOnce();
  expect(screen.queryByTestId('mfa-setup-secret')).toBeNull();
});

it('does not claim success if the saved session still reports two-factor off', async () => {
  const user = await openSetup();
  await user.type(screen.getByRole('textbox', { name: '6-digit authenticator code' }), '123456');
  await user.click(screen.getByRole('button', { name: 'Verify code' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('The code was accepted, but this session was not upgraded');
  expect(refresh).not.toHaveBeenCalled();
});

it('keeps setup available after a verification failure without exposing raw SDK errors', async () => {
  client.twoFactor.verifyTotp.mockResolvedValue({
    data: null,
    error: new Error('secret token should not render'),
  });
  const user = await openSetup();
  await user.type(screen.getByRole('textbox', { name: '6-digit authenticator code' }), '123456');
  await user.click(screen.getByRole('button', { name: 'Verify code' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('Could not verify the code');
  expect(screen.getByTestId('mfa-setup-secret')).toBeVisible();
  expect(screen.queryByText(/secret token/)).toBeNull();
  expect(screen.getByRole('button', { name: 'Verify code' })).toBeEnabled();
  expect(refresh).not.toHaveBeenCalled();
});

it('detects an enabled account on reload without enrollment', async () => {
  client.getSession.mockResolvedValue(signedIn(true));
  show();
  expect(await screen.findByText('This session is verified. Admin changes are enabled.')).toBeVisible();
  expect(client.twoFactor.enable).not.toHaveBeenCalled();
});

it('turns two-factor off only with the password', async () => {
  client.getSession.mockResolvedValue(signedIn(true));
  show();
  await screen.findByText('This session is verified. Admin changes are enabled.');
  const user = userEvent.setup();
  const off = screen.getByRole('button', { name: 'Turn off two-step verification' });
  await user.click(off);
  expect(await screen.findByRole('alert')).toHaveTextContent('Enter your password.');
  expect(client.twoFactor.disable).not.toHaveBeenCalled();
  await user.type(screen.getByLabelText('Password'), 'correct horse');
  await user.click(off);
  expect(client.twoFactor.disable).toHaveBeenCalledWith({ password: 'correct horse' });
});

it('announces a localized Arabic enrollment error and allows retry', async () => {
  client.twoFactor.enable.mockResolvedValue({ data: null, error: new Error('network unavailable') });
  const user = userEvent.setup();
  show('ar');
  await user.type(await screen.findByLabelText('كلمة المرور'), 'correct horse');
  const button = await screen.findByRole('button', { name: 'إعداد تطبيق المصادقة' });
  await user.click(button);
  expect(await screen.findByRole('alert')).toHaveTextContent('تعذّر إعداد تطبيق المصادقة. حاول مرة أخرى.');
  expect(button).toBeEnabled();
});

it('disables duplicate enrollment while the request is in flight', async () => {
  let resolve!: (value: unknown) => void;
  client.twoFactor.enable.mockImplementationOnce(() => new Promise((done) => { resolve = done; }));
  const user = userEvent.setup();
  show();
  await user.type(await screen.findByLabelText('Password'), 'correct horse');
  await user.click(screen.getByRole('button', { name: 'Set up authenticator' }));
  expect(screen.getByRole('button', { name: 'Working…' })).toBeDisabled();
  await act(async () => { resolve({ data: null, error: new Error('failed') }); });
  expect(await screen.findByRole('alert')).toBeVisible();
});

it('announces a session load failure and retries without enrolling blindly', async () => {
  client.getSession.mockResolvedValueOnce({ data: null, error: new Error('expired') });
  show();
  expect(await screen.findByRole('alert')).toHaveTextContent('Could not check session security');
  client.getSession.mockResolvedValue(signedIn());
  await userEvent.setup().click(screen.getByRole('button', { name: 'Try again' }));
  await waitFor(() => expect(screen.getByRole('button', { name: 'Set up authenticator' })).toBeEnabled());
  expect(client.twoFactor.enable).not.toHaveBeenCalled();
});
