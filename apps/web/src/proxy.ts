// Locale routing.
//
// Next.js 16 renamed the `middleware` file convention to `proxy`. The exported
// function is still called `middleware`; only the filename changed. Using the old
// name still works but emits a deprecation warning on every build.
//
// This no longer touches the session. Better Auth validates and refreshes its
// own cookie in the /api/auth route handlers, the real session check lives in
// lib/session.ts (server-side, behind RLS), and the liveness `touch` moved into
// that same transaction. Middleware only negotiates the locale so /ar/... and
// /en/... resolve and `dir` is correct before render.
//
// This does NOT redirect unauthenticated users. Route guards live in the layouts
// for /admin, /pharmacy and /distributor, where the required role is known.
// Redirecting here would fire before the locale prefix resolved and loop against
// /login.

import { type NextRequest } from 'next/server';
import createMiddleware from 'next-intl/middleware';

import { routing } from '@/i18n/routing';

const handleIntl = createMiddleware(routing);

export default function proxy(request: NextRequest) {
  return handleIntl(request);
}

export const config = {
  matcher: [
    /*
     * Everything except:
     *  - /api, /_next, /_vercel  infrastructure paths
     *  - /auth/*                  route handlers, which are not localised pages
     *  - paths with a file extension (static assets, icons, manifests)
     *
     * `auth` is excluded on purpose. /auth/sign-out is a Route Handler with no
     * [locale] segment, so the intl middleware rewriting it to /en/auth/sign-out
     * turned sign-out into a 404 -- the button submitted, the session was
     * revoked, and the browser was left staring at a 404 instead of the login
     * page. The proxy prefixes locales for pages; a POST endpoint is not a page.
     */
    '/((?!api|auth|_next|_vercel|.*\\..*).*)',
  ],
};
