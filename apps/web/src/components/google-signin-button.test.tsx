// @vitest-environment jsdom
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { expect, it, vi } from 'vitest';
import { NextIntlClientProvider } from 'next-intl';
import messages from '@/i18n/messages/ar.json';
import { getSupabaseBrowserClient } from '@/lib/supabase/client';
import { GoogleSignInButton } from './google-signin-button';

vi.mock('@/lib/supabase/client', () => ({ getSupabaseBrowserClient: vi.fn() }));

it('announces a localized Google sign-in failure and lets the user try again', async () => {
  const signInWithOAuth = vi.fn().mockResolvedValue({ data: null, error: new Error('provider error') });
  vi.mocked(getSupabaseBrowserClient).mockReturnValue({ auth: { signInWithOAuth } } as never);
  render(
    <NextIntlClientProvider locale="ar" messages={messages}>
      <GoogleSignInButton label={messages.auth.continueWithGoogle} />
    </NextIntlClientProvider>,
  );
  const button = screen.getByRole('button', { name: messages.auth.continueWithGoogle });
  await userEvent.setup().click(button);
  expect(await screen.findByText('تعذّر بدء تسجيل الدخول باستخدام Google. حاول مرة أخرى.', { selector: '[role="alert"]' })).toBeVisible();
  expect(button).toBeEnabled();
});
