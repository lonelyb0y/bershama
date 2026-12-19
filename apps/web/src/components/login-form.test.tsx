// @vitest-environment jsdom
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { NextIntlClientProvider } from 'next-intl';
import { beforeEach, expect, it, vi } from 'vitest';
import en from '@/i18n/messages/en.json';
import { authClient } from '@/lib/auth-client';
import { resolveHomeRoute } from '@/lib/auth-actions';
import { getRecaptchaToken } from '@/lib/recaptcha';
import { verifyRecaptchaTokenViaRoute } from '@/lib/recaptcha-verify';
import { LoginForm } from './login-form';

vi.mock('@/lib/auth-client', () => ({
  authClient: {
    signIn: { email: vi.fn() },
    twoFactor: {
      verifyTotp: vi.fn(async () => ({ data: {}, error: null })),
      verifyBackupCode: vi.fn(async () => ({ data: {}, error: null })),
    },
  },
}));
vi.mock('@/lib/auth-actions', () => ({ resolveHomeRoute: vi.fn() }));
vi.mock('@/lib/recaptcha', () => ({ getRecaptchaToken: vi.fn() }));
vi.mock('@/lib/recaptcha-verify', () => ({ verifyRecaptchaTokenViaRoute: vi.fn() }));
const { replace, refresh } = vi.hoisted(() => ({ replace: vi.fn(), refresh: vi.fn() }));
vi.mock('@/i18n/routing', () => ({ useRouter: () => ({ replace, refresh }) }));

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(getRecaptchaToken).mockResolvedValue('token');
  vi.mocked(verifyRecaptchaTokenViaRoute).mockResolvedValue({ ok: true } as never);
  vi.mocked(resolveHomeRoute).mockResolvedValue('/admin');
});

function show() {
  render(
    <NextIntlClientProvider locale="en" messages={en}>
      <LoginForm />
    </NextIntlClientProvider>,
  );
}

async function submitCredentials() {
  const user = userEvent.setup();
  await user.type(screen.getByLabelText('Email address'), 'admin@demo.local');
  await user.type(screen.getByLabelText('Password'), 'Bershama#2026');
  await user.click(screen.getByRole('button', { name: 'Sign in' }));
  return user;
}

it('reports bad credentials without revealing which field was wrong', async () => {
  vi.mocked(authClient.signIn.email).mockResolvedValue({
    data: null,
    error: { message: 'invalid' },
  } as never);
  show();
  await submitCredentials();
  expect(await screen.findByRole('alert')).toHaveTextContent('Incorrect email or password.');
  expect(resolveHomeRoute).not.toHaveBeenCalled();
});

it('completes a two-factor sign-in before routing by role', async () => {
  vi.mocked(authClient.signIn.email).mockResolvedValue({
    data: { twoFactorRedirect: true },
    error: null,
  } as never);
  show();
  const user = await submitCredentials();

  const code = await screen.findByLabelText('Authenticator or recovery code');
  await user.type(code, '012345');
  await user.click(screen.getByRole('button', { name: 'Verify' }));

  expect(authClient.twoFactor.verifyTotp).toHaveBeenCalledWith({ code: '012345' });
  await waitFor(() => expect(replace).toHaveBeenCalledWith('/admin'));
  expect(refresh).toHaveBeenCalled();
});

it('treats a non-six-digit code as a recovery code and keeps the form on failure', async () => {
  vi.mocked(authClient.signIn.email).mockResolvedValue({
    data: { twoFactorRedirect: true },
    error: null,
  } as never);
  vi.mocked(authClient.twoFactor.verifyBackupCode).mockResolvedValue({
    data: null,
    error: { message: 'used' },
  } as never);
  show();
  const user = await submitCredentials();
  await user.type(await screen.findByLabelText('Authenticator or recovery code'), 'backup-code');
  await user.click(screen.getByRole('button', { name: 'Verify' }));
  expect(authClient.twoFactor.verifyBackupCode).toHaveBeenCalledWith({ code: 'backup-code' });
  expect(await screen.findByRole('alert')).toHaveTextContent('That code was not accepted. Try again.');
  expect(replace).not.toHaveBeenCalled();
});
