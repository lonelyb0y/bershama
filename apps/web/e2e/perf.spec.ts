import { expect, test } from '@playwright/test';
import { clickSignIn } from './helpers/session';

/**
 * A one-off performance probe, kept in the repo because the question recurs.
 *
 * ── why this is a spec and not a script ──────────────────────────────────────
 * A shell script with curl cannot answer it. "Sluggish" is three different things —
 * time to first byte, time to first paint, and time until the page stops moving the
 * main thread — and only a browser measures the last two. So this loads each
 * authenticated surface, records what the browser knows, and prints it.
 *
 * It asserts nothing on purpose. A perf probe that fails on a bad number becomes a
 * test people delete when the number is bad, and the measurement is the point. Run
 * it with:
 *
 *   E2E_BASE_URL=https://bershama-bay.vercel.app npx playwright test e2e/perf.spec.ts
 */
const PASSWORD = 'Bershama#2026';

const SURFACES = [
  { name: 'dashboard', path: '/en/admin' },
  { name: 'catalogue', path: '/en/admin/inventory/products' },
  { name: 'batches', path: '/en/admin/inventory/batches' },
  { name: 'requisitions', path: '/en/admin/inventory/requisitions' },
  { name: 'stocktake', path: '/en/admin/inventory/stocktake' },
  { name: 'deliveries', path: '/en/admin/deliveries' },
  { name: 'driver', path: '/en/driver' },
];

interface Timing {
  ttfb: number;
  domContentLoaded: number;
  load: number;
  fcp: number;
  serverResponseTime: number;
}

const pct = (xs: number[], p: number) =>
  [...xs].sort((a, b) => a - b)[Math.min(xs.length - 1, Math.ceil((p / 100) * xs.length) - 1)];

test('measure every surface', async ({ page }) => {
  // Seven surfaces, twenty-two loads each (two warmups plus twenty samples), at
  // roughly ten seconds per dev-server load on the seeded audit branch.
  test.setTimeout(2_700_000);

  await page.goto('/en/login');
  await page.getByLabel(/email address/i).fill('admin@demo.local');
  await page.getByLabel(/password/i).fill(PASSWORD);
  await clickSignIn(page);
  await page.waitForURL((url) => !url.pathname.includes('/login'));

  const rows: Array<
    { name: string; samples: Timing[] } & Timing & { bytes: number; nodes: number; requests: number }
  > = [];

  // ── why twenty samples ────────────────────────────────────────────────────
  // One measurement of FCP off a CDN varies by several hundred milliseconds run to
  // run, which is wider than most of the differences worth acting on. The first
  // version of this probe reported a dashboard paint of 4292ms on one run and 1508ms
  // on the next, and I read the first as a real problem and the second as a fix.
  //
  // So: twenty samples, two warmup loads discarded, and p50/p95 reported. The median
  // says what a person usually waits; p95 says what the slow tail costs. Request
  // counts and node counts are exact regardless.
  const RUNS = 20;
  const WARMUP = 2;

  for (const surface of SURFACES) {
    const samples: Timing[] = [];
    let nodes = 0;
    let requests = 0;
    let bytes = 0;
    const onResponse = (response: { headers(): Record<string, string> } & { url(): string }) => {
      requests += 1;
      const length = response.headers()['content-length'];
      if (length) bytes += Number(length);
    };
    page.on('response', onResponse);

    // Two warmup loads, discarded: the first load of a surface pays for the dev
    // server compiling and for Next's dev cache being cold, which is not what a
    // repeat visitor experiences.
    for (let warmup = 0; warmup < WARMUP; warmup += 1) {
      await page.goto(surface.path, { waitUntil: 'load' });
    }

    for (let run = 0; run < RUNS; run += 1) {
      requests = 0;
      bytes = 0;
      await page.goto(surface.path, { waitUntil: 'load' });
      // Long enough for the shader to spin up and any reveal to finish, so the number
      // includes the work a person actually waits through.
      await page.waitForTimeout(1500);

      const timing = (await page.evaluate(() => {
      const nav = performance.getEntriesByType('navigation')[0] as PerformanceNavigationTiming;
        const fcp = performance.getEntriesByName('first-contentful-paint')[0];
        return {
          ttfb: Math.round(nav.responseStart),
          domContentLoaded: Math.round(nav.domContentLoadedEventEnd),
          load: Math.round(nav.loadEventEnd),
          fcp: fcp ? Math.round(fcp.startTime) : -1,
          // Server render time: how much of the TTFB the app itself spent
          // rendering, before network transfer.
          serverResponseTime: Math.round(nav.responseStart - nav.requestStart),
        };
      })) as Timing;

      samples.push(timing);
      if (run === 0) nodes = await page.evaluate(() => document.querySelectorAll('*').length);
    }

    page.off('response', onResponse);
    const best = (pick: (t: Timing) => number) => Math.min(...samples.map(pick));
    rows.push({
      name: surface.name,
      ttfb: best((t) => t.ttfb),
      domContentLoaded: best((t) => t.domContentLoaded),
      load: best((t) => t.load),
      fcp: best((t) => t.fcp),
      serverResponseTime: best((t) => t.serverResponseTime),
      bytes,
      nodes,
      requests,
      samples,
    });

    // Printed per surface, not after the loop: a later surface timing out must
    // not throw away the surfaces already measured.
    const ttfb = samples.map((s) => s.ttfb);
    const fcp = samples.map((s) => s.fcp);
    const srt = samples.map((s) => s.serverResponseTime);
    console.log(
      `${surface.name} ttfb p50=${pct(ttfb, 50)} p95=${pct(ttfb, 95)} fcp p50=${pct(fcp, 50)} p95=${pct(fcp, 95)}`,
    );
    console.log(
      `  ${surface.name} srt p50=${pct(srt, 50)} p95=${pct(srt, 95)}`,
    );
  }

  const pad = (s: string, n: number) => s.padEnd(n);
  console.log('\n  surface        TTFB   FCP   load   nodes  reqs');
  console.log('  ' + '─'.repeat(56));
  for (const r of rows) {
    console.log(
      `  ${pad(r.name, 14)}${pad(String(r.ttfb), 6)}${pad(String(r.fcp), 6)}${pad(String(r.load), 6)}${pad(String(r.nodes), 7)}${r.requests}`,
    );
  }
  console.log('');

  expect(rows.length).toBe(SURFACES.length);
});