#!/usr/bin/env bash
# Isolated contract tests: curl is replaced before the fixture script runs.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export TMPDIR="${TMPDIR:-$HOME/second-brain/scratch}"
work="$(mktemp -d "$TMPDIR/ci-fixture-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
cat > "$work/bin/curl" <<'CURL'
#!/usr/bin/env bash
set -euo pipefail
method=GET data='' code='' url='' fail_http=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -H) shift 2 ;;
    -d) data="$2"; shift 2 ;;
    -w) code="$2"; shift 2 ;;
    -fsS) fail_http=1; shift ;;
    http://*|https://*) url="$1"; shift ;;
    *) shift ;;
  esac
done
printf '%s %s\n' "$method" "$url" >> "$CASE_DIR/calls"
case "$method $url" in
  'GET http://127.0.0.1:3000/en/login')
    [ -f "$CASE_DIR/app-bound" ] ;;
  'POST '*/rest/v1/rpc/ci_teardown_fixture)
    [ "$SCENARIO" != rpc-failure ] || { echo 'fake RPC failed' >&2; exit 22; }
    printf '{}' ;;
  'GET '*/auth/v1/admin/users\?*)
    [ "$SCENARIO" != lookup-failure ] || { echo 'fake lookup failed' >&2; exit 22; }
    if [ "$SCENARIO" = malformed-lookup ]; then printf '{}'; exit 0; fi
    if [ "$SCENARIO" = paginated ] && [[ "$url" == *'page=1&'* ]]; then
      python3 -c 'import json; print(json.dumps({"users":[{"email":"other@example.test"}]*200}))'
      exit 0
    fi
    printf '{"users":['
    sep=''
    for role in admin pharmacy driver; do
      if [ -f "$CASE_DIR/created-$role" ] || [ ! -f "$CASE_DIR/deleted-$role" ]; then
        id="$role"
        [ ! -f "$CASE_DIR/created-$role" ] || id="new-$role"
        printf '%s{"id":"%s","email":"ci-%s@bershama.test"}' "$sep" "$id" "$role"
        sep=,
      fi
    done
    printf ']}' ;;
  'DELETE '*/auth/v1/admin/users/*)
    role="${url##*/}"
    role="${role#new-}"
    if [ "$SCENARIO" = delete-failure ] && [ "$role" = admin ]; then
      echo 'fake delete failed' >&2; exit 22
    fi
    touch "$CASE_DIR/deleted-$role"
    rm -f "$CASE_DIR/created-$role"
    printf '{}' ;;
  'POST '*/auth/v1/admin/users)
    role="$(printf '%s' "$data" | python3 -c 'import json,sys; print(json.load(sys.stdin)["email"].split("@")[0][3:])')"
    if [ ! -f "$CASE_DIR/deleted-$role" ]; then
      printf '{"error":"already exists"}'
      [ -z "$code" ] || printf '\n422'
      [ "$fail_http" -eq 0 ] || exit 22
      exit 0
    fi
    printf '%s' "$data" | python3 -c 'import json,os,sys; assert json.load(sys.stdin)["password"] == os.environ["FIXTURE_PASSWORD"]'
    touch "$CASE_DIR/created-$role"
    printf '{"id":"new-%s"}' "$role"
    [ -z "$code" ] || printf '\n201'
    ;;
  'POST '*/rest/v1/rpc/ci_seed_fixture)
    [ "$SCENARIO" != seed-rpc-failure ] || { echo 'fake seed failed' >&2; exit 22; }
    printf '%s' "$data" | python3 -c 'import json,sys; assert json.load(sys.stdin) == {"p_admin":"new-admin","p_pharmacy":"new-pharmacy","p_driver":"new-driver"}'
    printf '{"alerts_raised":1}' ;;
  *) echo 'unexpected fake request' >&2; exit 90 ;;
esac
CURL
chmod +x "$work/bin/curl"

failures=0
run_case() {
  local scenario="$1" action="$2" target="$3" expected="$4" status=0
  export CASE_DIR="$work/$scenario" SCENARIO="$scenario"
  mkdir "$CASE_DIR"
  : > "$CASE_DIR/calls"
  PATH="$work/bin:$PATH" \
    STAGING_SUPABASE_URL="$target" STAGING_SUPABASE_SERVICE_ROLE_KEY=fake-staging-key \
    STAGING_SUPABASE_PUBLISHABLE_KEY=fake-publishable-key \
    SUPABASE_URL="$target" SUPABASE_SERVICE_ROLE_KEY=fake-generic-key \
    FIXTURE_PASSWORD='random-per-run-test-password' \
    bash "$root/scripts/ci-fixture.sh" "$action" > "$CASE_DIR/output" 2>&1 || status=$?
  if { [ "$expected" = success ] && [ "$status" -ne 0 ]; } ||
     { [ "$expected" = failure ] && [ "$status" -eq 0 ]; }; then
    echo "FAIL: $scenario exit status $status (expected $expected)"
    failures=$((failures + 1))
  fi
}
assert_calls() {
  local pattern="$1" expected="$2" actual
  actual="$(grep -c "$pattern" "$CASE_DIR/calls" || :)"
  if [ "$actual" -ne "$expected" ]; then
    echo "FAIL: $SCENARIO made $actual matching calls (expected $expected)"
    failures=$((failures + 1))
  fi
}

