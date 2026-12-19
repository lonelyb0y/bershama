// Shared Postgres pool + Drizzle client for server-side data access.
//
// node-postgres, not neon-http: the session-claims transaction in db-session.ts
// needs real transactions, which neon-http cannot provide.
import { drizzle } from 'drizzle-orm/node-postgres';
import { Pool } from 'pg';

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) {
    throw new Error(
      `Missing environment variable ${name}. ` +
        `Copy .env.example to .env.local at the repository root and fill it in.`,
    );
  }
  return value;
}

export const db = drizzle(new Pool({ connectionString: requireEnv('DATABASE_URL') }));
