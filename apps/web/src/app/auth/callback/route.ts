import { NextResponse } from 'next/server';
import type { NextRequest } from 'next/server';

import { auth } from '@/lib/auth';
import { getSession, homeRouteForRole } from '@/lib/session';
import { defaultLocale, isLocale } from '@/i18n/routing';

/**
 * Post-OAuth landing.
 *
 * Better Auth performs the Google code exchange itself at
 * /api/auth/callback/google and then redirects to the callbackURL we passed to
 * signIn.social - this route. By the time we run, the session cookie is set,
 * so there is no exchange left to do here; the job is choosing where the user
 * lands.
 *
 * `next` is read from the query rather than trusted from state: it decides
 * where the user lands, so it is validated against a locale and a known path
 * instead of being echoed. An open redirect here would be a credential leak.
 */
export async function GET(request: NextRequest) {
  const { searchParams, origin } = request.nextUrl;
  const next = searchParams.get('next') ?? '';
  const error = searchParams.get('error_description') ?? searchParams.get('error');

  let destination: URL | undefined;
  if (next.startsWith('/')) {
    try {
      const parsed = new URL(next, origin);
      if (parsed.origin === origin) destination = parsed;
    } catch {
      // A malformed destination must not prevent login.
    }
  }
  const prefix = destination?.pathname.split('/')[1] ?? '';
  const locale = isLocale(prefix) ? prefix : defaultLocale;
  const login = new URL(`/${locale}/login`, origin);

  if (error) {
    const url = new URL(`/${locale}/login`, origin);
    url.searchParams.set('error', error);
    return NextResponse.redirect(url);
  }

  const session = await getSession();
  if (!session) {
    // Two very different people reach this line: a signed-in account with no
    // profile yet (finish at /setup) and a visitor with no session at all.
    const betterSession = await auth.api.getSession({ headers: request.headers });
    return NextResponse.redirect(
      betterSession ? new URL(`/${locale}/setup`, origin) : login,
    );
  }

  const section = destination?.pathname.split('/')[2];
  if (destination && isLocale(prefix) && section && !['login', 'signup', 'setup'].includes(section)) {
    return NextResponse.redirect(destination);
  }
  return NextResponse.redirect(new URL(`/${locale}${homeRouteForRole(session.role)}`, origin));
}
