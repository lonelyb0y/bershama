import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

import { jobsFor, runJobs } from './src/index.mjs';

const WORKER_DIR = fileURLToPath(new URL('.', import.meta.url));

test('--only selects one job', () => {
  assert.deepEqual(
    jobsFor('alert-scan').map((j) => j.name),
    ['alert-scan'],
  );
  assert.equal(jobsFor(undefined).length, 2);
  assert.equal(jobsFor('nope').length, 0);
});

test('runs each job against its database function and reports the rows', async () => {
  const queries = [];
  const client = {
    async query(sql) {
      queries.push(sql);
      if (sql.includes('run_alert_scan_for_tenant')) return { rows: [{ raised: 2, skipped: 0 }] };
      return { rows: [{ snapshot_on: '2026-12-20', products_written: 7 }] };
    },
  };

  const failed = await runJobs(client, jobsFor(undefined));

  assert.equal(failed, 0);
  assert.deepEqual(queries, [
    'select * from api.run_alert_scan_for_tenant()',
    'select * from api.snapshot_stock()',
  ]);
});

test('one failing job does not stop the next', async () => {
  const ran = [];
  const client = {
    async query(sql) {
      ran.push(sql);
      if (sql.includes('run_alert_scan_for_tenant')) throw new Error('boom');
      return { rows: [{}] };
    },
  };

  const failed = await runJobs(client, jobsFor(undefined));

  assert.equal(failed, 1);
  assert.equal(ran.length, 2);
});

test('exits with EX_CONFIG when DATABASE_URL is missing', () => {
  const result = spawnSync(process.execPath, ['src/index.mjs'], {
    cwd: WORKER_DIR,
    env: { PATH: process.env.PATH, HOME: process.env.HOME },
    encoding: 'utf8',
    timeout: 10_000,
  });
  assert.equal(result.status, 78, result.error?.message ?? result.stderr);
  assert.match(result.stderr, /DATABASE_URL is not set/);
});
