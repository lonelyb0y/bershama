# Debloat (Phase D)

Branch `dev`, worktree `201e83/bershama-stabilization`. Runs last, on the
post-B/C tree at `b8a4570`. Evidence logs live in
`$TMPDIR/bershama-perf/debloat/` (`$TMPDIR` = `$HOME/second-brain/scratch`);
this document keeps the numbers and the commands that produced them.

## D1: ponytail-audit

The `ponytail-audit` skill was run over the repo. Full report:
`$TMPDIR/bershama-perf/debloat/ponytail-audit.md`. Summary:

- Load assumed: many concurrent tenant users on dashboards, drivers on mobile.
- No must-fix bug, security or data-loss finding in this pass (auth, RLS and
  the ledger were audited in the earlier app/db audit documents and were not
  re-read line by line here).
- Should fix, all lean: 60 unreachable chart files (9 995 lines); two
  `DataTable` components and two `fail` helpers; two files imported by nothing
  (`shimmering-text.tsx`, `audit-labels.ts`); dead exported actions/helpers;
  unused dependencies.
- Nice to have: generated files dominate LOC; 26 files over 400 lines; the one
  pre-existing eslint `<img>` warning.
- Verdict: healthy at runtime; the real win is lean.
- Not checked: auth flows, RLS policies, ledger SQL, delivery state machine;
  no browser was run.

## D2: ponytail-debt ledger

```
git grep --no-index --exclude-standard -nE '(#|//|/[*]) ?(shortcut|ponytail):'
```

Output: no matches. No `shortcut:` or `ponytail:` markers exist in the
tracked tree, so the ledger is empty: **0 markers, 0 with no trigger.**
No debt was paid off or added in this phase.

## D3: knip

Command (from `apps/web`), output `debloat/knip.log`:

```bash
pnpm dlx knip --include files,exports,dependencies --reporter compact
```

Resolved version: **knip 6.57.0**. Unconfigured findings at the start:

| section | count | notes |
|---|---|---|
| unused files | 65 | 60 of them were the unreachable chart files |
| unused dependencies | 7 packages | all chart-only or never imported |
| unused devDependencies | 3 packages | |
| unused exports | 46 | 31 of them inside the chart module or generated files |

No `knip.json` was added. After triage the remaining findings are not noise
that a config would remove: the 3 "unused files" are real entry points knip
cannot see (a service worker registered by URL string, two scripts called by CI
and an operator doc), `@types/google.maps` is an ambient type package, the
chart exports are the internal API of a kept vendored module, and
`regen.tsx`/`database.types.ts` are generated. A config would suppress true
positives; it would not reveal anything.

## D4: depcheck

Commands, output `debloat/depcheck-web.json`, `debloat/depcheck-root.json`:

```bash
cd apps/web && pnpm dlx depcheck --json
pnpm dlx depcheck --json
```

Resolved version: **depcheck 1.4.7**. Exit code 255 is depcheck's "unused
dependencies found", not a crash.

| scope | unused dependencies | unused devDependencies | missing |
|---|---|---|---|
| apps/web | `@tanstack/react-table`, `@visx/gradient`, `shadcn`, `tw-animate-css` | `@tailwindcss/postcss`, `@types/google.maps`, `tailwindcss` | none |
| root | `@neon/env` | none | none |

No missing dependency was reported, so there is no "missing is a bug" item.

## D5: Triage

Default is delete; a `keep` needs a real reference. Proof command for a file
name (`grep` across the repo excluding `node_modules`, `.next`, `.git`):

```bash
grep -rn --exclude-dir=node_modules --exclude-dir=.next --exclude-dir=.git "<basename-without-ext>" .
```

