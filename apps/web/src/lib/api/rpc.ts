// Server-side calls to the api.* schema through Drizzle.
//
// PostgREST used to resolve `supabase.rpc('whoami')` against the api schema and
// hand back `{ data, error }`. This module keeps that call shape (so the error
// handling at every call site survives) while the SQL runs through Drizzle
// inside the same transaction-local RLS session as table reads.

import 'server-only';
import { sql, type SQL } from 'drizzle-orm';

import type { Database } from '@/lib/database.types';
import { withSession, type Tx } from '@/lib/db-session';
import { getSessionClaims } from '@/lib/session';

/** The api function names, taken from the generated types. */
export type ApiFn = keyof Database['api']['Functions'] & string;
export type ApiArgs<F extends ApiFn> = Database['api']['Functions'][F]['Args'];

/** The shape PostgREST handed back in the error slot. */
export interface DbError {
  message: string;
  code?: string;
  details?: string | null;
}

export interface ApiResponse<T> {
  data: T | null;
  error: DbError | null;
}

type Row = Record<string, unknown>;

/**
 * A Postgres error as the fields the forms translate.
 *
 * Drizzle wraps the driver error ("Failed query: ..."), and the useful message
 * - including the RAISE EXCEPTION text from an api function - lives on the
 * cause. Walk the chain to the first error that carries a Postgres code.
 */
export function toDbError(error: unknown): DbError {
  let current: unknown = error;
  for (let depth = 0; depth < 5 && current; depth += 1) {
    if (typeof current !== 'object' || current === null) break;
    const candidate = current as {
      message?: unknown;
      code?: unknown;
      detail?: unknown;
      cause?: unknown;
    };
    if (typeof candidate.code === 'string') {
      return {
        message:
          typeof candidate.message === 'string' ? candidate.message : String(error),
        code: candidate.code,
        details: typeof candidate.detail === 'string' ? candidate.detail : null,
      };
    }
    current = candidate.cause;
  }
  return { message: error instanceof Error ? error.message : String(error) };
}

function fnSql(fn: ApiFn, args: Record<string, unknown>): SQL {
  // Named-argument notation, which is what the p_-prefixed parameters are for:
  // the order of the generated Args object is not the function's argument order.
  const params = Object.entries(args)
    .filter(([, value]) => value !== undefined)
    .map(([name, value]) => sql`${sql.raw(name)} => ${value}`);
  // fn is a key of the generated types, never request input; the name is inlined
  // because Postgres does not accept a parameter as an identifier.
  return sql`select * from ${sql.raw(`api.${fn}`)}(${sql.join(params, sql`, `)})`;
}

/** Run an api function and return every row it produced. */
export async function apiRows<F extends ApiFn>(
  tx: Tx,
  fn: F,
  args?: ApiArgs<F>,
): Promise<Row[]> {
  const result = await tx.execute(fnSql(fn, (args ?? {}) as Record<string, unknown>));
  return result.rows as Row[];
}

/**
 * The api functions, bound to the current session.
 *
 * `rpc` returns what a caller reading one value wants: the first row, with a
 * single-column row unwrapped to its value (so a number-returning function
 * gives a number, a composite gives an object). `rows` returns the whole set -
 * use it for set-returning functions, where one row and one row-with-one-column
 * are different things.
 */
export interface ApiClient {
  rpc<F extends ApiFn>(fn: F, args?: ApiArgs<F>): Promise<ApiResponse<unknown>>;
  rows<F extends ApiFn>(fn: F, args?: ApiArgs<F>): Promise<ApiResponse<Row[]>>;
}

function firstRowValue(rows: Row[]): unknown {
  const row = rows[0];
  if (!row) return null;
  const keys = Object.keys(row);
  return keys.length === 1 ? row[keys[0]] : row;
}

export async function getApiClient(): Promise<ApiClient> {
  const claims = await getSessionClaims();

  async function run<T>(
    fn: ApiFn,
    args: Record<string, unknown>,
    pick: (rows: Row[]) => T,
  ): Promise<ApiResponse<T>> {
    if (!claims) {
      // Same code PostgREST produced for a missing session, so callers that
      // translate 42501 keep working unchanged.
      return { data: null, error: { message: 'Not signed in', code: '42501' } };
    }
    try {
      const rows = await withSession(claims, (tx) => apiRows(tx, fn, args as never));
      return { data: pick(rows), error: null };
    } catch (error) {
      return { data: null, error: toDbError(error) };
    }
  }

  return {
    rpc: (fn, args) => run(fn, (args ?? {}) as Record<string, unknown>, firstRowValue),
    rows: (fn, args) => run(fn, (args ?? {}) as Record<string, unknown>, (rows) => rows),
  };
}
