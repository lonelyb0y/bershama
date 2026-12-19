// Table access for server components and actions, with RLS enforced.
//
// The claims are set transaction-locally (db-session.ts), so a read here sees
// exactly what the signed-in user's RLS policies allow - tenant scoping is the
// database's job, not a `where tenant_id = ...` that a call site can forget.

import 'server-only';
import type { SQL } from 'drizzle-orm';

import { withSession, type Tx } from './db-session';
import { getSessionClaims } from './session';

/**
 * Run a callback as the signed-in user.
 *
 * Throws when called without a session: every call site is behind a session
 * guard already, so this is a programming error, not a user state.
 */
export async function withUserSession<T>(fn: (tx: Tx) => Promise<T>): Promise<T> {
  const claims = await getSessionClaims();
  if (!claims) throw new Error('withUserSession requires a signed-in user');
  return withSession(claims, fn);
}

/** Execute a query and return its rows, typed by the caller's row type. */
export async function queryRows<T>(tx: Tx, query: SQL): Promise<T[]> {
  const result = await tx.execute(query);
  return result.rows as T[];
}
