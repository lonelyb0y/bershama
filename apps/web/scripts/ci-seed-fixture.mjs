#!/usr/bin/env node
// Create or remove the browser suite's fixture on the CI database.
//
// The old Supabase fixture made accounts through the Admin API. Better Auth has
// no admin API here, so the accounts are written straight into its tables with
// a bcrypt password the browser suite also knows (auth.ts verifies bcrypt), and
// api.ci_seed_fixture() then creates the tenant, roles and stock for their ids.
//
//   E2E_PASSWORD=... DATABASE_URL=... node scripts/ci-seed-fixture.mjs seed
//   DATABASE_URL=... node scripts/ci-seed-fixture.mjs teardown
//
// E2E_ADMIN_EMAIL, E2E_PHARMACY_EMAIL and E2E_DRIVER_EMAIL default to the ci-*
// addresses the workflow sets. Nothing here prints a password or a connection
// string.

import { randomUUID } from 'node:crypto';

import bcrypt from 'bcryptjs';
import pg from 'pg';

const emails = {
  admin: process.env.E2E_ADMIN_EMAIL ?? 'ci-admin@bershama.test',
  pharmacy: process.env.E2E_PHARMACY_EMAIL ?? 'ci-pharmacy@bershama.test',
  driver: process.env.E2E_DRIVER_EMAIL ?? 'ci-driver@bershama.test',
};
const password = process.env.E2E_PASSWORD ?? '';
const connectionString = process.env.DATABASE_URL ?? '';
const action = process.argv[2];

function fail(message) {
  console.error(`::error::${message}`);
  process.exit(1);
}

if (!connectionString) fail('DATABASE_URL is not set');
if (action !== 'seed' && action !== 'teardown') fail('usage: ci-seed-fixture.mjs [seed|teardown]');
if (action === 'seed' && !password) fail('E2E_PASSWORD is not set');

const client = new pg.Client({ connectionString });
await client.connect();

async function removeAccounts() {
  // Cascades to account/session and, through profiles, the fixture rows.
  await client.query('delete from "user" where email = any($1::text[])', [Object.values(emails)]);
}

async function seed() {
  // Recover a crashed run first. The fixture teardown must run before the
  // accounts are deleted: trips and other domain rows reference profiles without
  // cascading, so deleting the users first is refused.
  await client.query('select api.ci_teardown_fixture()');
  // A rerun on the same branch must not adopt an old identity: its password is
  // not this run's password.
  await removeAccounts();

  const ids = {};
  for (const [role, email] of Object.entries(emails)) {
    const id = randomUUID();
    ids[role] = id;
    await client.query(
      'insert into "user" (id, name, email, email_verified) values ($1, $2, $3, true)',
      [id, `CI ${role}`, email],
    );
    await client.query(
      `insert into account (id, account_id, provider_id, user_id, password, created_at, updated_at)
       values ($1, $2, 'credential', $3, $4, now(), now())`,
      [randomUUID(), id, id, await bcrypt.hash(password, 10)],
    );
  }


  const { rows } = await client.query(
    'select api.ci_seed_fixture($1, $2, $3) as fixture',
    [ids.admin, ids.pharmacy, ids.driver],
  );
  const fixture = rows[0]?.fixture;
  // A fixture that raised no alert cannot test the alert centre, and the suite
  // would report that as a broken page rather than a broken fixture.
  if (!fixture || !(fixture.alerts_raised >= 1)) {
    fail('the fixture seeded without raising an alert; alerts.spec.ts would fail for the wrong reason');
  }
  console.log(`fixture ready (alerts_raised=${fixture.alerts_raised})`);
}

async function teardown() {
  await client.query('select api.ci_teardown_fixture()');
  await removeAccounts();
  console.log('fixture removed');
}

try {
  if (action === 'seed') await seed();
  else await teardown();
} finally {
  await client.end();
}
