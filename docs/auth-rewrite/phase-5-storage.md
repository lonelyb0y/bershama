# Phase 5 — Storage → R2

Status: storage layer landed and proven against the real bucket. There were
no Supabase Storage call sites to replace (see inventory) — this phase adds
the R2 layer around the one file-shaped column that exists, wires its
authorization boundary, and ships the one-off copy tooling for cutover.

## Inventory (apps/web/src, verified by grep)

**Supabase Storage API usage: none.** No `.storage.from(...)`, `upload`,
`download`, `list`, `remove`, `getPublicUrl`, or `createSignedUrl` anywhere in
`apps/web/src`. No `<input type="file">` anywhere either. This matches the
phase-0 audit ("no app-code upload/download call sites to replace").

**DB columns that can hold a file path/URL/data:**

| Column | Type | How it is used today |
| --- | --- | --- |
| `proofs_of_delivery.photo_url` | `text`, nullable | The only file-shaped column. `completeStopAction` (driver/actions.ts) copies a client-supplied `photo_url` form string verbatim into `api.complete_stop(p_photo_url)`, which stores `nullif(btrim(...), '')`. No UI produces the field (the sign form in stop-actions.tsx has no such input; `lib/delivery/offline-queue.ts` only carries it through replay), and no page renders it (admin deliveries selects `id, stop_id, recipient_name, meaning, signed_at` only). Legacy values, if any exist in production, are unknown free-form strings. |
| `proofs_of_delivery.signature_data` | `text`, nullable | Inline canvas data URI from `components/delivery/signature-pad.tsx`. Deliberately **not** storage: the file's own comment states a signature in Storage could be orphaned from the delivery it evidences. Stays inline. |
| `products.*` | — | **No image column exists.** Product images were never part of the schema or UI; nothing to migrate. |
| `storage_locations` table | — | Warehouse locations domain table. Unrelated to file storage (grep false positive). |

Migrations define no storage buckets (`storage.buckets` never appears), so
there is no repo evidence any Supabase bucket was ever provisioned for this
app. `@supabase/ssr` / `@supabase/supabase-js` remain in
`apps/web/package.json` with zero imports in `src` — removing them is phase 7.

## What landed

### `apps/web/src/lib/r2.ts` (server-only)

- `@aws-sdk/client-s3` + `@aws-sdk/s3-request-presigner`; region `auto`.
- Config from env only: `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`
  required; endpoint is `R2_ENDPOINT`, falling back to
  `https://<R2_ACCOUNT_ID>.r2.cloudflarestorage.com`. Missing-variable errors
  name the variable, never a value. Keys are never logged or exposed.
- Exports: `presignPutUrl(key, {contentType, expiresInSeconds})`,
  `presignGetUrl(key, {expiresInSeconds})`, `deleteObject(key)`. Default TTL
  300s (short-lived). Keys are validated (non-empty, no leading `/`, no `..`
  segment) before signing.
- `deleteObject` is intentionally low-level with **no proof-delete wrapper**:
  proofs are immutable evidence (no DELETE policy in the DB; see the
  `proofs_of_delivery` table comment in the baseline). It exists for ops
  tooling that already holds authority.

### Proof-photo authorization (same checks the driver flow already uses)

Keys are built server-side: `proofs/<tenantId>/<stopId>/photo.<ext>`
(jpeg/png/webp only) — a client never chooses a key.

- `getProofPhotoPutUrl(stopId, contentType)` → `{url, key} | null`. Requires a
  DRIVER session assigned to the stop's trip (`trips.driver_id = session.userId`,
  the same ownership test as `stopReached` in driver/actions.ts).
- `getProofPhotoGetUrl(proofId)` → presigned GET URL or `null`. Requires the
  proof's tenant to equal the session tenant (RLS scopes the lookup; the check
  is repeated at the storage boundary), plus admin-surface role
  (`ROLES_BY_SURFACE.admin`) or the assigned driver. Legacy full URLs in
  `photo_url` are returned verbatim for authorized readers; key-shaped values
  outside the caller's tenant prefix are refused.
- Wiring in `driver/actions.ts`: new `requestProofPhotoUploadAction` server
  action (thin wrapper over the PUT helper) and validation in
  `completeStopAction` — a key-shaped `photo_url` that is not the key minted
  for that tenant/stop is dropped (never stored), so a client cannot attach
  another tenant's object to its proof; legacy `http(s)://` values pass
  through unchanged. Dropping rather than refusing keeps delivery evidence
  recordable if a photo upload went wrong.

### Tests — `apps/web/src/lib/r2.test.ts` (28 tests)

Mocked `@aws-sdk/client-s3` / `s3-request-presigner` capture exactly what the
server asks R2 to sign: bucket, key, content type, TTL (default 300s, explicit
override), endpoint fallback vs explicit `R2_ENDPOINT`, region `auto`, missing
env naming without leaking values, invalid-key rejection, and the full
authorization matrix (signed-out, wrong role, wrong driver, cross-tenant,
legacy URL, foreign-prefix key).

### Real round-trip (scratch smoke, 2026-12-19)

`$HOME/second-brain/scratch/r2-smoke/smoke.mjs` loads the repo-root
`.env.local` (values never printed), presigns a PUT for
`_smoke/smoke-<timestamp>.txt`, uploads 26 bytes, presigns a GET, compares
bytes, deletes the object, and confirms it is gone (HEAD fails):

```
ok=true bytes=26 key=_smoke/smoke-1797711493528.txt
```

No buckets were created, deleted, or reconfigured; the temp object was deleted.

## Copy script for existing objects (not run)

`apps/web/scripts/copy-storage-to-r2.mjs` — operator tool for cutover. Reads
(list + download) from Supabase Storage with the service key and writes to R2
**preserving keys exactly**, skipping objects already present unless
`--overwrite`. Given the inventory (no bucket in repo, no upload code ever),
the expected result is zero objects — `--dry-run` is the safe first command:

```
cd apps/web
node --env-file=../../.env.local scripts/copy-storage-to-r2.mjs --bucket <supabase-bucket> [--prefix <folder>] [--dry-run] [--overwrite]
```

Required env (names only): `NEXT_PUBLIC_SUPABASE_URL` (or `SUPABASE_URL`),
`SUPABASE_SECRET_KEY`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`,
and `R2_ENDPOINT` or `R2_ACCOUNT_ID`. Output is counts/keys/sizes only. It was
**not** run against production or staging.

## Follow-ups (deliberately not in this increment)

- Driver photo capture UI: a file input in the sign form calling
  `requestProofPhotoUploadAction`, PUTting to R2, and submitting the returned
  key as `photo_url`. Until then the upload path exists but is uncalled,
  exactly as the old free-form field was.
- Admin deliveries proof display: render `photo_url` (via
  `getProofPhotoGetUrl`) and `signature_data` — neither is shown today; that
  is a product decision, not storage plumbing.
- If production `photo_url` values turn out to be Supabase URLs backed by a
  real bucket, point the copy script at that bucket during the phase-6 freeze
  and rewrite values to keys then; the column is `text`, so no schema change
  is needed either way.
- Phase 7 removes the now-unused `@supabase/*` packages.
