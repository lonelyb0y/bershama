'use client';

// Sign-in form.
//
// Sign-in goes through Better Auth's browser client, which posts to this app's
// own /api/auth handler. Better Auth owns the credential store, session rotation
// and the two-factor challenge; reimplementing any of that would mean handling
// passwords ourselves, which is exactly the kind of decision that goes wrong in
// ways nobody notices until an incident.
//
// RLS is what limits what this session can reach. A valid password grants a
// session, and the session's authority is decided entirely by policies in the
// database — not by anything in this file.
//
// The role is resolved by a server action after sign-in: the browser holds no
// database credentials any more, so it cannot call api.whoami() itself.

import { useState, useTransition } from 'react';
import Link from 'next/link';
import { useTranslations, useLocale } from 'next-intl';

import { authClient } from '@/lib/auth-client';
import { resolveHomeRoute } from '@/lib/auth-actions';
import { useRouter } from '@/i18n/routing';
import { getRecaptchaToken } from '@/lib/recaptcha';
import { verifyRecaptchaTokenViaRoute } from '@/lib/recaptcha-verify';

export function LoginForm() {
  const t = useTranslations('auth');
  const locale = useLocale();
  const router = useRouter();

  // The two fields are NOT React state.
  //
  // They were, and the form worked only when the bundle had loaded before the person
  // started typing. A controlled input whose value lives in state is empty until React
  // has hydrated: type into it first and the keystrokes go into the DOM, React's state
  // never sees them, and the submit sends nothing. GoTrue's answer was literally
  // "missing email or phone" -- the request had no email in it at all.
  //
  // It is worse than a failed sign-in, because hydration then re-renders the field and
  // erases what was typed. On a slow connection or a cold cache, the email a person
  // carefully typed could be deleted from under them as they reached for the button.
  //
  // So the fields are uncontrolled, and the submit handler reads them from the form
  // itself. What the person typed is what gets sent, whenever they typed it.
  const [error, setError] = useState<string | null>(null);
  const [isPending, startTransition] = useTransition();

  // Whether the password is visible. The state is here and not on the server
  // because it is a viewing preference and it has to change on the same frame
  // as the click.
  const [showPassword, setShowPassword] = useState(false);

  // Set when Better Auth answered a correct password with a 2FA challenge
  // instead of a session. The code form below completes the sign-in.
  const [needsCode, setNeedsCode] = useState(false);

  async function onSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);

    // From the form, not from state. See the note on the fields above.
    const form = new FormData(event.currentTarget);
    const email = String(form.get('email') ?? '').trim();
    const password = String(form.get('password') ?? '');

    // Better Auth derives the session cookie's lifetime from this: a persistent
    // cookie when ticked, a browser-session cookie when not.
    const remember = form.get('remember') === 'on';

    // A token per submission, before the password is sent anywhere. v3 scores the
    // interaction rather than the credentials, so this has to run on the real submit
    // and not on a timer -- a token minted while the user was still typing has
    // expired by the time they finish, and an expired token scores as missing.
    //
    // The verdict is checked *before* the credentials are sent rather than
    // after: verifying afterwards would mean the credential check had already run,
    // so a bot would still have burned a real sign-in attempt against the rate
    // limiter, and the people whose attempts get limited would be the staff sharing
    // an office IP.
    const token = await getRecaptchaToken('login');

    // The verdict comes from the server, over a route -- never from this bundle.
    // The secret cannot be read here, so verifying here approved everything while
    // looking, in review, exactly like a working check.
    //
    // This always asks the server, rather than only when a token came back. The earlier
    // `if (token)` guard meant a submission carrying no token skipped the check
    // entirely without ever reaching a decision -- so the server saw nothing and could
    // not weigh it.
    //
    // What the server then does with a missing token is its own call, and the answer is
    // to allow: see lib/recaptcha-server.ts, where that decision cost a production
    // lockout before it was measured. This line is here because an unreachable *server*
    // is a different thing and does refuse -- failing to reach the check is not the
    // same as passing it.
    const verdict = await verifyRecaptchaTokenViaRoute(token);
    if (!verdict.ok) {
      setError(verdict.reason === 'hard_floor' ? t('recaptchaBlocked') : t('recaptchaChallenge'));
      return;
    }

    const { data, error: signInError } = await authClient.signIn.email({
      email,
      password,
      rememberMe: remember,
    });

    if (signInError) {
      // Deliberately vague. Distinguishing "no such user" from "wrong password"
      // turns the form into an account-enumeration oracle.
      setError(t('invalidCredentials'));
      return;
    }

    // A 2FA-enabled account gets a challenge instead of a session. Nothing is
    // signed in yet; the code form below finishes it.
    //
    // The server really does return twoFactorRedirect here, but the client's
    // sign-in return type is the plain email response, so narrow explicitly.
    const twoFactorRedirect = (data as { twoFactorRedirect?: boolean } | null)?.twoFactorRedirect;
    if (twoFactorRedirect) {
      setNeedsCode(true);
      return;
    }

    await routeAfterSignIn();
  }

  // The role decides the destination, and it is read on the server from the
  // session - never from anything the client sent. A tampered client cannot
  // route itself somewhere privileged; the route guard re-checks it anyway.
  async function routeAfterSignIn() {
    const route = await resolveHomeRoute();
    startTransition(() => {
      // NO locale prefix here, deliberately.
      //
      // `useRouter` comes from '@/i18n/routing', which is next-intl's
      // locale-aware router: it expects a locale-less path and prefixes the active
      // locale itself. Passing `/${locale}${...}` made it produce /en/en/admin --
      // a 404 on every single sign-in, which is the bug reported as "after login
      // it throws me to the same URL". next-intl's router and a locale-prefixed
      // path are two different conventions, and mixing them doubles the segment.
      router.replace(route);
      router.refresh();
    });
  }

  async function onVerifyCode(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);
    const code = String(new FormData(event.currentTarget).get('code') ?? '').trim();
    if (!code) {
      setError(t('twoFactorHint'));
      return;
    }

    // Six digits is a TOTP code; anything else is a recovery code.
    const { error: verifyError } = /^[0-9]{6}$/.test(code)
      ? await authClient.twoFactor.verifyTotp({ code })
      : await authClient.twoFactor.verifyBackupCode({ code });

    if (verifyError) {
      setError(t('invalidCode'));
      return;
    }

    await routeAfterSignIn();
  }

  // The second step: a correct password for a 2FA-enabled account, waiting on
  // the authenticator (or a recovery code).
  if (needsCode) {
    return (
      // key: the two steps render forms with the same structure, so without a
      // key React reuses the password input's DOM node - and its typed value -
      // for the code input. A distinct key forces a fresh node.
      <form key="two-factor" onSubmit={onVerifyCode} method="post" className="space-y-4" noValidate>
        <div>
          <h3 className="font-display text-base font-semibold">{t('twoFactorTitle')}</h3>
          <p className="mt-1 text-sm text-[var(--text-muted)]">{t('twoFactorHint')}</p>
        </div>

        <div className="pf-field">
          <input
            id="code"
            name="code"
            type="text"
            dir="ltr"
            inputMode="numeric"
            autoComplete="one-time-code"
            required
            autoFocus
            defaultValue=""
            placeholder=" "
            className="w-full rounded-2xl border bg-transparent px-3 text-sm"
          />
          <label htmlFor="code" className="pf-field__label">
            {t('twoFactorCode')}
          </label>
        </div>

        {error ? (
          <p
            role="alert"
            className="rounded-lg border border-[var(--color-stock-critical)]/40 bg-[var(--color-stock-critical)]/10 px-3 py-2 text-sm"
          >
            {error}
          </p>
        ) : null}

        <button
          type="submit"
          disabled={isPending}
          className="w-full rounded-xl bg-[var(--primary)] px-4 py-3 text-sm font-semibold text-[var(--primary-foreground)] transition-[filter,transform] hover:brightness-110 active:translate-y-px disabled:opacity-60"
        >
          {t('verifyCode')}
        </button>
      </form>
    );
  }

  return (
    // key: see the two-factor form above.
    //
    // method="post", and deliberately NO action attribute.
    //
    // A form with neither is a GET to the current URL, and a GET puts every field in
    // the query string. That put the password in the address bar, in the browser
    // history, in the Referer of anything the page loaded next and in every server
    // log on the way -- and it happened on a slow connection or a cold cache, which is
    // precisely when a person is not looking.
    //
    // method="post" puts the credentials in a request body instead. There is no
    // action, so a submit that happens before React has hydrated POSTs to the page
    // itself and is answered with a 405 -- a page route only answers GET. That is a
    // confusing answer and it is the right one: the alternative is the password in a
    // URL, and a confusing answer is cheaper than a leaked credential.
    //
    // An action attribute was tried and had to be taken back out. React 19 treats a
    // form with a string action as a form action and submits it natively, and it does
    // so *after* the submit handler has run: the password grant succeeded, and then
    // the native POST navigated the browser to the action and cancelled the
    // client-side navigation that was about to land on the dashboard. Every sign-in
    // ended at /login with a valid session and no error anywhere.
    <form key="credentials" onSubmit={onSubmit} method="post" className="space-y-4" noValidate>
      {/*
        The label lives inside the field and rises out of it, like every other
        form in the product. It is still a real <label for>, so the accessible
        name is unchanged; only the position moved.
      */}
      <div className="pf-field">
        <input
          id="email"
          name="email"
          type="email"
          // dir="ltr" on the field itself: an email address is always
          // left-to-right, and letting it inherit an RTL container reorders the
          // @ and the domain in a way that looks like a typo.
          dir="ltr"
          autoComplete="email"
          required
          // Uncontrolled, and read at submit time from the form. See the note on
          // the fields in the component body: a controlled field is empty until
          // React has hydrated, and hydration then erases what was typed.
          defaultValue=""
          // A single space, so that `:placeholder-shown` can tell an empty
          // field from a filled one. The label is what the person reads.
          placeholder=" "
          className="w-full rounded-2xl border bg-transparent px-3 text-sm"
        />
        <label htmlFor="email" className="pf-field__label">
          {t('email')}
        </label>
      </div>

      <div className="pf-field">
        <input
          id="password"
          name="password"
          type={showPassword ? 'text' : 'password'}
          dir="ltr"
          autoComplete="current-password"
          required
          minLength={12}
          defaultValue=""
          placeholder=" "
          className="w-full rounded-2xl border bg-transparent px-3 pe-16 text-sm"
        />
        <label htmlFor="password" className="pf-field__label">
          {t('password')}
        </label>
        {/*
          The toggle sits at the END of the field, on the value band's line, and
          it is a real button so it can be reached by keyboard and announced.
          It is not a label: a label would move the focus to the input, which is
          the opposite of what a person pressing "Show" wants.
        */}
        <button
          type="button"
          onClick={() => setShowPassword((v) => !v)}
          aria-pressed={showPassword}
          className="pf-field__toggle text-xs font-medium text-[var(--text-muted)] transition-colors hover:text-[var(--text)]"
        >
          {showPassword ? t('hidePassword') : t('showPassword')}
        </button>
      </div>

      {error ? (
        // role="alert" so a screen reader announces the failure immediately
        // rather than leaving the user wondering why nothing happened.
        <p
          role="alert"
          className="rounded-lg border border-[var(--color-stock-critical)]/40 bg-[var(--color-stock-critical)]/10 px-3 py-2 text-sm"
        >
          {error}
        </p>
      ) : null}

      <div className="flex items-center justify-between gap-4">
        <label className="flex items-center gap-2 text-sm text-[var(--text-muted)]">
          <input
            type="checkbox"
            name="remember"
            defaultChecked
            className="size-4 rounded border-[var(--border-control)] accent-[var(--primary)]"
          />
          {t('rememberDevice')}
        </label>
      </div>

      <button
        type="submit"
        disabled={isPending}
        className="w-full rounded-xl bg-[var(--primary)] px-4 py-3 text-sm font-semibold text-[var(--primary-foreground)] transition-[filter,transform] hover:brightness-110 active:translate-y-px disabled:opacity-60"
      >
        {isPending ? '…' : t('signIn')}
      </button>

      <p className="text-center text-sm text-[var(--text-muted)]">
        {t('noAccount')}{' '}
        <Link
          href={`/${locale}/signup`}
          className="font-medium text-[var(--primary)] underline-offset-4 hover:underline"
        >
          {t('createOrganisation')}
        </Link>
      </p>
    </form>
  );
}