| # | finding | decision | proof |
|---|---|---|---|
| 1 | 60 chart files under `apps/web/src/components/charts/` (knip) | **delete** (c7a6b22) | Import-graph reachability from the only entry `src/components/dashboard/charts.tsx` (loaded by `deferred-bar-trend.tsx`) lists 33 reachable files and 60 unreachable; knip's list is exactly the same 60 (`comm` both ways: empty). Only 5 `components/charts/...` imports exist in the repo, all in `charts.tsx`; no computed `import()`/`require()` exists in the folder; no chart test exists. |
| 2 | `public/sw.js` (knip) | **keep** | Registered at runtime by URL string: `navigator.serviceWorker.register('/sw.js')` in `src/components/delivery/service-worker-registration.tsx:32`. A static analyser cannot see a string path. |
| 3 | `apps/web/scripts/ci-seed-fixture.mjs` (knip) | **keep** | Called by CI: `.github/workflows/ci.yml:195` (`node apps/web/scripts/ci-seed-fixture.mjs seed`), also `docs/auth-rewrite/ci-neon-branches.md:47`. |
| 4 | `apps/web/scripts/copy-storage-to-r2.mjs` (knip) | **keep** | Documented operator tool: `docs/auth-rewrite/phase-5-storage.md:93,101` (cutover command). |
| 5 | `src/components/shimmering-text.tsx` (knip) | **delete** (3c6728e) | `grep` for `shimmering-text` and `ShimmeringText`: no reference in `src`, `e2e`, `scripts` or docs. |
| 6 | `src/lib/audit-labels.ts` (knip) | **delete** (3c6728e) | `grep` for the file and each export (`labelEntities`, `translateEntityType`, `describeAction`): no reference outside the file. |
| 7 | `@number-flow/react` | **delete** (3c6728e) | Only importer was `charts/chart-stat-flow.tsx`, deleted in c7a6b22; re-grep: no reference. |
| 8 | `@visx/curve`, `@visx/grid`, `d3-array`, `d3-shape` | **delete** (3c6728e) | Only importers were deleted chart files; re-grep after c7a6b22: no reference. |
| 9 | `@visx/gradient` | **delete** (3c6728e) | No import anywhere, before or after the chart deletion. |
| 10 | `@tanstack/react-table` | **delete** (3c6728e) | `grep react-table` in `src`, `e2e`, `scripts`: no reference (also flagged by knip and depcheck). |
| 11 | `@types/d3-array`, `@types/d3-shape` | **delete** (3c6728e) | No reference after the chart deletion; their libraries are gone. |
| 12 | `@types/google.maps` (knip + depcheck) | **keep** | Ambient global types: `src/components/delivery/google-stop-map.tsx` uses the `google.maps` namespace, and `tsconfig.json` has no `types` allow-list, so the package is included implicitly. `grep` cannot see an implicit type dependency. |
| 13 | `shadcn` (depcheck) | **keep** | Imported from CSS: `src/app/globals.css:3` `@import "shadcn/tailwind.css"`. |
| 14 | `tw-animate-css` (depcheck) | **keep** | Imported from CSS: `src/app/globals.css:2`. |
| 15 | `@tailwindcss/postcss`, `tailwindcss` (depcheck) | **keep** | `postcss.config.mjs` loads `@tailwindcss/postcss`; `globals.css:1` imports `tailwindcss`. |
| 16 | `@neon/env` (depcheck, root) | **defer** | No local import (`neon.ts` imports only `@neon/config/v1`). It is a Neon platform package and the root package is outside the web metrics; removing it could break hosted env resolution. Needs a Neon docs check, not a blind deletion. |
| 17 | chart-module exports (knip: `bar.tsx: default`, contexts, hooks, …) | **keep** | The files are reachable through the kept chart subset; these are the internal API of a vendored module. Deleting them would require editing the vendored charts themselves for no measurable win. |
| 18 | `src/components/icons/regen.tsx` exports (knip) | **keep** | Generated file (`regen.icons.json` is the source, 16 518 lines); its exports are the generator's API. |
| 19 | `src/lib/database.types.ts` `Constants` (knip) | **keep** | Generated DB types (`scripts/gen-types.sh`); regenerating restores it. |
| 20 | `dropdown-menu` 8 re-exports (knip) | **delete** (e713e22) | 0 references outside the file after a word-boundary grep; the local definitions and the export entries were removed (152 lines). |
| 21 | `i18n/routing.ts` `localeLabel`, `localeTag`, `getPathname`, `redirect` (knip) | **delete** (e713e22) | 0 references outside the file; callers import `redirect` from `next/navigation`. |
| 22 | `i18n/routing.ts` `localeDirection` (knip) | **unexport** (e713e22) | Used inside the file by `directionOf`; only the `export` keyword was dropped. |
| 23 | All other knip unused exports: `requestProofPhotoUploadAction`, `LogoMark`, `toneShape`, `buttonVariants`, `Field`, `BatchAndProductHints`, 4 auth relations, `reasonLabel`, `formatDate`, `toAuditLogEntry`, `asRows`, `createR2Client`, 3 recaptcha helpers, 3 validation helpers, `fail`/`fromPostgrest`/`fromScalar`, delivery `fail` | **delete or unexport** (ce76497) | Each was checked with `grep -w` outside its file: 0 external references. Whole declarations were deleted when unused inside their file; the `export` keyword was dropped when the symbol is used internally (e.g. `Field` 12 uses inside `form.tsx`). `requestProofPhotoUploadAction` had no caller at all - its doc already said "No file input calls this yet"; it is recoverable from git if the feature is wired later. |
| 24 | duplicated `DataTable` and `fail` helpers (ponytail audit) | **defer** | Merging is a refactor across many callers with test risk, not a deletion. Both copies are used today. |
| 25 | 26 files over 400 lines (ponytail audit) | **defer** | Splitting is a refactor; no behavior is wrong. |
| 26 | eslint `<img>` warning (`admin-mfa-panel.tsx:193`) | **defer** | Pre-existing, unrelated to debloat; fixing it means choosing a loader for a dynamic image. |

