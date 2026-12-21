# App Layer Baseline Audit (Phase C-audit)

Read-only audit of the Next.js app layer on the audit branch. No database or
app change was made for this document. It feeds the C6–C12 optimization tasks.

- Date: 2026-12-21
- Worktree: `bershama-stabilization`, branch `dev` (optimization branch `perf-audit-20261221`)
- Database: audit branch `perf-audit-20261221` = `br-wandering-scene-bgbu0r0n`
  (copy-on-write clone of production, seeded with the Phase A synthetic scale data)
- Server: the dev server Phase A left running at `http://localhost:3000`
  (same server reused; nothing was rebuilt or restarted for this audit)
- Fixture: `admin@demo.local` (TENANT_ADMIN), repaired on the audit branch in
  Phase A because the production copy's demo accounts do not match the repo
- Raw output: `$TMPDIR/bershama-perf/app/` (`$TMPDIR` = `$HOME/second-brain/scratch`)
- Connection strings stay in `$TMPDIR/bershama-perf/audit.env` (mode 600) and are
  not part of this document.

The Next.js here is 16.3.6 and is not the one in a model's training data, so the
local guides under `apps/web/node_modules/next/dist/docs/` were read before the
caching and streaming analysis (`01-getting-started/08-caching.md`,
`02-guides/caching-without-cache-components.md`, `02-guides/streaming.md`).
`cacheComponents` is **not** enabled in `apps/web/next.config.ts`, so the
previous caching model applies: cookie-reading routes render dynamically, and
the tools are React `cache`, `unstable_cache`, route-segment config and
`revalidatePath`/`revalidateTag`.

## C1: Route p50/p95

Probe: `apps/web/e2e/perf.spec.ts`, seven authenticated surfaces, `RUNS = 20`
with two warmup loads discarded per surface, run against the audit server with
the fixture account. Metrics are the browser's own `PerformanceNavigationTiming`:
`ttfb = responseStart`, `fcp = first-contentful-paint.startTime`,
`srt = responseStart - requestStart` (server render time).

Command:

```bash
export TMPDIR="$HOME/second-brain/scratch" TMP="$TMPDIR" TEMP="$TMPDIR"
cd apps/web
E2E_BASE_URL=http://localhost:3000 npx playwright test e2e/perf.spec.ts --reporter=line \
  > "$TMPDIR/bershama-perf/app/perf-p50p95.log" 2>&1
```

The server only accepts the origin it was started with: driving Playwright at
`http://127.0.0.1:3000` makes Better Auth reject sign-in with
`Invalid origin: http://127.0.0.1:3000`. `http://localhost:3000` is the origin
Phase A used and the one that works.

### Result: not captured

`perf.spec.ts` was raised to `RUNS = 20` with the exact `pct` helper, two warmup
loads discarded, and p50/p95 lines per surface, but no run completed, so the
table below has no numbers. The three attempts and their exact failures:

1. Driven at `http://127.0.0.1:3000`: Better Auth refused sign-in with
   `Invalid origin: http://127.0.0.1:3000` (403 on `/api/auth/sign-in/email`).
2. Driven at `http://localhost:3000` (the origin the server trusts): sign-in
   passed, the probe measured four surfaces, then hit the test timeout at
   `900000ms` while loading `/en/admin/inventory/stocktake` (the seeded audit
   branch makes a dev-server load about ten seconds, and the probe needs seven
   surfaces × twenty-two loads). Playwright flushes the probe's `console.log`
   output only when the test ends, so a timeout loses the samples.
3. Repeated with a `2_700_000ms` timeout: sign-in itself flaked. The shared
   helper `apps/web/e2e/helpers/session.ts` waits 10 s per attempt for the
   post-sign-in navigation, while `/en/admin` takes 10–18 s on this dev server;
   `clickUntilSignedIn` exhausted its 45 s retry budget with the page already
   rendered at `/en/admin`.

Exact tail of attempt 3 (`$TMPDIR/bershama-perf/app/perf-p50p95.log`):

