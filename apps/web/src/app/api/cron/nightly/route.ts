import { timingSafeEqual } from 'node:crypto';

import { sql } from 'drizzle-orm';
import { NextResponse } from 'next/server';

import { db } from '@/lib/db';

/**
 * Nightly maintenance jobs.
 *
 * WHY THIS EXISTS
 * ---------------
 * worker/ has been the caller of api.run_alert_scan_for_tenant() and
 * api.snapshot_stock() on Render. The owner moved the schedule to Vercel Cron
 * (Cloudflare Workers are reserved for a future AI integration). The jobs stay
 * in the database, where pgTAP tests them; this route is only the caller, the
 * same shape as worker/src/index.mjs. worker/ is kept as the reference
 * implementation; its render.yaml is gone and Vercel Cron is the only
 * scheduler.
 *
 * AUTH
 * ----
 * Vercel Cron sends `Authorization: Bearer $CRON_SECRET` when CRON_SECRET is set
 * on the project. With no secret configured the route runs nothing (fail
 * closed), and the comparison is constant-time. Neither the secret nor
 * DATABASE_URL is ever logged.
 */

const JOBS = [
  { name: 'alert-scan', run: () => db.execute(sql`select * from api.run_alert_scan_for_tenant()`) },
  { name: 'stock-snapshot', run: () => db.execute(sql`select * from api.snapshot_stock()`) },
] as const;

function authorized(request: Request): boolean {
  const secret = process.env.CRON_SECRET;
  if (!secret) return false;

  const provided = Buffer.from(request.headers.get('authorization') ?? '');
  const expected = Buffer.from(`Bearer ${secret}`);
  return provided.length === expected.length && timingSafeEqual(provided, expected);
}

export async function GET(request: Request) {
  if (!authorized(request)) {
    return NextResponse.json({ error: 'unauthorized' }, { status: 401 });
  }

  const results: Record<string, unknown> = {};
  const failed: string[] = [];

  // One job failing must not skip the other: both are idempotent, a missed
  // snapshot is recoverable, and a missed alert scan delays a warning by a day.
  for (const job of JOBS) {
    try {
      const result = await job.run();
      results[job.name] = result.rows[0] ?? null;
    } catch (err) {
      failed.push(job.name);
      console.error(`[cron] ${job.name} failed: ${err instanceof Error ? err.message : String(err)}`);
    }
  }

  return NextResponse.json(
    { ok: failed.length === 0, failed, results },
    { status: failed.length ? 500 : 200 },
  );
}
