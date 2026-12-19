// R2 storage boundary: presigning, config, and the tenant/role checks that
// guard proof-photo URLs. The AWS SDK is mocked -- these tests assert what the
// server asks R2 to sign, never the network. The one real round-trip lives in
// the scratch smoke script documented in docs/auth-rewrite/phase-5-storage.md.

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const { clientCtor, clientSend, getSignedUrl, getSession, queryRows } = vi.hoisted(() => ({
  clientCtor: vi.fn(),
  clientSend: vi.fn(),
  getSignedUrl: vi.fn(),
  getSession: vi.fn(),
  queryRows: vi.fn(),
}));

vi.mock('@aws-sdk/client-s3', () => {
  class S3Client {
    constructor(config: unknown) {
      clientCtor(config);
    }
    send = clientSend;
  }
  class PutObjectCommand {
    constructor(readonly input: Record<string, unknown>) {}
  }
  class GetObjectCommand {
    constructor(readonly input: Record<string, unknown>) {}
  }
  class DeleteObjectCommand {
    constructor(readonly input: Record<string, unknown>) {}
  }
  return { S3Client, PutObjectCommand, GetObjectCommand, DeleteObjectCommand };
});

vi.mock('@aws-sdk/s3-request-presigner', () => ({ getSignedUrl }));

vi.mock('@/lib/data', () => ({
  withUserSession: async (fn: (tx: unknown) => Promise<unknown>) => fn({}),
  queryRows,
}));

vi.mock('@/lib/session', () => ({ getSession }));

import {
  deleteObject,
  getProofPhotoGetUrl,
  getProofPhotoPutUrl,
  isProofPhotoKeyFor,
  presignGetUrl,
  presignPutUrl,
  proofPhotoKey,
  r2ConfigFromEnv,
  resetR2ClientForTests,
  PRESIGN_TTL_SECONDS,
} from './r2';

const TENANT = '11111111-1111-1111-1111-111111111111';
const OTHER_TENANT = '22222222-2222-2222-2222-222222222222';
const STOP = '33333333-3333-3333-3333-333333333333';
const PROOF = '44444444-4444-4444-4444-444444444444';
const DRIVER = '55555555-5555-5555-5555-555555555555';

type Session = {
  userId: string;
  tenantId: string;
  role: string;
};

function session(overrides: Partial<Session> = {}): Session {
  return { userId: DRIVER, tenantId: TENANT, role: 'DRIVER', ...overrides };
}

function setTestEnv(overrides: Record<string, string | undefined> = {}) {
  const values: Record<string, string | undefined> = {
    R2_ACCOUNT_ID: 'account-1',
    R2_ACCESS_KEY_ID: 'test-access-key',
    R2_SECRET_ACCESS_KEY: 'test-secret-key',
    R2_BUCKET: 'bershama-test',
    R2_ENDPOINT: undefined,
    ...overrides,
  };
  for (const [name, value] of Object.entries(values)) {
    if (value === undefined) delete process.env[name];
    else process.env[name] = value;
  }
  resetR2ClientForTests();
}

beforeEach(() => {
  vi.clearAllMocks();
  setTestEnv();
  clientSend.mockResolvedValue({});
  getSignedUrl.mockImplementation(
    async (
      _client: unknown,
      command: { input: { Key: string } },
      options: { expiresIn: number },
    ) => `https://signed.example/${command.input.Key}?expires=${options.expiresIn}`,
  );
  getSession.mockResolvedValue(session());
  queryRows.mockResolvedValue([]);
});

afterEach(() => {
  for (const name of [
    'R2_ACCOUNT_ID',
    'R2_ACCESS_KEY_ID',
    'R2_SECRET_ACCESS_KEY',
    'R2_BUCKET',
    'R2_ENDPOINT',
  ]) {
    delete process.env[name];
  }
  resetR2ClientForTests();
});

describe('r2 config', () => {
  it('derives the endpoint from the account id when R2_ENDPOINT is absent', () => {
    expect(r2ConfigFromEnv().endpoint).toBe('https://account-1.r2.cloudflarestorage.com');
  });

  it('prefers an explicit R2_ENDPOINT', () => {
    setTestEnv({ R2_ENDPOINT: 'https://custom.example.test' });
    expect(r2ConfigFromEnv().endpoint).toBe('https://custom.example.test');
  });

  it('names the missing variable without printing any value', () => {
    setTestEnv({ R2_SECRET_ACCESS_KEY: undefined });
    let message = '';
    try {
      r2ConfigFromEnv();
    } catch (error) {
      message = error instanceof Error ? error.message : String(error);
    }
    expect(message).toContain('R2_SECRET_ACCESS_KEY');
    expect(message).not.toContain('test-access-key');
    expect(message).not.toContain('account-1');
  });

  it('builds the client with region auto and env credentials', async () => {
    await presignGetUrl('proofs/x/y/photo.jpg');
    expect(clientCtor).toHaveBeenCalledWith(
      expect.objectContaining({
        region: 'auto',
        endpoint: 'https://account-1.r2.cloudflarestorage.com',
        credentials: { accessKeyId: 'test-access-key', secretAccessKey: 'test-secret-key' },
      }),
    );
  });
});