```text
Error: sign-in never left the login form (still at /en/admin; alert: ; heading: Good evening)
    at helpers/session.ts:94
  [cause]: Error: page.waitForURL: Timeout 10000ms exceeded.
  =========================== logs ===========================
  waiting for navigation until "load"
  ============================================================
  Call Log:
  - Timeout 45000ms exceeded while waiting on the predicate
    at clickUntilSignedIn (apps/web/e2e/helpers/session.ts:115:6)
```

The helper is outside this task's write set; a larger per-attempt navigation
timeout there (or a production build instead of the dev server) is what would
unblock the measurement. C2–C5 do not depend on these numbers.


Caveats: development server (unminified, HMR, dev source maps), so absolute
values are not production numbers; the ratios between surfaces and the slow
tail are the finding. The catalog is the A9 synthetic seed, flat (one batch per
product, receipts only), so FEFO and negative-stock paths are not exercised.

## C2: Duplicate round trips per page (code level)

Every authenticated page pays the session floor once (React-`cache`d across
layout, shell and page): one Better Auth session lookup plus one `withSession`
transaction that runs `api.whoami()` and `api.touch()` (nested savepoint). A
`withSession` block costs `N + 6` SQL statements for `N` queries (BEGIN,
`set_config`, `set local role`, the queries, `reset role`, `set_config`,
COMMIT); the session block is about 10 on top of Better Auth's own read. Phase A
measured a stocktake load at **37 statements** in total, which this arithmetic
reproduces. `page SQL blocks` below counts the page's own queries, not the
session floor.

| route | statements per load | distinct tables | repeated query? | candidate merge |
|---|---|---|---|---|
| `/admin` (dashboard) | 7 queries in 1 tx | products, batches, stock_balances, requisitions, audit_logs, facilities | **batches twice** (full list + expiring subset) | read batches once and filter the expiring subset in JS |
| `/admin/analytics` | 4 queries in 1 tx | stock_balances, batches, products, stock_ledger | no exact repeat; all four read whole tables | aggregate in SQL (or bound) instead of loading every row into JS |
| `/admin/deliveries` | 7 queries in 1 tx | trips, vehicles, facilities, profiles, delivery_stops, proofs_of_delivery, requisitions | no exact repeat; `delivery_stops` and `proofs_of_delivery` are whole tables | scope stops/proofs to the listed trips, or paginate |
| `/admin/inventory/batches` | 5 queries in **2 txs** | batches (×5), products | **batches five times** (list + 4 counts) | one batches read, derive the four counts in JS |
| `/admin/inventory` | 8 queries in 1 tx | products (×2), batches (×4), storage_locations, stock_balances | **batches four times**, **products twice** (count + list) | one batches read; product count from the list |
| `/admin/inventory/products` | 4 queries in 1 tx | products (×2), facilities, dosage_forms | products list + one editing row | reuse the listed row when `edit` is an id already in the list |
| `/admin/inventory/requisitions` | 4 queries in 1 tx | requisitions, requisition_lines, products, facilities | no exact repeat; lines unfiltered by the listed requisitions | filter lines by the requisition ids; reference lists per tenant |
| `/admin/inventory/stocktake` | 4 queries in **2 txs** | storage_locations, stock_balances, batches, products | no exact repeat, but two sequential transactions and two `IN (…)` lists built from ids | one join query `balances ⋈ batches ⋈ products`; bound the list |
| `/admin/alerts` | 1 query | alert_events | no | — |
| `/distributor` | 7 queries in 1 tx | products, batches (×2), stock_balances, trips, delivery_stops, audit_logs | **batches twice** | same merge as the dashboard |
| `/driver` | 3 queries in 1 tx, **sequential** (each depends on the previous) | trips, delivery_stops, delivery_returns | no | keep; the dependency is real |
| `/pharmacy` | 4 queries in 1 tx | requisitions, facilities, delivery_stops, batches | no | facilities/products via a tenant-keyed reference cache |
| `/pharmacy/requisitions` | 4 queries in 1 tx (1 then 3) | requisitions, requisition_lines, products, facilities | no | tenant-keyed reference cache for products/facilities |
| `/login`, `/signup`, `/setup`, `/`, `/settings` | 0 page queries (session only) | — | — | — |

