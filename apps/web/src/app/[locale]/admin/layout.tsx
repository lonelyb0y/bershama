import { AuthenticatedShell } from '@/components/authenticated-shell';
import { getTranslations } from 'next-intl/server';
import { isLocale, Link } from '@/i18n/routing';
import { getSession } from '@/lib/session';
import { getSupabase } from '@/lib/supabase/server';

// The guard lives here, in the layout, so it runs once for the whole /admin
// subtree. A page that forgets to call it is still protected.
export default async function AdminLayout({
  children,
  params,
}: {
  children: React.ReactNode;
  params: Promise<{ locale: string }>;
}) {
  const { locale } = await params;
  const session = await getSession();
  let needsMfa = session?.role === 'TENANT_ADMIN' && isLocale(locale);
  if (needsMfa) {
    try {
      const supabase = await getSupabase();
      const { data, error } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
      needsMfa = !!error || data?.currentLevel !== 'aal2';
    } catch {
      // This notice must never turn an assurance lookup failure into a read gate.
    }
  }
  const t = needsMfa ? await getTranslations({ locale, namespace: 'settings.mfa' }) : null;

  return (
    <AuthenticatedShell params={params} surface="admin">
      {t ? (
        <aside data-testid="admin-mfa-notice" className="mb-6 rounded-xl border border-[var(--border)] bg-[var(--surface-raised)] p-4 text-sm">
          <p>{t('banner')}</p>
          <Link href="/settings#admin-mfa" className="mt-2 inline-block rounded underline underline-offset-4 focus-visible:outline-2 focus-visible:outline-offset-2">
            {t('settingsLink')}
          </Link>
        </aside>
      ) : null}
      {children}
    </AuthenticatedShell>
  );
}