describe('presigning', () => {
  it('presignPutUrl signs a PUT for the configured bucket with the short default TTL', async () => {
    const url = await presignPutUrl(`proofs/${TENANT}/${STOP}/photo.jpg`, {
      contentType: 'image/jpeg',
    });
    expect(url).toContain(`proofs/${TENANT}/${STOP}/photo.jpg`);
    const [, command, options] = getSignedUrl.mock.calls[0] as [
      unknown,
      { input: Record<string, unknown>; constructor: { name: string } },
      { expiresIn: number },
    ];
    expect(command.constructor.name).toBe('PutObjectCommand');
    expect(command.input).toEqual({
      Bucket: 'bershama-test',
      Key: `proofs/${TENANT}/${STOP}/photo.jpg`,
      ContentType: 'image/jpeg',
    });
    expect(options.expiresIn).toBe(PRESIGN_TTL_SECONDS);
  });

  it('presignGetUrl signs a GET and honours an explicit TTL', async () => {
    await presignGetUrl('proofs/t/s/photo.png', { expiresInSeconds: 60 });
    const [, command, options] = getSignedUrl.mock.calls[0] as [
      unknown,
      { input: Record<string, unknown>; constructor: { name: string } },
      { expiresIn: number },
    ];
    expect(command.constructor.name).toBe('GetObjectCommand');
    expect(command.input).toEqual({ Bucket: 'bershama-test', Key: 'proofs/t/s/photo.png' });
    expect(options.expiresIn).toBe(60);
  });

  it('deleteObject sends a DeleteObjectCommand for the key', async () => {
    await deleteObject('proofs/t/s/photo.jpg');
    expect(clientSend).toHaveBeenCalledTimes(1);
    const command = clientSend.mock.calls[0][0] as {
      constructor: { name: string };
      input: Record<string, unknown>;
    };
    expect(command.constructor.name).toBe('DeleteObjectCommand');
    expect(command.input).toEqual({ Bucket: 'bershama-test', Key: 'proofs/t/s/photo.jpg' });
  });

  it.each(['', '   ', '/absolute/key.jpg', 'proofs/../secret', 'a/../../b'])(
    'rejects invalid key %j before signing',
    async (key) => {
      await expect(presignGetUrl(key)).rejects.toThrow('Invalid storage object key');
      await expect(presignPutUrl(key)).rejects.toThrow('Invalid storage object key');
      await expect(deleteObject(key)).rejects.toThrow('Invalid storage object key');
      expect(getSignedUrl).not.toHaveBeenCalled();
      expect(clientSend).not.toHaveBeenCalled();
    },
  );
});

describe('proof photo keys', () => {
  it('builds the tenant/stop-scoped key the server mints', () => {
    expect(proofPhotoKey(TENANT, STOP, 'image/jpeg')).toBe(
      `proofs/${TENANT}/${STOP}/photo.jpg`,
    );
    expect(proofPhotoKey(TENANT, STOP, 'image/png')).toBe(
      `proofs/${TENANT}/${STOP}/photo.png`,
    );
  });

  it('refuses unsupported content types', () => {
    expect(() => proofPhotoKey(TENANT, STOP, 'application/pdf')).toThrow(/content type/);
    expect(() => proofPhotoKey(TENANT, STOP, 'image/gif')).toThrow(/content type/);
  });

  it('recognises only the exact key minted for that tenant and stop', () => {
    const key = proofPhotoKey(TENANT, STOP, 'image/webp');
    expect(isProofPhotoKeyFor(key, TENANT, STOP)).toBe(true);
    expect(isProofPhotoKeyFor(key, OTHER_TENANT, STOP)).toBe(false);
    expect(isProofPhotoKeyFor(key, TENANT, PROOF)).toBe(false);
    expect(isProofPhotoKeyFor(`proofs/${TENANT}/${STOP}/photo.exe`, TENANT, STOP)).toBe(false);
    expect(isProofPhotoKeyFor(`https://example.test/${key}`, TENANT, STOP)).toBe(false);
  });
});

