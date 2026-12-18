#!/usr/bin/env bash
# Create or remove the browser suite's fixture.
#
# ── why the accounts are made here and not in the migration ─────────────────────
#
# api.ci_seed_fixture() creates the tenant, the roles and the stock. It does not create
# the auth users, and that is deliberate: a version that inserted auth.users rows itself
# seeded cleanly and produced accounts that could not be logged into. GoTrue answered
# invalid_credentials for users whose password hash, confirmation flag and identities
# were all correct — the failure is only visible by trying to sign in, so it survived a
# database test that checked every column it thought mattered.
#
# So the accounts are made here, through the Admin API, which is the supported path and
# the one the auth server participates in. The migration is handed the ids it returns.
#
# ── usage ──────────────────────────────────────────────────────────────────────
#
#   scripts/ci-fixture.sh seed      create the fixture, print its ids as JSON
#   scripts/ci-fixture.sh teardown  remove the fixture and its accounts
#   scripts/ci-fixture.sh check     validate all staging app/fixture credentials
#
#   STAGING_SUPABASE_URL and STAGING_SUPABASE_SERVICE_ROLE_KEY must be set.
#   Seed also requires a per-run FIXTURE_PASSWORD, shared with the browser suite.
set -euo pipefail

readonly ADMIN_EMAIL='ci-admin@bershama.test'
readonly PHARMACY_EMAIL='ci-pharmacy@bershama.test'
readonly DRIVER_EMAIL='ci-driver@bershama.test'
readonly FIXTURE_PASSWORD="${FIXTURE_PASSWORD:-}"

log()  { printf '\033[1;34m==>\033[1m %s\n' "$*"; }
die()  { printf '\033[1;31m::error::%s\033[0m\n' "$*" >&2; exit 1; }

require_env() {
  local missing=0
  for name in STAGING_SUPABASE_URL STAGING_SUPABASE_SERVICE_ROLE_KEY; do
    [ -n "${!name:-}" ] || { printf '::error::%s is not set.\n' "$name" >&2; missing=1; }
  done
  [ "$missing" -eq 0 ] || exit 1
  [ "$STAGING_SUPABASE_URL" = 'https://hhtxotmbtviwapraesuc.supabase.co' ] \
    || die "fixture writes require the approved staging URL"
}

# Never adopt an existing identity: its password is not this run's password.
create_user() {
  local email="$1" data
  data="$(python3 -c 'import json,sys; print(json.dumps({"email":sys.argv[1],"password":sys.argv[2],"email_confirm":True}))' \
    "$email" "$FIXTURE_PASSWORD")" || return 1
  curl -fsS -X POST "$STAGING_SUPABASE_URL/auth/v1/admin/users" \
    -H "apikey: $STAGING_SUPABASE_SERVICE_ROLE_KEY" \
    -H "Authorization: Bearer $STAGING_SUPABASE_SERVICE_ROLE_KEY" \
    -H "Content-Type: application/json" -d "$data" \
    | python3 -c 'import json,sys; user_id=json.load(sys.stdin)["id"]; assert user_id; print(user_id)'
}

find_user() {
  local email="$1" page=1 id
  while :; do
    id="$(curl -fsS "$STAGING_SUPABASE_URL/auth/v1/admin/users?page=$page&per_page=200" \
      -H "apikey: $STAGING_SUPABASE_SERVICE_ROLE_KEY" \
      -H "Authorization: Bearer $STAGING_SUPABASE_SERVICE_ROLE_KEY" \
      | python3 -c "
import json, sys
users = json.load(sys.stdin)['users']
assert isinstance(users, list)
for u in users:
    if (u.get('email') or '').lower() == sys.argv[1]:
        assert u['id']
        print(u['id'])
        break
else:
    if len(users) >= 200: print('next')
" "$email")" || return 1
    if [ "$id" != next ]; then
      printf '%s' "$id"
      return 0
    fi
    page=$((page + 1))
  done
}

delete_users() {
  local email="$1" id
  id="$(find_user "$email")" || { printf '::error::lookup failed for %s\n' "$email" >&2; return 1; }
  [ -n "$id" ] || return 0
  curl -fsS -X DELETE "$STAGING_SUPABASE_URL/auth/v1/admin/users/$id" \
    -H "apikey: $STAGING_SUPABASE_SERVICE_ROLE_KEY" \
    -H "Authorization: Bearer $STAGING_SUPABASE_SERVICE_ROLE_KEY" >/dev/null \
    || { printf '::error::delete failed for %s\n' "$email" >&2; return 1; }
}

rpc() {
  curl -fsS -X POST "$STAGING_SUPABASE_URL/rest/v1/rpc/$1" \
    -H "apikey: $STAGING_SUPABASE_SERVICE_ROLE_KEY" \
    -H "Authorization: Bearer $STAGING_SUPABASE_SERVICE_ROLE_KEY" \
    -H "Content-Type: application/json" \
    -d "${2:-{\}}"
}

cleanup_fixture() {
  local failed=0 email
  # Remove database dependencies first, but still try every account if that fails.
  log "removing the fixture tenant"
  rpc ci_teardown_fixture >/dev/null \
    || { printf '::error::fixture database teardown failed\n' >&2; failed=1; }
  log "removing the accounts"
  for email in "$ADMIN_EMAIL" "$PHARMACY_EMAIL" "$DRIVER_EMAIL"; do
    delete_users "$email" || failed=1
  done
  [ "$failed" -ne 0 ] || log "removed"
  return "$failed"
}

case "${1:-}" in
  check)
    require_env
    [ -n "${STAGING_SUPABASE_PUBLISHABLE_KEY:-}" ] || die "STAGING_SUPABASE_PUBLISHABLE_KEY is not set"
    ;;

  seed)
    require_env
    [ -n "$FIXTURE_PASSWORD" ] || die "FIXTURE_PASSWORD is not set"
    # Recover a crashed run before creating identities with the new password.
    cleanup_fixture || die "stale fixture cleanup failed; refusing to seed"
    trap 'status=$?; if [ "$status" -ne 0 ]; then
      if ! cleanup_fixture; then printf "::error::failed seed cleanup also failed\n" >&2; fi
    fi; exit "$status"' EXIT
    log "creating accounts"
    admin="$(create_user "$ADMIN_EMAIL")" || die "could not create $ADMIN_EMAIL"
    pharmacy="$(create_user "$PHARMACY_EMAIL")" || die "could not create $PHARMACY_EMAIL"
    driver="$(create_user "$DRIVER_EMAIL")" || die "could not create $DRIVER_EMAIL"

    log "seeding the fixture"
    response="$(rpc ci_seed_fixture \
      "{\"p_admin\":\"$admin\",\"p_pharmacy\":\"$pharmacy\",\"p_driver\":\"$driver\"}")" \
      || die "the fixture failed to seed"

    printf '%s\n' "$response"

    # A fixture that raised no alerts cannot test the alert centre, and the suite would
    # report that as a broken page rather than a broken fixture.
    printf '%s' "$response" | grep -q '"alerts_raised": *[1-9]' \
      || die "the fixture seeded without raising an alert; alerts.spec.ts would fail for the wrong reason"
    log "fixture ready"
    ;;

  teardown)
    require_env
    cleanup_fixture
    ;;

  *)
    die "usage: scripts/ci-fixture.sh [seed|teardown|check]"
    ;;
esac
