// Cloudflare R2 file storage, server-only.
//
// Phase 5 of the Supabase exit (docs/auth-rewrite/phase-5-storage.md). The app
// never had Supabase Storage call sites -- proof photos were a free-form
// `photo_url` string and signatures are stored inline on the proof row by
// design -- so this module is the first storage layer, built around the one
// file-shaped column that exists: proofs_of_delivery.photo_url, which now
// stores an R2 *key* (never a URL) for new proofs.
//
// The bucket is private. Browsers never see credentials or a public URL:
// they receive a short-lived presigned URL, issued only after the tenant/role
// checks below, and upload/download directly against R2 with that URL.

import 'server-only';

import {
  DeleteObjectCommand,
  GetObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { sql } from 'drizzle-orm';

import { queryRows, withUserSession } from '@/lib/data';
import { ROLES_BY_SURFACE } from '@/lib/roles';
import { getSession } from '@/lib/session';

/** Presigned URLs live for five minutes: long enough to upload on mobile data, no longer. */
export const PRESIGN_TTL_SECONDS = 300;

const PHOTO_CONTENT_TYPE_EXTENSIONS: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

export interface R2Config {
  accessKeyId: string;
  secretAccessKey: string;
  bucket: string;
  endpoint: string;
}

function envValue(env: NodeJS.ProcessEnv, name: string): string | undefined {
  const value = env[name]?.trim();
  return value === '' ? undefined : value;
}

function requireEnvValue(env: NodeJS.ProcessEnv, name: string): string {
  const value = envValue(env, name);
  if (!value) {
    // Names only, never values: this message ends up in server logs.
    throw new Error(
      `Missing environment variable ${name}. Copy .env.example to .env.local at the repository root and fill it in.`,
    );
  }
  return value;
}

/**
 * R2 configuration from the environment. The endpoint falls back to the
 * account's standard R2 endpoint when R2_ENDPOINT is not set.
 */
export function r2ConfigFromEnv(env: NodeJS.ProcessEnv = process.env): R2Config {
  const accountId = envValue(env, 'R2_ACCOUNT_ID');
  const endpoint =
    envValue(env, 'R2_ENDPOINT') ??
    (accountId
      ? `https://${accountId}.r2.cloudflarestorage.com`
      : requireEnvValue(env, 'R2_ENDPOINT'));
  return {
    accessKeyId: requireEnvValue(env, 'R2_ACCESS_KEY_ID'),
    secretAccessKey: requireEnvValue(env, 'R2_SECRET_ACCESS_KEY'),
    bucket: requireEnvValue(env, 'R2_BUCKET'),
    endpoint,
  };
}

export function createR2Client(config: R2Config): S3Client {
  return new S3Client({
    region: 'auto',
    endpoint: config.endpoint,
    credentials: {
      accessKeyId: config.accessKeyId,
      secretAccessKey: config.secretAccessKey,
    },
  });
}

let cachedClient: S3Client | undefined;
let cachedConfig: R2Config | undefined;

function clientAndConfig(): { client: S3Client; config: R2Config } {
  if (!cachedClient || !cachedConfig) {
    cachedConfig = r2ConfigFromEnv();
    cachedClient = createR2Client(cachedConfig);
  }
  return { client: cachedClient, config: cachedConfig };
}

/** Test seam: drop the cached client so changed env vars take effect. */
export function resetR2ClientForTests(): void {
  cachedClient = undefined;
  cachedConfig = undefined;
}

function assertObjectKey(key: string): void {
  if (
    key.trim() === '' ||
    key.startsWith('/') ||
    key.split('/').some((segment) => segment === '..')
  ) {
    throw new Error('Invalid storage object key');
  }
}

export interface PresignOptions {
  expiresInSeconds?: number;
}

/** Short-lived URL a browser may PUT one object to. Key and bucket stay server-side. */
export async function presignPutUrl(
  key: string,
  options: PresignOptions & { contentType?: string } = {},
): Promise<string> {
  assertObjectKey(key);
  const { client, config } = clientAndConfig();
  const command = new PutObjectCommand({
    Bucket: config.bucket,
    Key: key,
    ...(options.contentType ? { ContentType: options.contentType } : {}),
  });
  return getSignedUrl(client, command, {
    expiresIn: options.expiresInSeconds ?? PRESIGN_TTL_SECONDS,
  });
}

/** Short-lived URL a browser may GET one object from. */
export async function presignGetUrl(
  key: string,
  options: PresignOptions = {},
): Promise<string> {
  assertObjectKey(key);
  const { client, config } = clientAndConfig();
  const command = new GetObjectCommand({ Bucket: config.bucket, Key: key });
  return getSignedUrl(client, command, {
    expiresIn: options.expiresInSeconds ?? PRESIGN_TTL_SECONDS,
  });
}

/**
 * Delete one object. Low-level on purpose: proofs are immutable evidence with
 * no delete policy in the database, so there is deliberately no authorized
 * proof-delete wrapper -- this exists for ops scripts (smoke cleanup, the
 * one-off copy/migration tooling) where the caller already holds authority.
 */
export async function deleteObject(key: string): Promise<void> {
  assertObjectKey(key);
  const { client, config } = clientAndConfig();
  await client.send(new DeleteObjectCommand({ Bucket: config.bucket, Key: key }));
}

/*
 * ── Proof photos ────────────────────────────────────────────────────────────
 *
 * Keys are built server-side, never supplied by the client:
 *   proofs/<tenantId>/<stopId>/photo.<ext>
 * A driver can only mint an upload URL for a stop on a trip assigned to them
 * (the same ownership check stopReached uses in driver/actions.ts), and a
 * download URL only for their own tenant's proof: admin-surface roles, or the
 * assigned driver. RLS scopes the lookups; the explicit tenant/driver checks
 * here keep the rule readable at the storage boundary too.
 */

/** The server-built R2 key for a stop's proof photo. */
export function proofPhotoKey(tenantId: string, stopId: string, contentType: string): string {
  const extension = PHOTO_CONTENT_TYPE_EXTENSIONS[contentType.trim().toLowerCase()];
  if (!extension) {
    throw new Error(`Unsupported proof photo content type: ${contentType}`);
  }
  return `proofs/${tenantId}/${stopId}/photo.${extension}`;
}

/** True when `value` is exactly the key this server would mint for that stop's photo. */
export function isProofPhotoKeyFor(value: string, tenantId: string, stopId: string): boolean {
  const prefix = `proofs/${tenantId}/${stopId}/photo.`;
  if (!value.startsWith(prefix)) return false;
  return Object.values(PHOTO_CONTENT_TYPE_EXTENSIONS).includes(value.slice(prefix.length));
}

interface StopDriverRow {
  driver_id: string | null;
}

/**
 * Upload URL for a driver's proof photo, or null when the caller may not
 * upload one for this stop (not signed in, not a driver, stop not theirs, or
 * an unsupported content type).
 */
export async function getProofPhotoPutUrl(
  stopId: string,
  contentType: string,
): Promise<{ url: string; key: string } | null> {
  const session = await getSession();
  if (!session || session.role !== 'DRIVER') return null;

  const rows = await withUserSession((tx) =>
    queryRows<StopDriverRow>(
      tx,
      sql`select t.driver_id from delivery_stops s
            join trips t on t.id = s.trip_id
            where s.id = ${stopId} limit 1`,
    ),
  );
  if (rows[0]?.driver_id !== session.userId) return null;

  let key: string;
  try {
    key = proofPhotoKey(session.tenantId, stopId, contentType);
  } catch {
    return null;
  }
  return { url: await presignPutUrl(key, { contentType }), key };
}

interface ProofPhotoRow {
  tenant_id: string;
  photo_url: string | null;
  driver_id: string | null;
}

/**
 * Download URL for a proof photo, or null when the caller may not see it.
 *
 * Legacy values: photo_url predates R2 and may hold a full URL written before
 * keys existed. Those are returned verbatim (they were already public strings
 * in the database); anything key-shaped must belong to the caller's tenant.
 */
export async function getProofPhotoGetUrl(proofId: string): Promise<string | null> {
  const session = await getSession();
  if (!session) return null;

  const rows = await withUserSession((tx) =>
    queryRows<ProofPhotoRow>(
      tx,
      sql`select p.tenant_id, p.photo_url, t.driver_id
            from proofs_of_delivery p
            join delivery_stops s on s.id = p.stop_id
            join trips t on t.id = s.trip_id
            where p.id = ${proofId} limit 1`,
    ),
  );
  const proof = rows[0];
  if (!proof || proof.tenant_id !== session.tenantId || !proof.photo_url) return null;

  const maySee =
    ROLES_BY_SURFACE.admin.includes(session.role) || proof.driver_id === session.userId;
  if (!maySee) return null;

  if (/^https?:\/\//i.test(proof.photo_url)) return proof.photo_url;
  if (!proof.photo_url.startsWith(`proofs/${session.tenantId}/`)) return null;
  return presignGetUrl(proof.photo_url);
}