describe('getProofPhotoPutUrl authorization', () => {
  it('returns null signed out', async () => {
    getSession.mockResolvedValue(null);
    expect(await getProofPhotoPutUrl(STOP, 'image/jpeg')).toBeNull();
    expect(getSignedUrl).not.toHaveBeenCalled();
  });

  it('returns null for a non-driver role even on their own tenant', async () => {
    getSession.mockResolvedValue(session({ role: 'DISPATCHER' }));
    expect(await getProofPhotoPutUrl(STOP, 'image/jpeg')).toBeNull();
    expect(queryRows).not.toHaveBeenCalled();
  });

  it('returns null when the stop is on another driver\u2019s trip', async () => {
    queryRows.mockResolvedValue([{ driver_id: 'someone-else' }]);
    expect(await getProofPhotoPutUrl(STOP, 'image/jpeg')).toBeNull();
    expect(getSignedUrl).not.toHaveBeenCalled();
  });

  it('returns null when the stop does not exist in the caller\u2019s scope', async () => {
    queryRows.mockResolvedValue([]);
    expect(await getProofPhotoPutUrl(STOP, 'image/jpeg')).toBeNull();
  });

  it('returns null for an unsupported content type', async () => {
    queryRows.mockResolvedValue([{ driver_id: DRIVER }]);
    expect(await getProofPhotoPutUrl(STOP, 'application/pdf')).toBeNull();
    expect(getSignedUrl).not.toHaveBeenCalled();
  });

  it('issues a PUT URL for the server-built key to the assigned driver', async () => {
    queryRows.mockResolvedValue([{ driver_id: DRIVER }]);
    const result = await getProofPhotoPutUrl(STOP, 'image/jpeg');
    expect(result?.key).toBe(`proofs/${TENANT}/${STOP}/photo.jpg`);
    expect(result?.url).toContain(`proofs/${TENANT}/${STOP}/photo.jpg`);
  });
});

describe('getProofPhotoGetUrl authorization', () => {
  const key = `proofs/${TENANT}/${STOP}/photo.jpg`;
  const proofRow = (overrides: Record<string, unknown> = {}) => ({
    tenant_id: TENANT,
    photo_url: key,
    driver_id: DRIVER,
    ...overrides,
  });

  it('returns null signed out and for a missing proof', async () => {
    getSession.mockResolvedValue(null);
    expect(await getProofPhotoGetUrl(PROOF)).toBeNull();
    getSession.mockResolvedValue(session());
    queryRows.mockResolvedValue([]);
    expect(await getProofPhotoGetUrl(PROOF)).toBeNull();
  });

  it('returns null for a proof with no photo', async () => {
    queryRows.mockResolvedValue([proofRow({ photo_url: null })]);
    expect(await getProofPhotoGetUrl(PROOF)).toBeNull();
    expect(getSignedUrl).not.toHaveBeenCalled();
  });

  it('returns null across tenants even for an admin role', async () => {
    getSession.mockResolvedValue(session({ role: 'TENANT_ADMIN', userId: 'admin-1' }));
    queryRows.mockResolvedValue([proofRow({ tenant_id: OTHER_TENANT })]);
    expect(await getProofPhotoGetUrl(PROOF)).toBeNull();
    expect(getSignedUrl).not.toHaveBeenCalled();
  });

  it('issues a GET URL to same-tenant admin-surface roles', async () => {
    getSession.mockResolvedValue(session({ role: 'ANALYST', userId: 'analyst-1' }));
    queryRows.mockResolvedValue([proofRow()]);
    expect(await getProofPhotoGetUrl(PROOF)).toContain(key);
  });

  it('issues a GET URL to the assigned driver, not to another driver', async () => {
    queryRows.mockResolvedValue([proofRow()]);
    expect(await getProofPhotoGetUrl(PROOF)).toContain(key);

    getSession.mockResolvedValue(session({ userId: 'other-driver' }));
    expect(await getProofPhotoGetUrl(PROOF)).toBeNull();
  });

  it('returns a legacy full URL verbatim for an authorized reader', async () => {
    getSession.mockResolvedValue(session({ role: 'DISPATCHER', userId: 'dispatcher-1' }));
    queryRows.mockResolvedValue([proofRow({ photo_url: 'https://legacy.example/p.jpg' })]);
    expect(await getProofPhotoGetUrl(PROOF)).toBe('https://legacy.example/p.jpg');
    expect(getSignedUrl).not.toHaveBeenCalled();
  });

  it('refuses a key-shaped value outside the caller\u2019s tenant prefix', async () => {
    getSession.mockResolvedValue(session({ role: 'TENANT_ADMIN', userId: 'admin-1' }));
    queryRows.mockResolvedValue([
      proofRow({ photo_url: `proofs/${OTHER_TENANT}/${STOP}/photo.jpg` }),
    ]);
    expect(await getProofPhotoGetUrl(PROOF)).toBeNull();
    expect(getSignedUrl).not.toHaveBeenCalled();
  });
});
