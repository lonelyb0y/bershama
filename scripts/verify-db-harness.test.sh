#!/usr/bin/env bash
# ============================================================================
# verify-db-harness.test.sh — offline regression check for verify-db.sh.
#
# What this checks:
#   * scratch dirs are created under TMPDIR, and /tmp stays the default
#   * every prerequisite is validated before anything is created on disk
#   * both scratch dirs are removed on exit, even after a partial setup failure
#   * a TMPDIR too short for a PostgreSQL socket path fails early, with a reason
#
# The PostgreSQL tools are fakes: this validates the harness's filesystem
# behaviour only. It is NOT a database test and needs no PostgreSQL install.
#
# Usage: scripts/verify-db-harness.test.sh
# ============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/verify-db.sh"
REAL_MKTEMP="$(command -v mktemp)"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/verify-db-harness.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

FAILED=0
pass() { printf '  ok   %s\n' "$1"; }
fail() { printf '  FAIL %s\n' "$1"; FAILED=$((FAILED + 1)); }

expect() { # description, command...
  local description="$1"
  shift
  if "$@"; then pass "$description"; else fail "$description"; fi
}

# ── per-case sandbox ────────────────────────────────────────────────────────
CASE=""
TMPROOT=""
FAKEBIN=""
RUN_TMPDIR=""
RUN_PATH=""
OUT=""
STATUS=0

new_case() { # name
  CASE="$WORK/$1"
  TMPROOT="$CASE/tmp"
  FAKEBIN="$CASE/bin"
  RUN_TMPDIR="$TMPROOT"
  RUN_PATH="$FAKEBIN:$PATH"
  mkdir -p "$TMPROOT" "$FAKEBIN"
  export CASE
}

fake() { # name, exit code
  cat > "$FAKEBIN/$1" <<EOF
#!/bin/sh
exit $2
EOF
  chmod +x "$FAKEBIN/$1"
}

# A mktemp that sandboxes scratch creation: anything outside the test's TMPDIR
# is redirected into $CASE/shadow, so a buggy run never touches the real /tmp.
# Created paths are logged for the cleanup assertion.
sandbox_mktemp() {
  cat > "$FAKEBIN/mktemp" <<EOF
#!/bin/sh
template=""
for arg in "\$@"; do template="\$arg"; done
root="\${template%/*}"
name="\${template##*/}"
case "\$root" in
  "\$TMPDIR"*) target="\$root/\$name" ;;
  *) mkdir -p "$CASE/shadow"; target="$CASE/shadow/\$name" ;;
esac
created=\$("$REAL_MKTEMP" -d "\$target") || exit 1
printf '%s\n' "\$created" >> "$CASE/mktemp.log"
printf '%s\n' "\$created"
EOF
  chmod +x "$FAKEBIN/mktemp"
}

run_verify() {
  OUT="$(TMPDIR="$RUN_TMPDIR" PATH="$RUN_PATH" "$SCRIPT" 2>&1)"
  STATUS=$?
}

non_zero_status() { [ "$STATUS" -ne 0 ]; }
no_success_banner() { ! grep -q 'suites passed' <<<"$OUT"; }
dir_empty() { [ -z "$(ls -A "$1")" ]; }
output_has() { grep -q -- "$1" <<<"$OUT"; }
no_mktemp_calls() { [ ! -s "$CASE/mktemp.log" ]; }

# ── 1. scratch dirs follow TMPDIR, and paths with spaces survive ───────────
printf '==> scratch dirs follow TMPDIR\n'
new_case location
RUN_TMPDIR="$WORK/t dir" # the space proves the paths are quoted
mkdir -p "$RUN_TMPDIR"
cat > "$FAKEBIN/initdb" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
  if [ "$1" = "-D" ]; then printf '%s\n' "$2" >> "$CASE/initdb-data-dir"; fi
  shift
