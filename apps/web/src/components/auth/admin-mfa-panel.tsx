'use client';

import { useEffect, useRef, useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import { useTranslations } from 'next-intl';
import type { Factor } from '@supabase/supabase-js';
import { getSupabaseBrowserClient } from '@/lib/supabase/client';

type MfaError = 'loadError' | 'enrollError' | 'verifyError' | 'sessionError' | 'codeError';
const buttonClass = 'rounded-xl bg-[var(--primary)] px-4 py-2 text-sm font-semibold text-[var(--primary-foreground)] disabled:opacity-60 focus-visible:outline-2 focus-visible:outline-offset-2';

export function AdminMfaPanel() {
  const t = useTranslations('settings.mfa');
  const router = useRouter();
  const [status, setStatus] = useState<'loading' | 'ready' | 'verified' | 'failed'>('loading');
  const [attempt, setAttempt] = useState(0);
  const [factorId, setFactorId] = useState<string | null>(null);
  const [factorState, setFactorState] = useState<'verified' | 'unverified' | null>(null);
  const [setup, setSetup] = useState<{ secret: string; qr: string } | null>(null);
  const [code, setCode] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<MfaError | null>(null);
  const codeInput = useRef<HTMLInputElement>(null);

  useEffect(() => {
    let cancelled = false;
    async function load() {
      try {
        const { mfa } = getSupabaseBrowserClient().auth;
        const [assurance, factors] = await Promise.all([
          mfa.getAuthenticatorAssuranceLevel(),
          mfa.listFactors(),
        ]);
        if (assurance.error || factors.error || !assurance.data?.currentLevel || !factors.data) {
          throw new Error('MFA status unavailable');
        }
        if (cancelled) return;
        const factor = factors.data.totp[0] ?? factors.data.all.find(
          (item: Factor) => item.factor_type === 'totp' && item.status === 'unverified',
        );
        setFactorId(factor?.id ?? null);
        setFactorState(factor ? (factor.status === 'verified' ? 'verified' : 'unverified') : null);
        setStatus(assurance.data.currentLevel === 'aal2' ? 'verified' : 'ready');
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
    setBusy(true);
    setError(null);
    try {
      const { data, error: enrollError } = await getSupabaseBrowserClient().auth.mfa.enroll({
        factorType: 'totp',
      });
      if (enrollError || !data) throw new Error('MFA enrollment failed');
      // Keep setup material in memory only; an image cannot inject SVG into the page.
      // Accept any SVG data-URI header; encode the SVG ourselves for the img src.
      const svg = data.totp.qr_code.replace(/^data:image\/svg\+xml[^,]*,/, '');
      setSetup({
        secret: data.totp.secret,
        qr: `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`,
      });
      setFactorId(data.id);
    } catch {
      setError('enrollError');
    } finally {
      setBusy(false);
    }
  }

  async function restart() {
    if (busy || !factorId) return;
    setBusy(true);
    setError(null);
    try {
      const { error: unenrollError } = await getSupabaseBrowserClient().auth.mfa.unenroll({ factorId });
      if (unenrollError) throw new Error('MFA unenroll failed');
      setFactorId(null);
      setFactorState(null);
      setSetup(null);
      setCode('');
    } catch {
      setError('enrollError');
    } finally {
      setBusy(false);
    }
  }

  async function verify(event: FormEvent<HTMLFormElement>) {    event.preventDefault();
    if (busy || !factorId) return;
    if (!/^[0-9]{6}$/.test(code)) {
      setError('codeError');
      codeInput.current?.focus();
      return;
    }
    setBusy(true);
    setError(null);
    try {
      const { mfa } = getSupabaseBrowserClient().auth;
      const result = await mfa.challengeAndVerify({ factorId, code });
      if (result.error) throw new Error('MFA verification failed');
      // The SDK saves the upgraded browser session; do not manufacture claims.
      const assurance = await mfa.getAuthenticatorAssuranceLevel();
      if (assurance.error || assurance.data?.currentLevel !== 'aal2') {
        setError('sessionError');
        codeInput.current?.focus();
        return;
      }
      setSetup(null);
      setCode('');
      setStatus('verified');
      router.refresh();
    } catch {
      setError('verifyError');
      codeInput.current?.focus();
    } finally {
      setBusy(false);
    }
  }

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
      {status === 'ready' && !factorId ? (
        <button type="button" className={buttonClass} disabled={busy} onClick={enroll}>
          {t(busy ? 'working' : 'enroll')}
        </button>
      ) : null}
      {status === 'ready' && factorId && factorState === 'unverified' ? (
        <div className="space-y-3">
          <p className="text-sm text-[var(--text-muted)]">{t('interruptedHint')}</p>
          <button type="button" className={buttonClass} disabled={busy} onClick={restart}>
            {t(busy ? 'working' : 'restart')}
          </button>
        </div>
      ) : null}
      {status === 'ready' && factorId ? (
        <>
          {setup ? (
            <div className="space-y-3">
              <p className="text-sm">{t('setupHint')}</p>
              {/* No optimizer: setup material must not be sent to an image service. */}
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={setup.qr} alt={t('qrAlt')} width={200} height={200} className="rounded-lg bg-white p-2" />
              <p className="text-sm">{t('manualSecret')}</p>
              <code data-testid="mfa-setup-secret" dir="ltr" className="block select-all break-all rounded-lg border border-[var(--border)] p-3">{setup.secret}</code>
              <p className="text-sm text-[var(--text-muted)]">{t('secretWarning')}</p>
            </div>
          ) : <p className="text-sm text-[var(--text-muted)]">{t('existingHint')}</p>}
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
        </>
      ) : null}
    </section>
  );
}
