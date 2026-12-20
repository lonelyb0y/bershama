import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { GET } from './route';

const { execute } = vi.hoisted(() => ({ execute: vi.fn() }));

vi.mock('@/lib/db', () => ({ db: { execute } }));

const SECRET = 'test-cron-secret';

function call(authorization?: string) {
  return GET(
    new Request('https://bershama.invalid/api/cron/nightly', {
      headers: authorization ? { authorization } : {},
    }),
  );
}

beforeEach(() => {
  vi.clearAllMocks();
  vi.stubEnv('CRON_SECRET', SECRET);
  execute.mockResolvedValue({ rows: [{}] });
});

afterEach(() => {
  vi.unstubAllEnvs();
  vi.restoreAllMocks();
});

describe('nightly cron route', () => {
  it('rejects a request without a bearer token', async () => {
    const response = await call();

    expect(response.status).toBe(401);
    expect(execute).not.toHaveBeenCalled();
  });

  it('rejects a wrong secret', async () => {
    const response = await call('Bearer not-the-secret');

    expect(response.status).toBe(401);
    expect(execute).not.toHaveBeenCalled();
  });

  it('fails closed when CRON_SECRET is not configured', async () => {
    vi.stubEnv('CRON_SECRET', '');

    const response = await call('Bearer anything');

    expect(response.status).toBe(401);
    expect(execute).not.toHaveBeenCalled();
  });

  it('runs both jobs and returns their rows', async () => {
    execute
      .mockResolvedValueOnce({ rows: [{ raised: 2, skipped: 1 }] })
      .mockResolvedValueOnce({ rows: [{ snapshot_on: '2026-12-20', products_written: 7 }] });

    const response = await call(`Bearer ${SECRET}`);

    expect(response.status).toBe(200);
    expect(execute).toHaveBeenCalledTimes(2);
    await expect(response.json()).resolves.toEqual({
      ok: true,
      failed: [],
      results: {
        'alert-scan': { raised: 2, skipped: 1 },
        'stock-snapshot': { snapshot_on: '2026-12-20', products_written: 7 },
      },
    });
  });

  it('still runs the next job when one fails, and reports 500', async () => {
    const logged = vi.spyOn(console, 'error').mockImplementation(() => {});
    execute.mockRejectedValueOnce(new Error('boom')).mockResolvedValueOnce({ rows: [{}] });

    const response = await call(`Bearer ${SECRET}`);

    expect(response.status).toBe(500);
    expect(execute).toHaveBeenCalledTimes(2);
    await expect(response.json()).resolves.toMatchObject({ ok: false, failed: ['alert-scan'] });
    expect(logged.mock.calls.flat().join(' ')).not.toContain(SECRET);
  });
});