Cross-reference with Phase A (A8): the stocktake route was 37 statements / 206
calls over 5 loads + sign-in, i.e. ~39 calls per load; the dominant cost is the
per-`withSession` claim setup, not the queries themselves. Every extra
`withSession` block is ~6 statements of pure overhead, which is why merging
duplicate reads matters more than the reads.

## C3: Cache and revalidation audit

The required grep:

```bash
grep -rnE "unstable_cache|revalidate(Path|Tag)?|cache\(|'use cache'|\"use cache\"|force-dynamic|revalidate =" apps/web/src
```

Findings:

- **React `cache()`** exists only in `apps/web/src/lib/session.ts`:
  `betterAuthSession`, `getSession`, `getSessionClaims`. Layout + shell + page
  therefore share one session and one claims read per request. That is the only
  per-request dedupe in the app.
- **`unstable_cache`: none. `'use cache'`: none. `revalidateTag`: none.
  Segment `revalidate` / `force-dynamic`: none.** Every route decides its
  rendering from `cookies()`/`headers()` (session) only.
- **`revalidatePath`** is called in six action files: alerts, deliveries,
  inventory products, inventory requisitions, driver, settings. Settings
  revalidates `'/'` with `'layout'` (cookie + profile changes); alerts
  revalidates the alerts page and the admin layout.

### Repeated per-request queries `cache()` could dedupe

- None beyond the session: the repeated batch/product reads on the dashboard,
  distributor, inventory and batches pages have **different projections and
  filters**, so `cache()` would not dedupe them as written. Merging them into
  one shared read (C2) is the correct fix, not memoizing the call.

### Global reference reads a cross-request cache could hold

- **None without the tenant id in the key.** Every reference table read by the
  pages (`products`, `facilities`, `dosage_forms`, `storage_locations`) has a
  `tenant_id NOT NULL` column; `tenants` is the only public table without one.
  So: **tenant-scoped data is never cross-request cached** unless the tenant id
  is part of the cache key (and even then a write must revalidate it). i18n
  messages are already static imports of the message files; the drug register
  is generated at build time.
- Safe-if-ever-done: `dosage_forms`/`facilities` keyed by `tenant_id` with a
  tag per tenant, low value at this data size.

### Mutations that need `revalidatePath`/`revalidateTag`

| mutation path | revalidates today | gap |
|---|---|---|
| alerts resolve/ack/scan | `/…/admin/alerts`, `/…/admin` (layout) | fully covered |
| deliveries forms | `/admin/deliveries` | locale-less path; may not match the real URL `/en/admin/deliveries` |
| products/locations | `/…/admin/inventory/products` | covered |
| requisitions decisions/editor | admin requisitions, pharmacy, pharmacy requisitions | covered |
| driver stop actions | `/driver` | locale-less path |
| settings profile/notifications/language | `'/'` with `'layout'` | covered |
| stocktake submit | **nothing** | no `revalidatePath` after counts are posted; relies on the client refresh |

## C4: Suspense streaming audit

**There is no explicit `<Suspense>` in `apps/web/src/app` or
`apps/web/src/components`.** Streaming today is only page-level, through seven
`loading.tsx` files (implicit boundaries): `/admin`, `/admin/deliveries`,
`/admin/inventory`, `…/batches`, `…/products`, `…/requisitions`, `…/stocktake`.
No `loading.tsx` exists for `/driver`, `/pharmacy`, `/pharmacy/requisitions`,
`/distributor`, `/admin/analytics`, `/admin/alerts` or `/settings`.

Awaits before the first meaningful paint, per page (from the page bodies):

