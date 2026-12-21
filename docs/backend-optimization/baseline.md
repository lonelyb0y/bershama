# Backend Optimization Baseline (Phase 0)

Every later phase compares its "after" numbers against this file. Commands are
reproducible from the repository root on branch `dev`; raw logs stay in
`$TMPDIR/bershama-perf/baseline/` (scratch, not committed).

## Starting point

- `BASELINE_SHA`: `993d87c56716a6b56d2d7e4f62490fef2a6b4eef`
- `git log -1 --oneline`: `993d87c Merge remote-tracking branch 'origin/main' into dev`
- `git branch --show-current`: `dev`
- Worktree: `201e83/bershama-stabilization`
- `git status --short` before: only untracked `docs/BACKEND-OPTIMIZATION-PLAN.md` and `opencode.json` (intentionally untracked, left alone)

## Tool versions

| Tool | Value | Command |
|---|---|---|
| Node | v24.22.3 | `node -v` |
| pnpm | 12.6.0 | `pnpm -v` |
| PostgreSQL client | psql (PostgreSQL) 18.3 | `psql --version` |
| PostgreSQL server binaries | initdb/pg_ctl/psql at `/usr/sbin` | `command -v initdb pg_ctl psql` |

## Baseline numbers

| # | Metric | Value | Command |
|---|---|---|---|
| 1 | Unit tests | 41 test files passed, 431 tests passed, 59.17s | `pnpm --filter @bershama/web test` |
| 2 | SQL suites | 19 suites passed, 471 assertions, 0 failed | `./scripts/verify-db.sh` |
| 3 | Lint | exit 0; 1 warning (`@next/next/no-img-element` at `apps/web/src/components/auth/admin-mfa-panel.tsx:193`) | `pnpm --filter @bershama/web lint` |
| 4 | Typecheck | exit 0, no diagnostics | `pnpm --filter @bershama/web typecheck` |
| 5 | Source lines (`apps/web/src`) | 70501 | `git ls-files -z 'apps/web/src/**' \| xargs -0 wc -l \| tail -1` |
| 6 | Source files (`apps/web/src`) | 300 | `git ls-files 'apps/web/src/**' \| wc -l` |
| 7 | Dependencies (web) | deps 41, devDeps 20 | `node -e "const p=require('./apps/web/package.json');console.log('deps',Object.keys(p.dependencies||{}).length,'devDeps',Object.keys(p.devDependencies||{}).length)"` |
| 8 | Production build | exit 0, compiled in 5.6s; all routes dynamic except `/icon.svg` and `/opengraph-image` | `pnpm --filter @bershama/web build` |
| 9 | Build output size | `apps/web/.next` 1.7G (`.next/static` 8.6M, `.next/server` 50M) | `du -sh apps/web/.next` |

Notes on the SQL run: the pgTAP extension is not installed on this machine, so
`verify-db.sh` used its compatibility shim (reported as a warning); migrations and
`seed.sql` applied cleanly.

Note on the build run: `DATABASE_URL` and `DIRECT_URL` were overridden to an
unreachable local endpoint for the build, so no production database could be
contacted (Global Constraint 3). The build succeeded with that override; every
route is dynamic, so nothing was rendered from a database at build time.

## Anomalies observed (not fixed)

- Loading the root env file with bash (`set -a; . ./.env.local; set +a`) prints
  `./.env.local:27: parse error near '&'` and stops at that line. No values were
  read into this document. The Next.js runner (`apps/web/scripts/run-next.mjs`)
  loads the same file through Node's `loadEnvFile`, which parses it correctly, so
  the build is unaffected.
- There is no root `AGENTS.md` in this worktree; the applicable instructions are
  `apps/web/AGENTS.md` (generated Next.js rules block).
