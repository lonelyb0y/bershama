import { NextRequest } from 'next/server';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createSupabaseServerClient } from '@/lib/supabase/server';
import { GET } from './route';

vi.mock('@/lib/supabase/server', () => ({ createSupabaseServerClient: vi.fn() }));
vi.mock('next-intl/navigation', () => ({ createNavigation: () => ({}) }));

const query = vi.fn();

beforeEach(() => {
  vi.resetAllMocks();
  query.mockResolvedValue({ data: { role: 'DRIVER', is_active: true }, error: null });
  vi.mocked(createSupabaseServerClient).mockResolvedValue({
    auth: {
      exchangeCodeForSession: async () => ({ error: null }),
      getUser: async () => ({ data: { user: { id: 'courier' } }, error: null }),
    },
    from: () => ({ select: () => ({ eq: () => ({ single: query, maybeSingle: query }) }) }),
  } as never);
});

async function destination(next: string, code = 'fixture') {
  const url = new URL('https://bershama.invalid/auth/callback');
  url.searchParams.set('next', next);
  if (code) url.searchParams.set('code', code);
  const response = await GET(new NextRequest(url));
  return new URL(response.headers.get('location')!).pathname;
}

describe('OAuth callback navigation', () => {
  it('opens the Arabic driver console when Google was started from Arabic login', async () => {
    expect(await destination('/ar')).toBe('/ar/driver');
  });

  it('routes a verified new account to localized setup rather than back to login', async () => {
    query.mockResolvedValue({ data: null, error: null });
    expect(await destination('/ar')).toBe('/ar/setup');
  });

  it('returns an inactive account to login', async () => {
    query.mockResolvedValue({ data: { role: 'DRIVER', is_active: false }, error: null });
    expect(await destination('/ar/driver')).toBe('/ar/login');
  });

  it('keeps a valid authenticated destination', async () => {
    expect(await destination('/ar/settings')).toBe('/ar/settings');
  });

  it('only uses a supported locale when redirecting a callback with no code', async () => {
    expect(await destination('/fr/login', '')).toBe('/en/login');
  });
});
