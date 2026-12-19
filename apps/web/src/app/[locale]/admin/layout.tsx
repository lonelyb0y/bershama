import { AuthenticatedShell } from '@/components/authenticated-shell';
import { getTranslations } from 'next-intl/server';
import { isLocale, Link } from '@/i18n/routing';
import { getSession } from '@/lib/session';
import { auth } from '@/lib/auth';
import { headers } from 'next/headers';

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
      // Better Auth gates sign-in itself when 2FA is enabled, so a session for
      // a 2FA-enabled user has already passed the second factor. What the
      // notice asks for is enabling it at all.
      const betterSession = await auth.api.getSession({ headers: await headers() });
      needsMfa = !betterSession?.user.twoFactorEnabled;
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
