import { NextResponse } from 'next/server';
import type { NextRequest } from 'next/server';

import { createSupabaseServerClient } from '@/lib/supabase/server';
import { homeRouteForRole } from '@/lib/roles';
import { defaultLocale, isLocale } from '@/i18n/routing';

/**
 * OAuth callback.
 *
 * Supabase redirects here with `?code=...` after a Google sign-in, exchanges
 * the code for a session, and sets the cookies. `skipBrowserRedirect` keeps
 * this server-side so the cookies are written by a Set-Cookie header this
 * response actually sends -- a client-side exchange would set them in the
 * browser instead, which is what `@supabase/ssr` is for, but the server route
 * keeps the redirect a single hop and avoids the intermediate page.
 *
 * `next` is read from the query rather than trusted from state: it decides
 * where the user lands, so it is validated against a locale and a known path
 * instead of being echoed. An open redirect here would be a credential leak.
 */
export async function GET(request: NextRequest) {
  const { searchParams, origin } = request.nextUrl;
  const code = searchParams.get('code');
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

  if (!code) return NextResponse.redirect(login);

    // ── this must be a SERVER client ───────────────────────────────────────────
  //
  // The first version of this route used getSupabaseApiClient(), which is a
  // createBrowserClient. In a route handler there is no browser, so it has no cookie
  // jar to write to: exchangeCodeForSession() succeeded, the session went nowhere, the
  // browser stayed anonymous, and every "Continue with Google" sign-in ended at /login
  // with no error anywhere. The exchange was never the problem -- the session was
  // fetched and then dropped on the floor.
  //
  // createSupabaseServerClient() binds the client to the request's cookie store, so
  // the session is written as a Set-Cookie header on this response and the browser
  // sends it on the next request. In a Route Handler the cookie store is writable;
  // the read-only case is Server Components, and this is not one.
  const supabase = await createSupabaseServerClient();
  const { error: exchangeError } = await supabase.auth.exchangeCodeForSession(code);

  if (exchangeError) {
    const url = new URL(`/${locale}/login`, origin);
    url.searchParams.set('error', exchangeError.message);
    return NextResponse.redirect(url);
  }

  // Resolve the caller's role so a signed-in user lands on their own surface,
  // not on the marketing page. Use the same supabase client that performed the
  // exchange: its session is in memory, so getUser and the profiles lookup both
  // see it. (getSession() would NOT work here -- it builds a fresh client that
  // reads request cookies, and the session cookie was just written to this
  // response's Set-Cookie header, not to the incoming request.)
  const { data: { user }, error: userError } = await supabase.auth.getUser();
  if (userError || !user) {
    return NextResponse.redirect(login);
  }

  const { data: profile, error: profileError } = await supabase
    .from('profiles')
    .select('role,is_active')
    .eq('id', user.id)
    .maybeSingle();
  if (profileError || profile?.is_active === false) return NextResponse.redirect(login);
  if (!profile) return NextResponse.redirect(new URL(`/${locale}/setup`, origin));

  const section = destination?.pathname.split('/')[2];
  if (destination && isLocale(prefix) && section && !['login', 'signup', 'setup'].includes(section)) {
    return NextResponse.redirect(destination);
  }
  return NextResponse.redirect(new URL(`/${locale}${homeRouteForRole(profile.role)}`, origin));
}
