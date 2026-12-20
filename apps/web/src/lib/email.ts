import 'server-only';

/**
 * Transactional email, through Resend's HTTP API.
 *
 * `server-only` is load-bearing: the API key must never reach a client bundle,
 * and this makes that a build failure instead of a code-review habit.
 *
 * No SDK: the API is one POST with a JSON body, and `fetch` is already there.
 * The key is read at call time, not import time, so tests can set it per case
 * and a deployment that adds it later does not need a rebuild of this module.
 *
 * ── when it cannot send ──────────────────────────────────────────────────────
 *
 * No key configured: skip quietly (one warning line) and report `false`. Local
 * dev and preview deployments have no key, and a signup that cannot send a
 * verification email must still create the account -- otherwise a missing
 * third-party credential becomes an outage.
 *
 * Resend refuses the message (bad key, unverified domain, rate limit): log the
 * status and Resend's own message, and report `false`. Never throw into Better
 * Auth's signup or reset flow for the same reason. The warning is the signal;
 * it carries no key, no token and no full address.
 */

const RESEND_ENDPOINT = 'https://api.resend.com/emails';

/** Sender on the domain verified in Resend. Override with EMAIL_FROM. */
const FROM = process.env.EMAIL_FROM ?? 'Bershama <no-reply@bershama.org>';

export interface OutgoingEmail {
  to: string;
  subject: string;
  html: string;
  text: string;
}

/** Sends one email. Returns whether Resend accepted it; never throws. */
export async function sendEmail(email: OutgoingEmail): Promise<boolean> {
  const apiKey = process.env.RESEND_API_KEY;
  if (!apiKey) {
    console.warn('[email] RESEND_API_KEY is not set; not sending', JSON.stringify({ subject: email.subject }));
    return false;
  }

  try {
    const response = await fetch(RESEND_ENDPOINT, {
      method: 'POST',
      headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ from: FROM, ...email }),
      // Email is on the critical path of signup and password reset; a hung
      // request must not hang the form.
      signal: AbortSignal.timeout(10_000),
    });

    if (!response.ok) {
      // Resend's error body names the problem (domain, key, rate limit); it does
      // not echo the key. Trimmed so one bad response cannot flood logs.
      const detail = await response.text().catch(() => '');
      console.warn(
        '[email] Resend refused the message',
        JSON.stringify({ status: response.status, detail: detail.slice(0, 300) }),
      );
      return false;
    }
    return true;
  } catch {
    // Network failure or timeout. Same policy: report, do not break the flow.
    console.warn('[email] Resend unreachable', JSON.stringify({ subject: email.subject }));
    return false;
  }
}

/**
 * Better Auth's `emailVerification.sendVerificationEmail` hook.
 *
 * Bilingual on purpose: the account's locale is not known here (the callback
 * runs outside a request with a locale), and the app is en/ar everywhere else.
 */
export async function sendVerificationEmail({ user, url }: { user: { email: string }; url: string }): Promise<void> {
  await sendEmail({
    to: user.email,
    subject: 'Verify your email · تأكيد بريدك الإلكتروني',
    text: `Confirm your Bershama email address:\n${url}\n\nتأكيد بريدك الإلكتروني في برشامة:\n${url}`,
    html:
      `<p>Confirm your Bershama email address:</p>` +
      `<p><a href="${url}">${url}</a></p>` +
      `<p dir="rtl">تأكيد بريدك الإلكتروني في برشامة:</p>` +
      `<p dir="rtl"><a href="${url}">${url}</a></p>`,
  });
}

/** Better Auth's `emailAndPassword.sendResetPassword` hook. */
export async function sendPasswordResetEmail({ user, url }: { user: { email: string }; url: string }): Promise<void> {
  await sendEmail({
    to: user.email,
    subject: 'Reset your password · إعادة تعيين كلمة المرور',
    text: `Reset your Bershama password (the link expires soon):\n${url}\n\nIf you did not ask for this, ignore this email.\n\nإعادة تعيين كلمة المرور في برشامة:\n${url}`,
    html:
      `<p>Reset your Bershama password (the link expires soon):</p>` +
      `<p><a href="${url}">${url}</a></p>` +
      `<p>If you did not ask for this, ignore this email.</p>` +
      `<p dir="rtl">إعادة تعيين كلمة المرور في برشامة:</p>` +
      `<p dir="rtl"><a href="${url}">${url}</a></p>`,
  });
}