| page | awaits before paint |
|---|---|
| `/admin` | `params`, `searchParams`, translations, `getSession`, 7 queries (1 tx) |
| `/admin/analytics` | `params`, translations, `getSession`, `searchParams`, 4 queries (1 tx) |
| `/admin/deliveries` | `params`, `searchParams`, translations, `getSession`, 7 queries (1 tx) |
| `/admin/inventory/batches` | `params`, translations, `getSession`, `searchParams`, 2 parallel txs (list + 4 counts) |
| `/admin/inventory` | `params`, translations, `getSession`, 8 queries (1 tx) |
| `/admin/inventory/products` | `params`, translations, `getSession`, `searchParams`, 4 queries (1 tx) |
| `/admin/inventory/requisitions` | `params`, `searchParams`, translations, `getSession`, 4 queries (1 tx) |
| `/admin/inventory/stocktake` | `params`, translations, `getSession`, `searchParams`, tx 1 (locations), tx 2 (balances, batches, products) |
| `/admin/alerts` | `params`, `searchParams`, translations, `getSession`, 1 query |
| `/distributor` | `params`, `getSession`, 7 queries (1 tx) |
| `/driver` | `params`, 2 translation namespaces, `getSession`, 3 sequential queries (1 tx) |
| `/pharmacy` | `params`, 2 translation namespaces, `getSession`, 4 queries (1 tx) |
| `/pharmacy/requisitions` | `params`, `getSession`, `searchParams`, translations, 4 queries (1 tx) |
| `/settings` | `params`, translations, `getSession` |
| `/`, `/login`, `/signup`, `/setup` | `params`, translations, `getSession` |

Ranked by A6 execution time (Phase A's EXPLAIN, seeded scale; the page's SQL is
mostly sub-millisecond, so the ranking also weighs the render cost A4/A6
observed):

1. **`/admin/inventory/stocktake`** — 10.8–12.6 s per request at seeded scale, ~11 200 DOM nodes; batches `IN` 1.34 ms + products `IN` 0.74 ms + balances 0.29 ms. The count sheet is the page's primary action, so it must not be streamed away; the right fix is bounding/paginating the list, then a Suspense boundary only around secondary chrome.
2. **`/admin/deliveries`** — 7 whole-table reads (`delivery_stops`, `proofs_of_delivery`, `profiles`, allocated `requisitions`) filtered in JS; each query ~1 ms at seeded scale, but rows and JS filtering grow unbounded. Candidates: `DeliveryMap` and the stops/proof lists, which do not gate the dispatch forms.
3. **`/admin` (dashboard)** — 7 queries 0.3–0.65 ms each; candidates: the expiry table, the audit panel and the pending-requisitions column (stat tiles depend on the same data and stay).
4. **`/distributor`** — same shape as the dashboard; candidates: the expiring table and recent-activity panel.
5. **`/admin/inventory`** — 8 queries; candidates: the zones table and at-risk lots panel.
6. **`/admin/analytics`** — 4 full-table reads plus the heaviest client-side aggregation in the app (per-product filters over all balances and ledger rows); candidate: everything below the stat row, including the deferred chart and the coverage table.
7. **`/admin/inventory/batches`** — two transactions; candidate: the four count tiles as their own boundary.
8. **`/admin/inventory/requisitions`** — candidate: the recently-resolved panel.
9. **`/driver`** — 3 sequential queries; candidates: `DeliveryMap` and the live-position reporter, which do not gate arrive/sign.
10. **`/pharmacy`, `/pharmacy/requisitions`, `/admin/inventory/products`, `/admin/alerts`** — single transaction each; the list/form is the primary content.
11. **`/settings`, `/`, `/login`, `/signup`, `/setup`** — session only.

**Pages that set cookies or call Server Actions** (never put a Suspense
boundary after these; the stream cannot set cookies once started):

- cookie writes: `settings` (language action writes the locale cookie; sign-out
  everywhere), `login`, `signup`, `setup` (auth actions set/clear the session
  cookie), the sign-out route.
- Server Action forms/buttons: `admin` and `admin/alerts` (scan, resolve/ack),
  `admin/deliveries` (new run/vehicle/stop/dispatch/handoff),
  `admin/inventory/products` (product/location forms),
  `admin/inventory/requisitions` (new/submit/approve/reject/line editor),
  `admin/inventory/stocktake` (submit counts), `driver` (start/close, arrive,
  sign, fail, return, live position), `pharmacy` and
  `pharmacy/requisitions` (new/submit/line editor/decisions), `settings`
  (profile, notifications, language, sessions, MFA).

## C5: Pagination audit

`limit present? | page param? | stable order by? | total count?`

