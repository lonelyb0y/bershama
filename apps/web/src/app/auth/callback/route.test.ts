import { NextRequest } from 'next/server';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { auth } from '@/lib/auth';
import { getSession } from '@/lib/session';
import { GET } from './route';

vi.mock('@/lib/auth', () => ({ auth: { api: { getSession: vi.fn() } } }));
vi.mock('@/lib/session', () => ({
  getSession: vi.fn(),
  // The route re-exports this from roles.ts; the mock only needs the mapping.
  homeRouteForRole: (role: string) =>
    role === 'DRIVER' ? '/driver' : role === 'PHARMACY_MANAGER' ? '/pharmacy' : '/admin',
}));
vi.mock('next-intl/navigation', () => ({ createNavigation: () => ({}) }));

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(getSession).mockResolvedValue({ role: 'DRIVER' } as never);
  vi.mocked(auth.api.getSession).mockResolvedValue(null);
});

async function destination(next: string) {
  const url = new URL('https://bershama.invalid/auth/callback');
  url.searchParams.set('next', next);
  const response = await GET(new NextRequest(url));
  return new URL(response.headers.get('location')!).pathname;
}

describe('OAuth callback navigation', () => {
  it('opens the Arabic driver console when Google was started from Arabic login', async () => {
    expect(await destination('/ar')).toBe('/ar/driver');
  });

  it('routes a verified new account to localized setup rather than back to login', async () => {
    vi.mocked(getSession).mockResolvedValue(null);
    vi.mocked(auth.api.getSession).mockResolvedValue({ user: { id: 'new' } } as never);
    expect(await destination('/ar')).toBe('/ar/setup');
  });

  it('returns a visitor with no session at all to login', async () => {
    vi.mocked(getSession).mockResolvedValue(null);
    expect(await destination('/ar')).toBe('/ar/login');
  });

  it('keeps a valid authenticated destination', async () => {
    expect(await destination('/ar/settings')).toBe('/ar/settings');
  });

  it('only uses a supported locale when redirecting', async () => {
    expect(await destination('/fr/login')).toBe('/en/driver');
  });
});
