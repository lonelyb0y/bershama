#!/usr/bin/env bash
# Create or delete the ephemeral Neon branch the browser suite runs against.
#
# The branch is a copy-on-write clone of `dev` -- never of production or staging
# -- so a test run can write freely and disappear afterwards. Design:
# docs/auth-rewrite/ci-neon-branches.md.
#
#   scripts/ci-neon.sh create
#   scripts/ci-neon.sh delete
#
# create reads NEON_API_KEY and NEON_PROJECT_ID (required), NEON_PARENT_BRANCH
# (default dev) and CI_BRANCH_NAME (default ci-<run>-<attempt>). When GITHUB_ENV
# is set it appends DATABASE_URL (pooled), DIRECT_URL and NEON_BRANCH_ID; the
# connection strings are masked first and never printed.
#
# delete reads NEON_API_KEY, NEON_PROJECT_ID and NEON_BRANCH_ID. It refuses any
# branch whose name does not start with `ci-`, so it cannot delete `dev`,
# `staging` or `production` even if handed the wrong id.
set -euo pipefail

readonly API='https://console.neon.tech/api/v2'

log() { printf '\033[1;34m==>\033[1m %s\n' "$*"; }
die() { printf '::error::%s\n' "$*" >&2; exit 1; }
warn() { printf '::warning::%s\n' "$*" >&2; }

require_api_env() {
  [ -n "${NEON_API_KEY:-}" ] || die "NEON_API_KEY is not set"
  [ -n "${NEON_PROJECT_ID:-}" ] || die "NEON_PROJECT_ID is not set"
}

# Bounded retries only: a real network dependency, but no unbounded waiting.
api() {
  local method="$1" path="$2" body="${3:-}"
  local -a args=(
    -fsS --retry 3 --retry-delay 2 --retry-connrefused --max-time 30
    -X "$method"
    -H "Authorization: Bearer $NEON_API_KEY"
    -H 'Accept: application/json'
  )
  if [ -n "$body" ]; then
    args+=(-H 'Content-Type: application/json' -d "$body")
  fi
  curl "${args[@]}" "$API$path"
}

# HTTP status without the body, for calls where 404 is an expected answer.
api_status() {
  curl -sS -o /dev/null -w '%{http_code}' --max-time 30 \
    -H "Authorization: Bearer $NEON_API_KEY" "$API$1" || true
}

refuse_reserved_name() {
  local name="$1" what="$2"
  case "${name,,}" in
    production|staging|main|primary|master)
      die "refusing $what '$name': CI may only use ephemeral branches" ;;
  esac
}

