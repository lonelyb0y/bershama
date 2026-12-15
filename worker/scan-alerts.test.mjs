import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

test('scan-alerts runs only the alert job', () => {
  const mock = `
    globalThis.fetch = async (url) => {
      if (url !== 'https://worker-fixture.invalid/rest/v1/rpc/run_alert_scan_for_tenant') {
        throw new Error('Unexpected job: ' + url);
      }
      return new Response('[{"raised":2,"skipped":0}]');
    };
  `;
  const result = spawnSync('npm', ['run', 'scan-alerts'], {
    cwd: fileURLToPath(new URL('.', import.meta.url)),
    env: {
      PATH: process.env.PATH,
      HOME: process.env.HOME,
      NODE_OPTIONS: `--import=data:text/javascript,${encodeURIComponent(mock)}`,
      SUPABASE_URL: 'https://worker-fixture.invalid',
      SUPABASE_SECRET_KEY: 'fixture',
    },
    encoding: 'utf8',
    timeout: 10_000,
  });
  assert.equal(result.status, 0, result.error?.message ?? result.stderr);
  assert.match(result.stdout, /1 job\(s\)/);
  assert.match(result.stdout, /alert-scan ok.*"raised":2/);
});
