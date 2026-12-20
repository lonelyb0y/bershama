import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

/**
 * The email policy, tested: one POST to Resend with the key in the header, and
 * no failure that can take a signup or a password reset down with it.
 *
 * The cases that matter are the unhappy ones, because the happy path is one
 * fetch. A missing key, a refused message and an unreachable Resend must all
 * report failure without throwing, and none of them may put the key in a log.
 */

const KEY = 're_test_do_not_log_me';

const saved: Record<string, string | undefined> = {};

async function loadModule(env: Record<string, string | undefined> = {}) {
  // Re-imported per case: EMAIL_FROM is read at import time.
  vi.resetModules();
  for (const [key, value] of Object.entries(env)) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
  return import('./email');
}

function resend(body: unknown, ok = true, status = 200) {
  return { ok, status, json: async () => body, text: async () => JSON.stringify(body) } as Response;
}

beforeEach(() => {
  for (const key of ['RESEND_API_KEY', 'EMAIL_FROM']) saved[key] = process.env[key];
  vi.stubGlobal('fetch', vi.fn());
  vi.spyOn(console, 'warn').mockImplementation(() => {});
});

afterEach(() => {
  for (const [key, value] of Object.entries(saved)) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe('when Resend is not configured', () => {
  it('does not send, does not throw, and makes no network call', async () => {
    const { sendEmail } = await loadModule({ RESEND_API_KEY: undefined });

    await expect(sendEmail({ to: 'a@example.com', subject: 's', html: '<p>h</p>', text: 't' })).resolves.toBe(false);
    expect(fetch).not.toHaveBeenCalled();
  });
});

describe('when Resend is configured', () => {
  it('posts the message with the key in the authorization header', async () => {
    const { sendEmail } = await loadModule({ RESEND_API_KEY: KEY, EMAIL_FROM: 'Bershama <no-reply@bershama.org>' });
    vi.mocked(fetch).mockResolvedValue(resend({ id: 'email_1' }));

    await expect(
      sendEmail({ to: 'person@example.com', subject: 'Hello', html: '<p>Hello</p>', text: 'Hello' }),
    ).resolves.toBe(true);

    const [url, init] = vi.mocked(fetch).mock.calls[0];
    expect(url).toBe('https://api.resend.com/emails');
    expect(init?.method).toBe('POST');
    expect((init?.headers as Record<string, string>).Authorization).toBe(`Bearer ${KEY}`);

    const body = JSON.parse(String(init?.body));
    expect(body).toMatchObject({
      from: 'Bershama <no-reply@bershama.org>',
      to: 'person@example.com',
      subject: 'Hello',
      html: '<p>Hello</p>',
      text: 'Hello',
    });
  });

  it('uses bershama.org as the sender when EMAIL_FROM is not set', async () => {
    const { sendEmail } = await loadModule({ RESEND_API_KEY: KEY, EMAIL_FROM: undefined });
    vi.mocked(fetch).mockResolvedValue(resend({ id: 'email_1' }));

    await sendEmail({ to: 'person@example.com', subject: 's', html: 'h', text: 't' });

    const body = JSON.parse(String(vi.mocked(fetch).mock.calls[0][1]?.body));
    expect(body.from).toMatch(/@bershama\.org>$/);
  });

  it('reports a refused message without throwing, and never logs the key', async () => {
    const { sendEmail } = await loadModule({ RESEND_API_KEY: KEY });
    vi.mocked(fetch).mockResolvedValue(resend({ message: 'The domain is not verified' }, false, 403));

    await expect(sendEmail({ to: 'person@example.com', subject: 's', html: 'h', text: 't' })).resolves.toBe(false);

    const logged = vi.mocked(console.warn).mock.calls.flat().join(' ');
    expect(logged).toContain('403');
    expect(logged).not.toContain(KEY);
  });

  it('reports an unreachable Resend without throwing', async () => {
    const { sendEmail } = await loadModule({ RESEND_API_KEY: KEY });
    vi.mocked(fetch).mockRejectedValue(new Error('ECONNREFUSED'));

    await expect(sendEmail({ to: 'person@example.com', subject: 's', html: 'h', text: 't' })).resolves.toBe(false);
    expect(vi.mocked(console.warn).mock.calls.flat().join(' ')).not.toContain(KEY);
  });

  it('puts the action URL in both the text and html of a verification email', async () => {
    const { sendVerificationEmail } = await loadModule({ RESEND_API_KEY: KEY });
    vi.mocked(fetch).mockResolvedValue(resend({ id: 'email_1' }));
    const url = 'https://bershama.org/api/auth/verify-email?token=abc';

    await sendVerificationEmail({ user: { email: 'person@example.com' }, url });

    const body = JSON.parse(String(vi.mocked(fetch).mock.calls[0][1]?.body));
    expect(body.text).toContain(url);
    expect(body.html).toContain(url);
  });

  it('puts the action URL in both the text and html of a password reset email', async () => {
    const { sendPasswordResetEmail } = await loadModule({ RESEND_API_KEY: KEY });
    vi.mocked(fetch).mockResolvedValue(resend({ id: 'email_1' }));
    const url = 'https://bershama.org/reset-password?token=abc';

    await sendPasswordResetEmail({ user: { email: 'person@example.com' }, url });

    const body = JSON.parse(String(vi.mocked(fetch).mock.calls[0][1]?.body));
    expect(body.text).toContain(url);
    expect(body.html).toContain(url);
  });
});