cmd_create() {
  require_api_env

  local parent="${NEON_PARENT_BRANCH:-dev}"
  local name="${CI_BRANCH_NAME:-ci-${GITHUB_RUN_ID:?GITHUB_RUN_ID is not set}-${GITHUB_RUN_ATTEMPT:-1}}"
  refuse_reserved_name "$parent" "to branch from"
  refuse_reserved_name "$name" "to create"

  local branches parent_fields parent_id parent_default
  branches="$(api GET "/projects/$NEON_PROJECT_ID/branches?limit=100")" \
    || die "could not list the project's branches"
  parent_fields="$(printf '%s' "$branches" | PARENT="$parent" python3 -c '
import json, os, sys
branches = json.load(sys.stdin)["branches"]
match = [b for b in branches if b["name"] == os.environ["PARENT"]]
if len(match) != 1:
    print("ERR")
else:
    b = match[0]
    print(b["id"], "true" if b.get("default") else "false")
')" || die "could not parse the branch list"
  [ "$parent_fields" != ERR ] || die "parent branch '$parent' not found"
  read -r parent_id parent_default <<<"$parent_fields"
  [ "$parent_default" = false ] || die "refusing to branch from the project default branch"

  local body created parsed branch_id db_name role_name direct pooled
  body="$(NAME="$name" PARENT_ID="$parent_id" python3 -c '
import json, os
print(json.dumps({
    "branch": {"name": os.environ["NAME"], "parent_id": os.environ["PARENT_ID"]},
    "endpoints": [{"type": "read_write"}],
}))
')"
  created="$(api POST "/projects/$NEON_PROJECT_ID/branches" "$body")" \
    || die "could not create branch '$name'"
  parsed="$(printf '%s' "$created" | python3 -c '
import json, sys
data = json.load(sys.stdin)
databases = data.get("databases") or []
print(data["branch"]["id"])
print(databases[0]["name"] if databases else "neondb")
print((databases[0].get("owner_name") if databases else None) or "neondb_owner")
')" || die "could not parse the created branch"
  { read -r branch_id; read -r db_name; read -r role_name; } <<<"$parsed"

  # The create response only carries a connection URI when the parent has one
  # role and one database; this project has many roles, so ask for the URIs
  # explicitly. Bounded retries: the endpoint can still be starting.
  connection_uri() {
    local pooled="$1" attempt out uri
    for attempt in $(seq 1 5); do
      if out="$(api GET "/projects/$NEON_PROJECT_ID/connection_uri?branch_id=$branch_id&database_name=$db_name&role_name=$role_name&pooled=$pooled")"; then
        uri="$(printf '%s' "$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["uri"])')" || uri=''
        if [ -n "$uri" ]; then printf '%s' "$uri"; return 0; fi
      fi
      sleep 2
    done
    return 1
  }
  direct="$(connection_uri false)" || die "could not obtain the direct connection URI"
  pooled="$(connection_uri true)" || die "could not obtain the pooled connection URI"

  printf '::add-mask::%s\n' "$direct"
  printf '::add-mask::%s\n' "$pooled"
  if [ -n "${GITHUB_ENV:-}" ]; then
    {
      printf 'NEON_BRANCH_ID=%s\n' "$branch_id"
      printf 'DIRECT_URL=%s\n' "$direct"
      printf 'DATABASE_URL=%s\n' "$pooled"
    } >> "$GITHUB_ENV"
  fi
  log "branch $name ($branch_id) created from $parent"
}

cmd_delete() {
  require_api_env

  if [ -z "${NEON_BRANCH_ID:-}" ]; then
    log "no ephemeral branch was created; nothing to delete"
    return 0
  fi

  local status info name
  status="$(api_status "/projects/$NEON_PROJECT_ID/branches/$NEON_BRANCH_ID")"
  case "$status" in
    404) log "branch $NEON_BRANCH_ID is already gone" ; return 0 ;;
    200) ;;
    *) die "could not read branch $NEON_BRANCH_ID (HTTP $status)" ;;
  esac
  info="$(api GET "/projects/$NEON_PROJECT_ID/branches/$NEON_BRANCH_ID")" \
    || die "could not read branch $NEON_BRANCH_ID"
  name="$(printf '%s' "$info" | python3 -c 'import json,sys; print(json.load(sys.stdin)["branch"]["name"])')" \
    || die "could not parse branch $NEON_BRANCH_ID"
  case "$name" in
    ci-*) ;;
    *) die "refusing to delete non-ephemeral branch '$name'" ;;
  esac

  api DELETE "/projects/$NEON_PROJECT_ID/branches/$NEON_BRANCH_ID" >/dev/null \
    || die "could not delete branch '$name'"

  # Bounded wait so a lingering branch is visible instead of silently eating the
  # project's branch quota.
  local attempt
  for attempt in $(seq 1 30); do
    [ "$(api_status "/projects/$NEON_PROJECT_ID/branches/$NEON_BRANCH_ID")" != 404 ] || {
      log "branch $name deleted"
      return 0
    }
    sleep 2
  done
  warn "branch $name was deleted but is still reported after 60s"
}

case "${1:-}" in
  create) cmd_create ;;
  delete) cmd_delete ;;
  *) die "usage: scripts/ci-neon.sh [create|delete]" ;;
esac
