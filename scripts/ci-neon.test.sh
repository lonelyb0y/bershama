#!/usr/bin/env bash
# Isolated contract tests: curl is replaced before ci-neon.sh runs.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export TMPDIR="${TMPDIR:-$HOME/second-brain/scratch}"
work="$(mktemp -d "$TMPDIR/ci-neon-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
cat > "$work/bin/curl" <<'CURL'
#!/usr/bin/env bash
set -euo pipefail
method=GET data='' url='' write_out='' output=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -H) shift 2 ;;
    -d) data="$2"; shift 2 ;;
    -o) output="$2"; shift 2 ;;
    -w) write_out="$2"; shift 2 ;;
    --retry|--retry-delay) shift 2 ;;
    --max-time) shift 2 ;;
    -fsS|-sS) shift ;;
    http://*|https://*) url="$1"; shift ;;
    *) shift ;;
  esac
done
printf '%s %s\n' "$method" "$url" >> "$CASE_DIR/calls"

respond() {
  if [ -n "$write_out" ]; then printf '%s' "$1"; else printf '%s' "$2"; fi
}

case "$method $url" in
  'GET '*/branches\?limit=100)
    [ "$SCENARIO" != list-failure ] || exit 22
    printf '{"branches":[{"id":"br-dev","name":"dev","default":false},{"id":"br-prod","name":"production","default":true}]}' ;;
  'POST '*/branches)
    [ "$SCENARIO" != create-failure ] || exit 22
    printf '%s' "$data" | python3 -c '
import json, sys
body = json.load(sys.stdin)
assert body["branch"]["parent_id"] == "br-dev", body
assert body["branch"]["name"].startswith("ci-"), body
assert body["endpoints"] == [{"type": "read_write"}], body
'
    printf '{"branch":{"id":"br-ci","name":"ci-test"},"databases":[{"name":"neondb","owner_name":"neondb_owner"}],"connection_uris":[]}' ;;
  'GET '*/connection_uri\?*)
    [ "$SCENARIO" != uri-failure ] || exit 22
    case "$url" in
      *pooled=true*) respond 200 '{"uri":"postgresql://owner:secret-password@ep-123-pooler.eu-central-1.aws.neon.tech/neondb"}' ;;
      *pooled=false*) respond 200 '{"uri":"postgresql://owner:secret-password@ep-123.eu-central-1.aws.neon.tech/neondb"}' ;;
      *) echo "unexpected connection_uri request: $url" >&2; exit 90 ;;
    esac ;;
  'GET '*/branches/br-ci)
    if [ -f "$CASE_DIR/deleted" ]; then respond 404 ''; else respond 200 '{"branch":{"id":"br-ci","name":"'"${BRANCH_NAME:-ci-test}"'"}}'; fi ;;
  'DELETE '*/branches/br-ci)
    touch "$CASE_DIR/deleted" ;;
  *) echo "unexpected fake request: $method $url" >&2; exit 90 ;;
esac
CURL
chmod +x "$work/bin/curl"

failures=0
fail() { echo "FAIL: $*"; failures=$((failures + 1)); }

run_case() {
  local scenario="$1" action="$2" expected="$3" status=0
  export CASE_DIR="$work/$scenario" SCENARIO="$scenario"
  mkdir -p "$CASE_DIR"
  : > "$CASE_DIR/calls"
  : > "$CASE_DIR/env"
  GITHUB_ENV="$CASE_DIR/env" PATH="$work/bin:$PATH" \
    NEON_API_KEY=fake-key NEON_PROJECT_ID=fake-project \
    NEON_BRANCH_ID="${CASE_BRANCH_ID:-}" BRANCH_NAME="${CASE_BRANCH_NAME:-ci-test}" \
    NEON_PARENT_BRANCH="${CASE_PARENT:-dev}" GITHUB_RUN_ID=42 GITHUB_RUN_ATTEMPT=1 \
    bash "$root/scripts/ci-neon.sh" "$action" > "$CASE_DIR/output" 2>&1 || status=$?
  if { [ "$expected" = success ] && [ "$status" -ne 0 ]; } ||
     { [ "$expected" = failure ] && [ "$status" -eq 0 ]; }; then
    fail "$scenario exit status $status (expected $expected)"
  fi
}

