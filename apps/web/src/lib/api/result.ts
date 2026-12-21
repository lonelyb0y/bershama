// A result type every database call returns.
//
// The alternative is the one this project has been avoiding all along: a caller
// checks `.error` and remembers to map it. That is fine on the first call and
// wrong on the eleventh, because the eleventh one is the movement form at 23:00
// that nobody reread. `ApiResult` makes the failure case impossible to forget --
// there is no `.error` to miss, only a discriminant.
//
// The error is already localised. `localiseDbError` runs inside the wrapper, so a
// server action can render `result.error.message` directly and an Arabic user
// gets an Arabic sentence without the action knowing a locale is a thing.

import type { Locale } from '@/i18n/routing';
import { localiseDbError, type DbError } from '@/lib/errors';

export type ApiResult<T> =
  | { ok: true; data: T }
  | { ok: false; error: { message: string; code: string; isFallback: boolean } };

export function ok<T>(data: T): ApiResult<T> {
  return { ok: true, data };
}

function fail<T = never>(
  error: { message: string; code: string; isFallback: boolean },
): ApiResult<T> {
  return { ok: false, error };
}

/**
 * Map a raised error to a localised failure.
 *
 * The single place error codes become sentences. The api wrappers call it
 * directly for the result shapes a plain PostgREST result does not cover.
 */
export function toApiError(error: DbError, locale: Locale): ApiResult<never> {
  const localised = localiseDbError(error, locale);
  return fail({
    message: localised?.message ?? 'Unexpected error',
    code: localised?.code ?? 'unknown',
    isFallback: localised?.isFallback ?? true,
  });
}


