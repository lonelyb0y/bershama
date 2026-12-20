/**
 * Bershama nightly worker.
 *
 * WHY THIS EXISTS
 * ---------------
 * The application documents three nightly jobs. None of them had a scheduler:
 * docs/runbook.md tells an operator to check `cron.job_run_details`, and that
 * table was always empty, because nothing ever called the functions. The alert
 * centre was only ever populated when a warehouse manager pressed a button, and
 * the ledger reconciliation job -- the one that proves stock_balances agrees with
 * the append-only ledger -- had no production caller at all.
 *
 * This is that missing scheduler. It is deliberately small: the logic lives in
 * the database, where it is tested by pgTAP, and this only calls it.
 *
 * It talks to Neon Postgres directly (DATABASE_URL), the same database the app
 * uses. It used to go through Supabase's PostgREST API, but the Supabase project
 * is frozen read-only as a rollback copy -- the write jobs would fail there.
 *
 * It is also deliberately boring. No framework, no queue, no retry library. A
 * job that raises 200 alerts should be re-run tomorrow, not retried in a tight
 * loop, and both database functions are idempotent, so a retry is harmless but
 * a retry storm is not.
 */

import { pathToFileURL } from 'node:url';

import { Client } from 'pg';

const DATABASE_URL = process.env.DATABASE_URL;

/** Fail loudly and immediately: a misconfigured worker that exits 0 is worse. */
function required(name, value) {
  if (!value) {
    console.error(`FATAL: ${name} is not set. The worker cannot run without it.`);
    process.exit(78); // EX_CONFIG
  }
  return value;
}

/**
 * Raise the low-stock / near-expiry / expired / overstock alerts.
 *
 * Delegates to api.run_alert_scan_for_tenant(), which scans every tenant that
 * has an active manager. It is idempotent per (type, entity) while an alert
 * is open, so a re-run bumps `occurrences` instead of creating duplicates.
 */
async function runAlertScan(client) {
  const result = await client.query('select * from api.run_alert_scan_for_tenant()');
  const row = result.rows[0];
  return { raised: row?.raised ?? 0, skipped: row?.skipped ?? 0 };
}

/**
 * Take the end-of-day stock snapshot.
 *
 * api.snapshot_stock() defaults p_snapshot_on to today, so passing nothing is
 * correct: a job that ran late at night must still snapshot the day it is
 * finishing, and an explicit date would be wrong after midnight.
 */
async function runSnapshot(client) {
  const result = await client.query('select * from api.snapshot_stock()');
  const row = result.rows[0];
  return {
    snapshotOn: row?.snapshot_on ?? null,
    productsWritten: row?.products_written ?? 0,
  };
}

export const JOBS = [
  { name: 'alert-scan', run: runAlertScan },
  { name: 'stock-snapshot', run: runSnapshot },
];

/** The jobs selected by --only, or all of them. */
export function jobsFor(only) {
  return only ? JOBS.filter((job) => job.name === only) : JOBS;
}

/**
 * Runs the given jobs on one connection.
 *
 * One job failing must not stop the other. A missed snapshot is recoverable by
 * re-running; a missed alert scan delays a warning by a day. Exported so the
 * test can pass a fake client instead of a database.
 */
export async function runJobs(client, jobs) {
  let failed = 0;
  for (const job of jobs) {
    const startedAt = Date.now();
    try {
      const outcome = await job.run(client);
      console.log(
        `[worker] ${job.name} ok in ${Date.now() - startedAt}ms: ${JSON.stringify(outcome)}`,
      );
    } catch (err) {
      failed += 1;
      console.error(`[worker] ${job.name} FAILED after ${Date.now() - startedAt}ms: ${err.message}`);
    }
  }
  return failed;
}

async function main() {
  const url = required('DATABASE_URL', DATABASE_URL);
  const only = process.argv.find((a) => a.startsWith('--only='))?.split('=')[1];
  const jobs = jobsFor(only);
  if (!jobs.length) {
    console.error(`FATAL: no job matches --only=${only}`);
    process.exit(64); // EX_USAGE
  }

  // The URL carries the password; only the host is safe to print.
  console.log(`[worker] starting; ${jobs.length} job(s); target ${new URL(url).host}`);

  const client = new Client({ connectionString: url });
  await client.connect();
  let failed;
  try {
    failed = await runJobs(client, jobs);
  } finally {
    await client.end().catch(() => {});
  }

  console.log(`[worker] finished; ${jobs.length - failed} ok, ${failed} failed`);
  // Non-zero so the scheduler records the run as failed and the failure is visible.
  process.exit(failed > 0 ? 1 : 0);
}

// Importable by the test without connecting anywhere.
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((err) => {
    console.error(`[worker] unhandled: ${err?.stack ?? err}`);
    process.exit(70); // EX_SOFTWARE
  });
}