done
exit 1
EOF
chmod +x "$FAKEBIN/initdb"
fake pg_ctl 0
fake psql 0
sandbox_mktemp
run_verify
data_dir="$(head -1 "$CASE/initdb-data-dir" 2>/dev/null || true)"
case "$data_dir" in
  "$RUN_TMPDIR"/*) pass "the data dir is created under TMPDIR" ;;
  *) fail "the data dir is created under TMPDIR (got: ${data_dir:-none})" ;;
esac
expect "scratch is cleaned up after initdb fails" dir_empty "$RUN_TMPDIR"
expect "an initdb failure is not reported as success" non_zero_status
expect "no success banner on failure" no_success_banner

# ── 2. no TMPDIR keeps the original /tmp default ───────────────────────────
printf '==> no TMPDIR keeps the /tmp default\n'
new_case default-tmp
fake initdb 0
fake pg_ctl 0
fake psql 0
cat > "$FAKEBIN/mktemp" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$CASE/mktemp.log"
exit 1
EOF
chmod +x "$FAKEBIN/mktemp"
RUN_TMPDIR=""
run_verify
expect "the default scratch root is /tmp" \
  grep -q '/tmp/pf-verify-sock\.' "$CASE/mktemp.log"
expect "a mktemp failure is not reported as success" non_zero_status

# ── 3. prerequisites are validated before any scratch dir exists ───────────
printf '==> prerequisites are validated before scratch dirs\n'
new_case tool-order
MINBIN="$CASE/min-bin"
mkdir -p "$MINBIN"
# Simulate a machine with no PostgreSQL at all: no psql on PATH, and a fake
# `ls` so the fallback install dirs are not discovered either.
for tool in dirname sort rm mkdir env bash; do
  ln -s "$(command -v "$tool")" "$MINBIN/$tool"
done
cat > "$MINBIN/ls" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$MINBIN/ls"
for tool in initdb pg_ctl; do
  cat > "$MINBIN/$tool" <<'EOF'
#!/bin/sh
exit 0
EOF
  chmod +x "$MINBIN/$tool"
done
cat > "$MINBIN/mktemp" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$CASE/mktemp.log"
exec "$REAL_MKTEMP" "\$@"
EOF
chmod +x "$MINBIN/mktemp"
RUN_PATH="$MINBIN"
RUN_TMPDIR="$WORK/t" # short, so the socket-length check cannot be what fails
mkdir -p "$RUN_TMPDIR"
run_verify
expect "no scratch dir is created when psql is missing" no_mktemp_calls
expect "the missing tool is named" output_has "psql not found"

# ── 4. an invalid TMPDIR is diagnosed before setup ─────────────────────────
printf '==> an invalid TMPDIR is diagnosed\n'
new_case bad-tmpdir
fake initdb 1
fake pg_ctl 0
fake psql 0
sandbox_mktemp
RUN_TMPDIR="$CASE/does-not-exist"
run_verify
expect "TMPDIR is named in the error" output_has "TMPDIR"
expect "nothing is created for an invalid TMPDIR" no_mktemp_calls
expect "an invalid TMPDIR is not reported as success" non_zero_status

# ── 5. a failure between the two scratch dirs leaves nothing behind ───────
printf '==> a partial setup failure leaves nothing behind\n'
new_case partial
fake initdb 0
fake pg_ctl 0
fake psql 0
cat > "$FAKEBIN/mktemp" <<EOF
#!/bin/sh
count=0
[ -f "$CASE/count" ] && count=\$(cat "$CASE/count")
count=\$((count + 1))
printf '%s\n' "\$count" > "$CASE/count"
[ "\$count" -eq 1 ] || exit 1
created=\$("$REAL_MKTEMP" "\$@") || exit 1
printf '%s\n' "\$created" >> "$CASE/created.log"
printf '%s\n' "\$created"
EOF
chmod +x "$FAKEBIN/mktemp"
run_verify
leaked=""
if [ -f "$CASE/created.log" ]; then
  while IFS= read -r dir; do
    [ -e "$dir" ] && leaked="$dir"
  done < "$CASE/created.log"
fi
expect "the first scratch dir is removed when the second cannot be created" \
  test -z "$leaked"
expect "a partial setup failure is not reported as success" non_zero_status

# ── 6. a TMPDIR too long for a PostgreSQL socket fails early ──────────────
printf '==> an over-long socket path fails early\n'
new_case long-socket
LONG_TMP="$CASE/$(printf 'x%.0s' {1..120})"
mkdir -p "$LONG_TMP"
fake initdb 0
fake pg_ctl 0
fake psql 0
sandbox_mktemp
RUN_TMPDIR="$LONG_TMP"
run_verify
expect "the socket path limit is explained" output_has "socket path"
expect "nothing is created for an over-long socket path" no_mktemp_calls

echo
if [ "$FAILED" -eq 0 ]; then
  echo "All harness checks passed."
  exit 0
fi
echo "$FAILED harness check(s) failed." >&2
exit 1
