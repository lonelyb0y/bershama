import { beforeEach, describe, expect, it, vi } from 'vitest';
import { getSession } from './session';
import { getSupabase, getSupabaseApi } from './supabase/server';

vi.mock('./supabase/server', () => ({ getSupabase: vi.fn(), getSupabaseApi: vi.fn() }));

const user = { id: 'user-1' };
const getUser = vi.fn();
const maybeSingle = vi.fn();
const rpc = vi.fn(() => ({ maybeSingle }));

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(getSupabase).mockResolvedValue({ auth: { getUser } } as never);
  vi.mocked(getSupabaseApi).mockResolvedValue({ rpc } as never);
  getUser.mockResolvedValue({ data: { user }, error: null });
  maybeSingle.mockResolvedValue({ data: null, error: null });
});

describe('getSession', () => {
  it('does not create an application session before onboarding provides an active profile', async () => {
    expect(await getSession()).toBeNull();
  });

  it('returns the active profile and locale from the database', async () => {
    maybeSingle.mockResolvedValue({ data: {
      user_id: user.id,
      tenant_id: 'tenant-1',
      role: 'DRIVER',
      full_name: 'Courier',
      locale: 'ar',
      vat_rate: '0.14',
    }, error: null });
    expect(await getSession()).toMatchObject({
      userId: user.id, tenantId: 'tenant-1', role: 'DRIVER', locale: 'ar', vatRate: 0.14,
    });
  });
});