calls() { grep -c "$1" "$CASE_DIR/calls" || true; }

# A reserved parent is refused before any network call.
CASE_PARENT=production run_case parent-production create failure
[ "$(calls .)" -eq 0 ] || fail 'parent-production made a network call'

CASE_PARENT=staging run_case parent-staging create failure
[ "$(calls .)" -eq 0 ] || fail 'parent-staging made a network call'

# A default branch is refused even under another name.
CASE_PARENT=main run_case parent-main create failure
[ "$(calls .)" -eq 0 ] || fail 'parent-main made a network call'

CASE_PARENT=missing run_case parent-missing create failure
[ "$(calls '^POST ')" -eq 0 ] || fail 'parent-missing created a branch'

run_case list-failure create failure
run_case create-failure create failure
run_case uri-failure create failure

CASE_PARENT=dev run_case create-ok create success
[ "$(calls '^POST ')" -eq 1 ] || fail 'create-ok did not create exactly one branch'
grep -q '^NEON_BRANCH_ID=br-ci$' "$CASE_DIR/env" || fail 'create-ok did not export the branch id'
grep -q '^DIRECT_URL=postgresql://owner:secret-password@ep-123.eu-central-1.aws.neon.tech/neondb$' "$CASE_DIR/env" \
  || fail 'create-ok did not export the direct URL'
grep -q '^DATABASE_URL=postgresql://owner:secret-password@ep-123-pooler.eu-central-1.aws.neon.tech/neondb$' "$CASE_DIR/env" \
  || fail 'create-ok did not derive the pooled URL'
# The only lines allowed to carry the URI are the add-mask commands themselves.
if grep 'secret-password' "$CASE_DIR/output" | grep -qv '^::add-mask::'; then
  fail 'create-ok printed the connection string outside a mask command'
fi
[ "$(grep -c '^::add-mask::' "$CASE_DIR/output")" -eq 2 ] || fail 'create-ok did not mask both connection strings'

# Delete: nothing to do without a branch id.
unset CASE_BRANCH_ID || true
run_case delete-noop delete success
[ "$(calls .)" -eq 0 ] || fail 'delete-noop made a network call'

# Delete: an already-gone branch is success.
CASE_BRANCH_ID=br-ci run_case delete-ok delete success
[ "$(calls '^DELETE ')" -eq 1 ] || fail 'delete-ok did not delete the branch'

# Delete: a production branch name is refused even with a valid id.
CASE_BRANCH_ID=br-ci CASE_BRANCH_NAME=production run_case delete-production delete failure
[ "$(calls '^DELETE ')" -eq 0 ] || fail 'delete-production deleted a production branch'

# Every shell block in the workflow must at least parse.
python3 - "$root/.github/workflows/ci.yml" "$work" <<'PY'
import subprocess, sys
from pathlib import Path

lines = Path(sys.argv[1]).read_text().splitlines()
work = Path(sys.argv[2])
blocks, i = [], 0
while i < len(lines):
    line = lines[i]
    if line.lstrip().startswith('run: |'):
        indent = len(line) - len(line.lstrip())
        body = []
        i += 1
        while i < len(lines) and (not lines[i].strip() or len(lines[i]) - len(lines[i].lstrip()) > indent):
            body.append(lines[i][indent + 2:] if len(lines[i]) > indent + 2 else '')
            i += 1
        blocks.append('\n'.join(body))
    else:
        i += 1
for number, block in enumerate(blocks):
    script = work / f'run-block-{number}.sh'
    script.write_text(block + '\n')
    subprocess.run(['bash', '-n', str(script)], check=True)
print(f'PASS: {len(blocks)} workflow shell blocks parse')
PY

if [ "$failures" -ne 0 ]; then
  echo "$failures ci-neon assertions failed"
  exit 1
fi
echo 'PASS: branch creation guards, pooled URL derivation, secret masking and delete safety'
