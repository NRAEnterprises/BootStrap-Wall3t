#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
collector="$repo_root/tools/collect_dep01_dep02_target_evidence.sh"
[[ -x "$collector" ]] || { echo "collector is not executable: $collector" >&2; exit 1; }

if (( EUID == 0 )); then
  ROOT_CMD=()
elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
  ROOT_CMD=(sudo -n)
else
  echo 'This harness requires root or passwordless sudo to exercise root-only checks.' >&2
  exit 1
fi

root_exec() {
  "${ROOT_CMD[@]}" "$@"
}

workspace="$(root_exec mktemp -d /tmp/wall3t-dep01-evidence-test.XXXXXX)"
cleanup() {
  root_exec rm -rf -- "$workspace" 2>/dev/null || true
}
trap cleanup EXIT

root_exec chown root:root -- "$workspace"
root_exec chmod 0700 -- "$workspace"

pass() {
  printf 'PASS %s\n' "$*"
}
fail() {
  printf 'FAIL %s\n' "$*" >&2
  exit 1
}

expect_rejection() {
  local name=$1
  local evidence_dir=$2
  local expected=$3
  local output status

  set +e
  output=$(root_exec "$collector" --evidence-dir "$evidence_dir" 2>&1)
  status=$?
  set -e

  (( status != 0 )) || fail "$name was accepted unexpectedly"
  grep -Fq -- "$expected" <<<"$output" || {
    printf '%s\n' "$output" >&2
    fail "$name rejected for an unexpected reason"
  }
  pass "$name"
}

# Existing directories must never be reused.
existing="$workspace/existing"
root_exec mkdir -- "$existing"
root_exec touch -- "$existing/marker"
expect_rejection \
  'existing evidence directory' \
  "$existing" \
  'evidence directory already exists'
root_exec test -f "$existing/marker" || fail 'existing directory marker was altered'

# The final evidence path may not be a symlink, even when its target is safe.
symlink_target="$workspace/symlink-target"
symlink_path="$workspace/evidence-link"
root_exec mkdir -- "$symlink_target"
root_exec ln -s -- "$symlink_target" "$symlink_path"
expect_rejection \
  'symlinked evidence directory' \
  "$symlink_path" \
  'evidence directory already exists'
root_exec test -L "$symlink_path" || fail 'evidence symlink was altered'
root_exec test -z "$(root_exec find "$symlink_target" -mindepth 1 -maxdepth 1 -print -quit)" || \
  fail 'symlink target was modified'

# A symlink in the parent path must be rejected before a child is created.
real_parent="$workspace/real-parent"
parent_link="$workspace/parent-link"
root_exec mkdir -- "$real_parent"
root_exec ln -s -- "$real_parent" "$parent_link"
expect_rejection \
  'symlinked evidence parent' \
  "$parent_link/evidence" \
  'evidence directory parent contains a symlink'
root_exec test ! -e "$real_parent/evidence" || fail 'child was created beneath symlinked parent'

# Group/world-writable parents are not acceptable for root-owned evidence.
open_parent="$workspace/open-parent"
root_exec mkdir -- "$open_parent"
root_exec chmod 0750 -- "$open_parent"
expect_rejection \
  'group-writable evidence parent' \
  "$open_parent/evidence" \
  'evidence directory parent is group/world writable'
root_exec test ! -e "$open_parent/evidence" || fail 'child was created beneath writable parent'

# A fresh root-owned private parent passes the directory preflight. The full
# collector is expected to fail later in this sandbox because it is not the
# approved production target host; this test only verifies directory creation.
private_parent="$workspace/private-parent"
accepted="$private_parent/fresh-evidence"
root_exec mkdir -- "$private_parent"
root_exec chmod 0700 -- "$private_parent"
set +e
root_exec "$collector" --evidence-dir "$accepted" >/dev/null 2>&1
status=$?
set -e
(( status != 0 )) || fail 'sandbox collector unexpectedly completed target-host collection'
root_exec test -d "$accepted" || fail 'fresh evidence directory was not created'
root_exec test ! -L "$accepted" || fail 'fresh evidence directory is a symlink'
metadata="$(root_exec stat -c '%u %g %a' -- "$accepted")"
[[ "$metadata" == '0 0 700' ]] || fail "fresh evidence directory metadata was '$metadata'"
pass 'fresh root-owned mode-0700 evidence directory'

printf 'DEP-01/DEP-02 evidence directory rejection harness: PASS\n'
