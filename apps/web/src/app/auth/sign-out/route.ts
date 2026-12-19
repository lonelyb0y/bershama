// Sign-out.
//
// A POST route, not a link. A GET sign-out can be triggered by any page simply
// loading an <img src="/auth/sign-out">, which makes logging someone out a
// trivial cross-site attack.
//
// Better Auth deletes the session row, so the session is genuinely revoked
// rather than just cleared in the browser.

import { redirect } from 'next/navigation';
import { headers } from 'next/headers';

import { auth } from '@/lib/auth';
import { routing } from '@/i18n/routing';

export async function POST() {
  // A sign-out with no session has nothing to revoke; it still redirects.
  await auth.api.signOut({ headers: await headers() }).catch(() => undefined);

  // Relative redirect to the default locale's login. Never derive this from a
  // user-supplied parameter, which would be an open redirect.
  const locale = routing.defaultLocale;
  return redirect(`/${locale}/login`);
}
