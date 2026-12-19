import { beforeEach, describe, expect, it, vi } from 'vitest';

import { auth } from './auth';
import { withSession } from './db-session';
import { getSession } from './session';

vi.mock('./auth', () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock('./db-session', () => ({ withSession: vi.fn() }));
vi.mock('next/headers', () => ({ headers: vi.fn(async () => new Headers()) }));

const getBetterSession = vi.mocked(auth.api.getSession);
const runWithSession = vi.mocked(withSession);

const user = { id: 'user-1' };

beforeEach(() => {
  vi.clearAllMocks();
  getBetterSession.mockResolvedValue({ user } as never);
  runWithSession.mockResolvedValue(null as never);
});

describe('getSession', () => {
  it('returns null when signed out, without touching the database', async () => {
    getBetterSession.mockResolvedValue(null as never);
    expect(await getSession()).toBeNull();
    expect(runWithSession).not.toHaveBeenCalled();
  });

  it('does not create an application session before onboarding provides an active profile', async () => {
    expect(await getSession()).toBeNull();
  });

  it('returns the active profile and locale from the database', async () => {
    runWithSession.mockResolvedValue({
      user_id: user.id,
      tenant_id: 'tenant-1',
      role: 'DRIVER',
      full_name: 'Courier',
      locale: 'ar',
      vat_rate: '0.14',
    } as never);
    expect(await getSession()).toMatchObject({
      userId: user.id,
      tenantId: 'tenant-1',
      role: 'DRIVER',
      locale: 'ar',
      vatRate: 0.14,
    });
  });

  it('returns null when the database refuses the session', async () => {
    runWithSession.mockRejectedValue(new Error('permission denied') as never);
    expect(await getSession()).toBeNull();
  });
});