| list (where read) | limit | page param | stable order | total count |
|---|---|---|---|---|
| stocktake balances (stocktake page) | **no** | no | no (filtered by location) | no |
| stocktake batches/products (`IN` lists) | implicit (balance ids) | no | no | no |
| products table (`/admin/inventory/products`) | 200 | **no** (search only) | `name_en` — not unique | **no** (footer prints shown as total) |
| batches list (`/admin/inventory/batches`) | 200 | no | `expiry_date` — **not unique** | 4 separate counts, not of the filtered list |
| alerts (`/admin/alerts`) | 200 | no | `first_seen_at desc` — **not unique** | **no** (open/resolved counts computed from the capped 200) |
| requisitions queue (admin requisitions) | 50 | no | `requested_at desc` — **not unique** | no |
| requisition lines (admin requisitions) | 200 | no | **no** | no (and not filtered by the listed requisitions) |
| trips (`/admin/deliveries`) | 30 | no | `run_date desc` — **not unique** | no |
| delivery stops (`/admin/deliveries`) | **no** | no | no | no |
| proofs of delivery (`/admin/deliveries`) | **no** | no | no | no |
| driver profiles (`/admin/deliveries`) | **no** | no | no | no |
| allocated requisitions (`/admin/deliveries`) | **no** | no | no | no |
| my requisitions (`/pharmacy`) | 50 | no | `requested_at desc` — **not unique** | no |
| delivered stops (`/pharmacy`) | **no** | no | no | no |
| requisition lines (`/pharmacy/requisitions`) | **no** (bounded by one requisition) | no | no | no |
| active products (`/pharmacy`, `/pharmacy/requisitions`, admin requisitions) | **no** | no | no | no |
| facilities / dosage_forms / storage_locations / vehicles | **no** (reference lists) | no | mostly no | no |
| dashboard products/batches/balances | **no** | no | no | n/a (aggregated in JS) |
| dashboard requisitions / audit | 10 / 8 | no | `requested_at desc` / `occurred_at desc` — not unique | no |
| distributor products/batches/balances/delivery_stops | **no** | no | no | n/a |
| distributor trips / audit | 30 / 3 | no | not unique | no |
| analytics balances/batches/products | **no** | no | no | n/a |
| analytics ledger (30/90 d) | **no** | no | no | no |
| driver trip / stops / returns | 1 / by trip / by stops | no | `sequence` (stops) | no |

There is no stock-movement list page in this branch; the ledger is read only by
`/admin/analytics`. Notifications are the alerts list plus the settings
preferences.

Flagged:

- **Unbounded lists:** stocktake balances, delivery stops and proofs, driver
  profiles, allocated requisitions, delivered stops, active products/facilities
  reference lists, analytics whole-table reads.
- **`limit` without a deterministic tiebreaker:** batches (`expiry_date`), trips
  (`run_date`), requisitions (`requested_at`), alerts (`first_seen_at`), audit
  logs (`occurred_at`), products (`name_en`). Add `, id` as the last sort key.
- **Counts read from a capped list:** the alerts open/resolved badges and the
  products footer total are computed from at most 200 rows, so they are wrong
  as soon as the table is bigger.

## Ranked candidate list (input to C6–C12)

1. **Bound and paginate the stocktake sheet** and replace its two `IN`-list
   queries with one join; it is the only surface measured in seconds.
2. **Merge duplicate tenant reads** into one query per table per request:
   batches on the batches page (5→1), inventory (4→1), dashboard and
   distributor (2→1); product counts from the product list.
3. **Give every `limit` a unique tiebreaker** (`… , id`) and a real total where
   the UI claims one (products footer, alerts badges). Page params are absent
   everywhere, so "limit" is currently silent truncation.
4. **Bound the whole-table selects** on deliveries/distributor (stops, proofs,
   profiles, allocated requisitions) by run or status.
5. **Stream secondary panels** behind Suspense, in the C4 order, never after a
   cookie-writing action; `loading.tsx` already covers seven routes at page
   level.
6. **Batch the stocktake submission**: each counted line is its own server
   action and `withSession` transaction today (up to 500 per sheet).
7. **Reference caching**: only worth it keyed by tenant id; never cache
   tenant-scoped rows across tenants.
