#!/usr/bin/env node
// One-off copy of existing Supabase Storage objects into Cloudflare R2,
// preserving object keys exactly (no data rewrite: the same path is the R2 key).
//
// This is an operator tool, not app runtime code. It only READS from Supabase
// (list + download with the service key) and only WRITES to R2. It never
// prints secret values -- progress is counts, keys, and byte sizes only.
//
// The inventory (docs/auth-rewrite/phase-5-storage.md) found no storage
// buckets defined in this repo and no app code that ever uploaded objects, so
// there may be nothing to copy. `--dry-run` lists what would move and is the
// safe first command. Do not run against production without the cutover
// freeze in REWRITE-PLAN.md phase 6.
//
// Usage (from apps/web, after `pnpm install`):
//   node --env-file=../../.env.local scripts/copy-storage-to-r2.mjs --bucket <supabase-bucket> [--prefix <folder>] [--dry-run] [--overwrite]
//
// Required env (names only):
//   NEXT_PUBLIC_SUPABASE_URL (or SUPABASE_URL), SUPABASE_SECRET_KEY
//   R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET
//   R2_ENDPOINT, or R2_ACCOUNT_ID to derive https://<account>.r2.cloudflarestorage.com

import { HeadObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';

const args = process.argv.slice(2);
const flag = (name) => {
  const index = args.indexOf(name);
  return index === -1 ? undefined : args[index + 1];
};
const hasFlag = (name) => args.includes(name);

const bucket = flag('--bucket');
const prefix = flag('--prefix') ?? '';
const dryRun = hasFlag('--dry-run');
const overwrite = hasFlag('--overwrite');

if (!bucket) {
  console.error('Usage: copy-storage-to-r2.mjs --bucket <supabase-bucket> [--prefix <folder>] [--dry-run] [--overwrite]');
  process.exit(2);
}

function requireEnv(name) {
  const value = process.env[name]?.trim();
  if (!value) {
    console.error(`Missing environment variable ${name}.`);
    process.exit(2);
  }
  return value;
}

const supabaseUrl = (process.env.NEXT_PUBLIC_SUPABASE_URL || process.env.SUPABASE_URL || '').replace(/\/$/, '');
if (!supabaseUrl) {
  console.error('Missing environment variable NEXT_PUBLIC_SUPABASE_URL (or SUPABASE_URL).');
  process.exit(2);
}
const supabaseKey = requireEnv('SUPABASE_SECRET_KEY');

const endpoint =
  process.env.R2_ENDPOINT?.trim() ||
  `https://${requireEnv('R2_ACCOUNT_ID')}.r2.cloudflarestorage.com`;
const r2Bucket = requireEnv('R2_BUCKET');
const r2 = new S3Client({
  region: 'auto',
  endpoint,
  credentials: {
    accessKeyId: requireEnv('R2_ACCESS_KEY_ID'),
    secretAccessKey: requireEnv('R2_SECRET_ACCESS_KEY'),
  },
});

const HEADERS = {
  apikey: supabaseKey,
  Authorization: `Bearer ${supabaseKey}`,
};

/** Every object key under `folder` in the source bucket, depth-first. */
async function listKeys(folder) {
  const keys = [];
  let offset = 0;
  const limit = 1000;
  for (;;) {
    const response = await fetch(`${supabaseUrl}/storage/v1/object/list/${bucket}`, {
      method: 'POST',
      headers: { ...HEADERS, 'Content-Type': 'application/json' },
      body: JSON.stringify({ prefix: folder, limit, offset, sortBy: { column: 'name', order: 'asc' } }),
    });
    if (!response.ok) {
      console.error(`List failed (HTTP ${response.status}) under prefix "${folder}".`);
      process.exit(1);
    }
    const entries = await response.json();
    if (!Array.isArray(entries) || entries.length === 0) break;
    for (const entry of entries) {
      const key = folder ? `${folder}/${entry.name}` : entry.name;
      if (entry.id === null) keys.push(...(await listKeys(key)));
      else keys.push(key);
    }
    if (entries.length < limit) break;
    offset += entries.length;
  }
  return keys;
}

async function download(key) {
  const path = key.split('/').map(encodeURIComponent).join('/');
  const response = await fetch(`${supabaseUrl}/storage/v1/object/${bucket}/${path}`, { headers: HEADERS });
  if (!response.ok) throw new Error(`download HTTP ${response.status}`);
  return Buffer.from(await response.arrayBuffer());
}

async function existsInR2(key) {
  try {
    await r2.send(new HeadObjectCommand({ Bucket: r2Bucket, Key: key }));
    return true;
  } catch {
    return false;
  }
}

const keys = await listKeys(prefix);
console.log(`found ${keys.length} object(s) in source bucket under "${prefix}"`);

let copied = 0;
let skipped = 0;
let bytesTotal = 0;
for (const key of keys) {
  if (!overwrite && (await existsInR2(key))) {
    skipped += 1;
    console.log(`skip (already in R2): ${key}`);
    continue;
  }
  const body = await download(key);
  if (dryRun) {
    console.log(`would copy: ${key} (${body.length} bytes)`);
    continue;
  }
  await r2.send(new PutObjectCommand({ Bucket: r2Bucket, Key: key, Body: body }));
  // Read back through a presigned-style GET round-trip is overkill here; a
  // HEAD confirms the object landed under the preserved key.
  await r2.send(new HeadObjectCommand({ Bucket: r2Bucket, Key: key }));
  copied += 1;
  bytesTotal += body.length;
  console.log(`copied: ${key} (${body.length} bytes)`);
}

console.log(
  dryRun
    ? `dry-run done: ${keys.length} candidate(s), ${skipped} already present`
    : `done: ${copied} copied (${bytesTotal} bytes), ${skipped} skipped, ${keys.length} total`,
);
