'use client';

import { useState, type FormEvent } from 'react';
import { useTranslations } from 'next-intl';
import { useRouter } from 'next/navigation';
import { provisionTenantAction } from '@/lib/auth-actions';

/**
 * Finish setting up an account that exists but has no organisation.
 *
 * ## The situation this exists for
 *
 * `api.provision_tenant()` is normally called by the signup form, in the same submission
 * that creates the auth account. Three things can interrupt that:
 *
 *   - the tab closed between the sign-up and the provisioning call;
 *   - email confirmation is on, so sign-up returned no session and the call could not
 *     happen yet;
 *   - provisioning failed for a transient reason and the user retried the form.
 *
 * In every case the result is the same: a Better Auth user row, no `profiles` row. Such a
 * user reads nothing at all, and `getSession()` returns null, so every authenticated route
 * redirects them to /login with no way to tell that they are already half-made.
 *
 * ## Why the full name is prefilled but the organisation name is not
 *
 * Better Auth keeps the person's name, so the setup page passes it in and we do not ask
 * twice. The organisation name has no field in the auth user, so it has to be asked here.
 */
export function SetupForm({
  locale,
  initialFullName = '',
}: {
  locale: string;
  initialFullName?: string;
}) {
  const t = useTranslations('setup');
  const router = useRouter();

  const [orgName, setOrgName] = useState('');
  const [fullName, setFullName] = useState(initialFullName);
  const [error, setError] = useState<string | null>(null);
  const [isPending, setIsPending] = useState(false);

  async function onSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);
    setIsPending(true);

    try {
      const result = await provisionTenantAction({ orgName, fullName });

      if (!result.ok) {
        // "Already belongs" means setup is done and something else sent them here;
        // sending them onward beats a generic failure they cannot act on.
        if (result.reason === 'already') {
          router.push(`/${locale}/admin`);
          router.refresh();
          return;
        }
        if (result.reason === 'signed-out') {
          router.push(`/${locale}/login`);
          return;
        }
        setError(t('provisionFailed'));
        return;
      }

      router.push(`/${locale}/admin`);
      router.refresh();
    } finally {
      setIsPending(false);
    }
  }

  return (
    <form onSubmit={onSubmit} className="space-y-4" noValidate>
      <div>
        <h2 className="pf-display">{t('title')}</h2>
        <p className="text-sm text-[color:var(--text-muted)]">{t('subtitle')}</p>
      </div>

      <div className="pf-field">
        <label htmlFor="setup-org" className="pf-field__label">
          {t('organisation')}
        </label>
        <input placeholder=" "
          id="setup-org"
          value={orgName}
          onChange={(e) => setOrgName(e.target.value)}
          required
          minLength={2}
          maxLength={160}
          autoComplete="organization"
          data-testid="setup-org"
          className="w-full rounded-2xl border bg-transparent px-3 text-sm"
        />
        <p className="text-xs text-[color:var(--text-muted)]">{t('organisationHint')}</p>
      </div>

      <div className="pf-field">
        <label htmlFor="setup-name" className="pf-field__label">
          {t('fullName')}
        </label>
        <input placeholder=" "
          id="setup-name"
          value={fullName}
          onChange={(e) => setFullName(e.target.value)}
          required
          minLength={2}
          maxLength={120}
          autoComplete="name"
          data-testid="setup-name"
          className="w-full rounded-2xl border bg-transparent px-3 text-sm"
        />
      </div>

      {error && (
        <p
          role="alert"
          className="rounded-lg border border-[var(--color-stock-critical)]/40 bg-[var(--color-stock-critical)]/10 px-3 py-2 text-sm"
        >
          {error}
        </p>
      )}

      <button
        type="submit"
        disabled={isPending || orgName.trim().length < 2}
        data-testid="setup-submit"
        className="w-full rounded-lg bg-[var(--color-brand-600)] px-4 py-3 text-sm font-medium text-white disabled:opacity-60"
      >
        {isPending ? t('working') : t('submit')}
      </button>
    </form>
  );
}