approved=https://hhtxotmbtviwapraesuc.supabase.co
for action in seed teardown check; do
  run_case "wrong-target-$action" "$action" https://production.supabase.co failure
  assert_calls . 0
done
run_case approved-check check "$approved" success
assert_calls . 0
run_case rpc-failure teardown "$approved" failure
assert_calls '^DELETE ' 3
grep -q 'fake RPC failed' "$CASE_DIR/output" || { echo 'FAIL: RPC error hidden'; failures=$((failures + 1)); }
run_case lookup-failure teardown "$approved" failure
assert_calls '^GET ' 3
grep -q 'lookup failed for' "$CASE_DIR/output" || { echo 'FAIL: lookup error hidden'; failures=$((failures + 1)); }
run_case malformed-lookup teardown "$approved" failure
assert_calls '^GET ' 3
run_case delete-failure teardown "$approved" failure
assert_calls '^DELETE ' 3
grep -q 'delete failed for' "$CASE_DIR/output" || { echo 'FAIL: delete error hidden'; failures=$((failures + 1)); }
run_case cleanup-success teardown "$approved" success
assert_calls '^DELETE ' 3
run_case paginated teardown "$approved" success
assert_calls '^GET ' 6
assert_calls '^DELETE ' 3
run_case stale-accounts seed "$approved" success
assert_calls '^DELETE ' 3
assert_calls '^POST .*/auth/v1/admin/users$' 3
run_case seed-rpc-failure seed "$approved" failure
assert_calls '^DELETE .*/new-' 3

# Execute the real workflow lifecycle shell with fake commands, not an app/server.
python3 - "$root/.github/workflows/ci.yml" "$work" <<'PY'
from pathlib import Path
import subprocess, sys
lines = Path(sys.argv[1]).read_text().splitlines()
for name, output in [("Start the staging app", "start"), ("Run the smoke suite", "smoke"), ("Stop the staging app", "stop")]:
    marker = f"      - name: {name}"
    if marker not in lines:
        raise SystemExit(f"FAIL: missing separately managed workflow step: {name}")
    begin = lines.index(marker)
    end = next((i for i in range(begin + 1, len(lines)) if lines[i].startswith("      - ")), len(lines))
    run = lines.index("        run: |", begin, end)
    script = Path(sys.argv[2]) / f"{output}.sh"
    script.write_text("\n".join(line[10:] for line in lines[run + 1:end] if not line.strip() or line.startswith("          ")) + "\n")
    subprocess.run(["bash", "-n", str(script)], check=True)
PY
cat > "$work/bin/pnpm" <<'PNPM'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$*" == '--filter @bershama/web exec playwright test '* ]]; then
  echo 'fake-auth-token-must-stay-private'
  exit 7
fi
[ "$*" = '--filter @bershama/web dev --hostname 127.0.0.1' ]
[ "$NEXT_PUBLIC_SUPABASE_URL" = https://hhtxotmbtviwapraesuc.supabase.co ]
[ "$NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY" = fake-publishable-key ]
[ "$SUPABASE_SECRET_KEY" = fake-staging-key ]
touch "$CASE_DIR/app-bound"
PNPM
printf '#!/usr/bin/env bash\nexec "$@"\n' > "$work/bin/setsid"
chmod +x "$work/bin/pnpm" "$work/bin/setsid"
kill() {
  if [ "$1" = -0 ]; then [ ! -f "$CASE_DIR/stopped" ]; return; fi
  printf '%s\n' "$*" >> "$CASE_DIR/signals"
  touch "$CASE_DIR/stopped"
}
export -f kill
export CASE_DIR="$work/lifecycle" SCENARIO=lifecycle RUNNER_TEMP="$work/lifecycle"
export STAGING_SUPABASE_URL="$approved" STAGING_SUPABASE_PUBLISHABLE_KEY=fake-publishable-key
export STAGING_SUPABASE_SERVICE_ROLE_KEY=fake-staging-key E2E_BASE_URL=http://127.0.0.1:3000
mkdir "$CASE_DIR"
: > "$CASE_DIR/calls"
PATH="$work/bin:$PATH" bash "$work/start.sh" > "$CASE_DIR/start-output" 2>&1
pid="$(cat "$RUNNER_TEMP/e2e-server.pid")"
status=0
PATH="$work/bin:$PATH" bash "$work/smoke.sh" > "$CASE_DIR/smoke-output" 2>&1 || status=$?
test "$status" -eq 7
if grep -q 'fake-auth-token-must-stay-private' "$CASE_DIR/smoke-output"; then
  echo 'FAIL: raw browser output exposed in console'
  exit 1
fi
PATH="$work/bin:$PATH" bash "$work/stop.sh"
grep -q -- "-TERM -- -$pid" "$CASE_DIR/signals"
test ! -e "$RUNNER_TEMP/e2e-server.pid"
test ! -e "$RUNNER_TEMP/e2e-server.log"
test ! -e "$RUNNER_TEMP/e2e-smoke.log"
grep -q '^GET http://127.0.0.1:3000/en/login$' "$CASE_DIR/calls"
if [ "$failures" -ne 0 ]; then
  echo "$failures fixture safety assertions failed"
  exit 1
fi
echo 'PASS: fixture guards/cleanup and isolated staging app start/readiness/stop'
