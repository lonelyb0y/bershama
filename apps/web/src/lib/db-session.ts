// Runs a database callback as an authenticated user, with RLS enforced.
//
// The claims are set with set_config(..., true) - transaction-local - and the
// role with SET LOCAL, so nothing survives on the pooled connection after the
// transaction ends, whether it commits or rolls back.
import { sql } from 'drizzle-orm';

import { db } from './db';

/** The claims RLS reads through auth.uid() / auth.jwt(). */
export interface SessionClaims {
  /** profiles.id (and auth.users.id before the rewrite) */
  sub: string;
  role?: string;
  aal?: string;
  [claim: string]: unknown;
}

export type Tx = Parameters<Parameters<typeof db.transaction>[0]>[0];

export async function withSession<T>(
  claims: SessionClaims,
  fn: (tx: Tx) => Promise<T>,
): Promise<T> {
  return db.transaction(async (tx) => {
    await tx.execute(
      sql`select set_config('request.jwt.claims', ${JSON.stringify(claims)}, true)`,
    );
    await tx.execute(sql`set local role authenticated`);

    const result = await fn(tx);

    // Explicit reset on the success path; a thrown error rolls the transaction
    // back, which discards the local settings too.
    await tx.execute(sql`reset role`);
    await tx.execute(sql`select set_config('request.jwt.claims', '', true)`);
    return result;
  });
}