## D6/D8: Before and after

Before = `b8a4570` (post-B/C), after = `e713e22` (last debloat commit).
Commands are in `debloat/before/numbers.txt`, `debloat/after/numbers.txt`,
`debloat/before/build.log`, `debloat/after/build.log`.

```bash
git ls-files -z 'apps/web/src/**' | xargs -0 wc -l | tail -1
git ls-files 'apps/web/src/**' | wc -l
node -e "const p=require('./apps/web/package.json');console.log('deps',Object.keys(p.dependencies||{}).length,'devDeps',Object.keys(p.devDependencies||{}).length)"
du -sh apps/web/.next
DATABASE_URL=... DIRECT_URL=... pnpm --filter @bershama/web build
```

| metric | before | after | delta | command |
|---|---|---|---|---|
| Source lines (`apps/web/src`) | 70 672 | 60 026 | **-10 646** | `git ls-files -z 'apps/web/src/**' \| xargs -0 wc -l \| tail -1` |
| Source files (`apps/web/src`) | 300 | 238 | **-62** | `git ls-files 'apps/web/src/**' \| wc -l` |
| Direct dependencies (web) | 41 | 34 | **-7** | node one-liner above |
| Dev dependencies (web) | 20 | 18 | **-2** | node one-liner above |
| Unused deps found | knip: 7 deps + 3 devDeps; depcheck: 4 deps + 3 devDeps | knip: 0 deps + 1 devDep (kept ambient types) | -9 removed | `pnpm dlx knip` / `pnpm dlx depcheck` |
| `.next` size | 1.7G (static 8.6M, server 50M) | 1.7G (static 8.6M, server 50M) | 0 | `du -sh apps/web/.next apps/web/.next/static apps/web/.next/server` |
| Summed First Load JS | n/a | n/a | n/a | The route table of Next 16.3.6 prints `Route (app)` with no Size/First Load JS columns; the metric does not exist in this output. Route list before vs after: identical (`diff` empty). |
| Build time | 8 s elapsed, compiled in 185 ms | 7 s elapsed, compiled in 180 ms | no measurable change | the two build logs (`exit=0 elapsed=Ns`, `✓ Compiled successfully in Nms`). Both are warm-cache Turbopack builds dominated by startup, so the difference is noise. |

Unit tests were unchanged across the phase: 37 files passed / 4 skipped,
425 tests passed / 7 skipped (432) before and after (DB-backed integration
tests skip without the audit env; expected). Lint: 1 pre-existing warning,
0 errors. Typecheck: clean.

## D7: Deletion commits

Each round ran `pnpm --filter @bershama/web lint && ... typecheck && ... test
&& ... build` (logs `debloat/round{1..4}-checks.log`), all exit 0. A dependency
round also ran `pnpm install --lockfile-only` first.

| commit | message | what moved |
|---|---|---|
| c7a6b22 | `chore: remove unused chart components` | 60 files, 9 995 lines |
| ce76497 | `chore: remove unused exports and dead source files` | 15 files, 15 insertions / 229 deletions |
| 3c6728e | `chore: remove unused dependencies and dead files` | 9 packages, lockfile -140 lines, 2 files (270 lines) |
| e713e22 | `chore: remove unused ui and i18n exports` | dropdown-menu -152 lines, routing -16 |

No deletion broke a check, so nothing had to be restored as
`keep (referenced at runtime)`. The runtimes that would have broken are kept by
proof instead (#2-#4, #12-#15 above).

## D9: Final state

SQL layer after the debloat: `./scripts/verify-db.sh` ->
**All 20 suites passed**, 0 failed assertions (`debloat/verify-db.log`).
`git status` after the commits: clean except the intentionally untracked
`docs/BACKEND-OPTIMIZATION-PLAN.md` and `opencode.json`.
