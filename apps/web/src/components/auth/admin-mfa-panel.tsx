'use client';

import { useEffect, useRef, useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import { useTranslations } from 'next-intl';
import QRCode from 'qrcode';
import { authClient } from '@/lib/auth-client';

type MfaError =
  | 'loadError'
  | 'enrollError'
  | 'verifyError'
  | 'sessionError'
  | 'codeError'
  | 'passwordError'
  | 'disableError';
const buttonClass = 'rounded-xl bg-[var(--primary)] px-4 py-2 text-sm font-semibold text-[var(--primary-foreground)] disabled:opacity-60 focus-visible:outline-2 focus-visible:outline-offset-2';

export function AdminMfaPanel() {
  const t = useTranslations('settings.mfa');
  const router = useRouter();
  const [status, setStatus] = useState<'loading' | 'ready' | 'verified' | 'failed'>('loading');
  const [attempt, setAttempt] = useState(0);
  const [enabled, setEnabled] = useState(false);
  // Setup material stays in memory only. It is shown once and never persisted client-side.
  const [setup, setSetup] = useState<{ uri: string; secret: string; backupCodes: string[] } | null>(null);
  // Rendered client-side from the otpauth URI: the secret never leaves the browser.
  const [qr, setQr] = useState<string | null>(null);
  const [password, setPassword] = useState('');
  // OAuth-only accounts (Google) have no password to confirm. Better Auth's
  // allowPasswordless lets them enable/manage 2FA without one, so the field is
  // hidden for them; password accounts still have to confirm.
  const [hasPassword, setHasPassword] = useState(true);
  const [code, setCode] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<MfaError | null>(null);
  const codeInput = useRef<HTMLInputElement>(null);

  useEffect(() => {
    let cancelled = false;
    async function load() {
      try {
        const { data, error: sessionError } = await authClient.getSession();
        if (sessionError || !data) throw new Error('MFA status unavailable');
        if (cancelled) return;
        setEnabled(!!data.user.twoFactorEnabled);
        setStatus(data.user.twoFactorEnabled ? 'verified' : 'ready');
        const { data: accounts } = await authClient.listAccounts();
        if (!cancelled && accounts) {
          setHasPassword(accounts.some((account) => account.providerId === 'credential'));
        }
      } catch {
        if (!cancelled) {
          setError('loadError');
          setStatus('failed');
        }
      }
    }
    void load();
    return () => { cancelled = true; };
  }, [attempt]);

  async function enroll() {
    if (busy) return;
    if (hasPassword && !password) {
      setError('passwordError');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      // Enabling does not activate 2FA: it returns the TOTP secret and backup
      // codes, and the factor becomes active only after verifyTotp succeeds.
      const { data, error: enrollError } = await authClient.twoFactor.enable(hasPassword ? { password } : {});
      if (enrollError || !data || data.method !== 'totp') throw new Error('MFA enrollment failed');
      const secret = new URL(data.totpURI).searchParams.get('secret') ?? '';
      setSetup({ uri: data.totpURI, secret, backupCodes: data.backupCodes });
      setQr(await QRCode.toDataURL(data.totpURI, { margin: 1, width: 220 }).catch(() => null));
      setPassword('');
    } catch {
      setError('enrollError');
    } finally {
      setBusy(false);
    }
  }

  async function verify(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    if (!/^[0-9]{6}$/.test(code)) {
      setError('codeError');
      codeInput.current?.focus();
      return;
    }
    setBusy(true);
    setError(null);
    try {
      const { error: verifyError } = await authClient.twoFactor.verifyTotp({ code });
      if (verifyError) throw new Error('MFA verification failed');
      // Confirm with the server rather than trusting the local flag: the
      // success screen must mean the factor is really active.
      const { data } = await authClient.getSession();
      if (!data?.user.twoFactorEnabled) {
        setError('sessionError');
        codeInput.current?.focus();
        return;
      }
      setSetup(null);
      setCode('');
      setEnabled(true);
      setStatus('verified');
      router.refresh();
    } catch {
      setError('verifyError');
      codeInput.current?.focus();
    } finally {
      setBusy(false);
    }
  }

  async function disable() {
    if (busy) return;
    if (hasPassword && !password) {
      setError('passwordError');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      const { error: disableError } = await authClient.twoFactor.disable(hasPassword ? { password } : {});
      if (disableError) throw new Error('MFA disable failed');
      setEnabled(false);
      setPassword('');
      setStatus('ready');
      router.refresh();
    } catch {
      setError('disableError');
    } finally {
      setBusy(false);
    }
  }

  const passwordField = (
    <div className="space-y-2">
      <label htmlFor="admin-mfa-password" className="block text-sm font-medium">
        {t('passwordLabel')}
      </label>
      <p id="admin-mfa-password-hint" className="text-sm text-[var(--text-muted)]">
        {t('passwordHint')}
      </p>
      <input
        id="admin-mfa-password"
        name="password"
        type="password"
        autoComplete="current-password"
        required
        disabled={busy}
        value={password}
        onChange={(event) => { setPassword(event.target.value); setError(null); }}
        aria-describedby="admin-mfa-password-hint"
        className="w-full max-w-xs rounded-xl border border-[var(--border-control)] bg-transparent px-3 py-2 text-base focus-visible:outline-2 focus-visible:outline-offset-2"
      />
    </div>
  );

  return (
    <section id="admin-mfa" aria-labelledby="admin-mfa-title" aria-busy={busy || status === 'loading'} className="mt-6 scroll-mt-24 space-y-4 border-t border-[var(--border)] pt-5">
      <h3 id="admin-mfa-title" className="font-display font-semibold">{t('title')}</h3>
      <p role="status" className="text-sm text-[var(--text-muted)]">
        {t(status === 'loading' ? 'loading' : status === 'verified' ? 'success' : 'body')}
      </p>
      {error ? <p id="admin-mfa-error" role="alert" className="text-sm text-[var(--destructive)]">{t(error)}</p> : null}
      {status === 'failed' ? (
        <button type="button" className={buttonClass} onClick={() => {
          setError(null);
          setStatus('loading');
          setAttempt((value) => value + 1);
        }}>{t('retry')}</button>
      ) : null}

      {status === 'ready' && !enabled && !setup ? (
        <div className="space-y-3">
          {hasPassword ? passwordField : null}
          <button type="button" className={buttonClass} disabled={busy} onClick={enroll}>
            {t(busy ? 'working' : 'enroll')}
          </button>
        </div>
      ) : null}

      {status === 'ready' && setup ? (
        <div className="space-y-3">
          <p className="text-sm">{t('setupHint')}</p>
          {qr ? <img data-testid="mfa-setup-qr" src={qr} alt="" width={220} height={220} className="rounded-lg bg-white p-2" /> : null}
          <p className="text-sm">{t('manualSecret')}</p>
          <code data-testid="mfa-setup-secret" dir="ltr" className="block select-all break-all rounded-lg border border-[var(--border)] p-3">{setup.secret}</code>
          <a href={setup.uri} className="text-sm underline underline-offset-4">{t('openInApp')}</a>
          <p className="text-sm text-[var(--text-muted)]">{t('secretWarning')}</p>

          <div className="space-y-2 rounded-lg border border-[var(--border)] p-3">
            <p className="text-sm font-medium">{t('backupCodesTitle')}</p>
            <p className="text-sm text-[var(--text-muted)]">{t('backupCodesHint')}</p>
            <code data-testid="mfa-backup-codes" dir="ltr" className="block select-all whitespace-pre-wrap break-all text-sm">
              {setup.backupCodes.join('\n')}
            </code>
          </div>

          <form onSubmit={verify} noValidate className="space-y-3">
            <div className="space-y-2">
              <label htmlFor="admin-mfa-code" className="block text-sm font-medium">{t('codeLabel')}</label>
              <p id="admin-mfa-code-hint" className="text-sm text-[var(--text-muted)]">{t('codeHint')}</p>
              <input
                ref={codeInput}
                id="admin-mfa-code"
                name="code"
                type="text"
                dir="ltr"
                inputMode="numeric"
                autoComplete="one-time-code"
                pattern="[0-9]{6}"
                maxLength={6}
                required
                autoFocus
                disabled={busy}
                value={code}
                onChange={(event) => { setCode(event.target.value); setError(null); }}
                aria-invalid={error === 'codeError' || error === 'verifyError'}
                aria-describedby={`admin-mfa-code-hint${error ? ' admin-mfa-error' : ''}`}
                className="w-full max-w-xs rounded-xl border border-[var(--border-control)] bg-transparent px-3 py-2 font-mono text-base focus-visible:outline-2 focus-visible:outline-offset-2"
              />
            </div>
            <button type="submit" disabled={busy} className={buttonClass}>{t(busy ? 'working' : 'verify')}</button>
          </form>
        </div>
      ) : null}

      {enabled ? (
        <div className="space-y-3">
          <p className="text-sm text-[var(--text-muted)]">{t('existingHint')}</p>
          {hasPassword ? passwordField : null}
          <button type="button" className={buttonClass} disabled={busy} onClick={disable}>
            {t(busy ? 'working' : 'disable')}
          </button>
        </div>
      ) : null}
    </section>
  );
}
