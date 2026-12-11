#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

# DEP-01/DEP-02 target-host evidence collector.
# This script is intentionally read-only except for creating --evidence-dir and
# writing evidence files. It must run on the approved target host as root.
# It records metadata, hashes, and bounded command output only; it never records
# private keys, credentials, authenticated payloads, or replay-journal contents.

usage() {
  cat >&2 <<'EOF'
Usage: collect_dep01_dep02_target_evidence.sh --evidence-dir DIR

Collect DEP-01 production-unit/path evidence and DEP-02 numeric identity,
peer-group, and service-manager evidence. Run as root on the approved target
host during an authorized maintenance window. The evidence directory must be
an absolute path on a restricted local filesystem.
EOF
  exit 2
}

EVIDENCE_DIR=''
while (($#)); do
  case "$1" in
    --evidence-dir)
      (($# >= 2)) || usage
      EVIDENCE_DIR=$2
      shift 2
      ;;
    *) usage ;;
  esac
done

[[ -n "$EVIDENCE_DIR" ]] || usage
[[ $EUID -eq 0 ]] || { echo 'FAIL: run as root on the approved target host' >&2; exit 1; }
[[ "$EVIDENCE_DIR" = /* ]] || { echo 'FAIL: evidence directory must be absolute' >&2; exit 1; }

# Evidence is deliberately one-shot. Reusing an existing directory would
# permit stale files or pre-existing symlinks to influence root-owned output.
EVIDENCE_DIR=${EVIDENCE_DIR%/}
[[ -n "$EVIDENCE_DIR" && "$EVIDENCE_DIR" != "/" ]] || {
  echo 'FAIL: evidence directory must be a new non-root directory' >&2
  exit 1
}
EVIDENCE_PARENT=$(dirname -- "$EVIDENCE_DIR")
EVIDENCE_PARENT_REAL=$(realpath -e -- "$EVIDENCE_PARENT") || {
  echo 'FAIL: evidence directory parent does not exist' >&2
  exit 1
}
[[ "$EVIDENCE_PARENT_REAL" == "$EVIDENCE_PARENT" ]] || {
  echo 'FAIL: evidence directory parent contains a symlink' >&2
  exit 1
}
read -r PARENT_OWNER PARENT_GROUP PARENT_MODE < <(stat -c '%u %g %a' -- "$EVIDENCE_PARENT_REAL")
[[ "$PARENT_OWNER" == 0 && "$PARENT_GROUP" == 0 ]] || {
  echo 'FAIL: evidence directory parent must be root-owned' >&2
  exit 1
}
if (( 8#$PARENT_MODE & 077 )); then
  echo 'FAIL: evidence directory parent is group/world writable' >&2
  exit 1
fi
if [[ -e "$EVIDENCE_DIR" || -L "$EVIDENCE_DIR" ]]; then
  echo 'FAIL: evidence directory already exists; use a new restricted path' >&2
  exit 1
fi
mkdir -- "$EVIDENCE_DIR" || {
  echo 'FAIL: could not atomically create evidence directory' >&2
  exit 1
}
chown root:root -- "$EVIDENCE_DIR"
chmod 0700 -- "$EVIDENCE_DIR"
[[ -d "$EVIDENCE_DIR" && ! -L "$EVIDENCE_DIR" ]] || {
  echo 'FAIL: evidence directory postcondition failed' >&2
  exit 1
}

FAILURES=0

# This pattern is used only to decide whether content may be persisted. Never
# write matching lines or values to the evidence bundle.
SECRET_PATTERN='(BEGIN[[:space:]]+[^[:space:]]*[[:space:]]+PRIVATE[[:space:]]+KEY|private[_-]?key|mnemonic|seed[[:space:]_-]*phrase|bearer[[:space:]]+token|rpc[_-]?password|password|api[_-]?key|secret|signer[_-]?handle)'

pass() { printf 'PASS %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*" >&2; FAILURES=$((FAILURES + 1)); }
record() {
  local name=$1
  shift
  if "$@" >"$EVIDENCE_DIR/$name" 2>&1; then
    pass "$name"
  else
    fail "$name command failed"
  fi
}
record_checked() {
  local name=$1
  shift
  local content
  if ! content=$("$@" 2>&1); then
    printf 'capture_status=FAILED\n' >"$EVIDENCE_DIR/$name"
    fail "$name command failed"
  elif grep -Eiq -- "$SECRET_PATTERN" <<<"$content"; then
    printf 'capture_status=REDACTED_SECRET_PATTERN\n' >"$EVIDENCE_DIR/$name"
    fail "secret-shaped content detected in $name"
  else
    printf '%s\n' "$content" >"$EVIDENCE_DIR/$name"
    pass "$name"
  fi
}
require_command() {
  command -v "$1" >/dev/null 2>&1 || { echo "FAIL: missing command: $1" >&2; exit 1; }
}

for command in id getent passwd systemctl systemd-analyze sha256sum stat readlink realpath find tar hostname date uname install grep sed awk cut tr; do
  require_command "$command"
done

cat >"$EVIDENCE_DIR/collector-metadata.txt" <<EOF
collector=collect_dep01_dep02_target_evidence.sh
collector_version=1
captured_at_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)
host=$(hostname --fqdn 2>/dev/null || hostname)
kernel=$(uname -r)
systemd=$(systemd --version | head -n1)
EOF

# DEP-02: numeric service identities and exclusive IPC group inventory.
record id-wall3t-core id wall3t-core
record id-wall3t-orchestrator id wall3t-orchestrator
record passwd-identities getent passwd wall3t-core wall3t-orchestrator
record group-wall3t-ipc getent group wall3t-ipc
record passwd-status-core passwd --status wall3t-core
record passwd-status-orchestrator passwd --status wall3t-orchestrator

CORE_UID=$(id -u wall3t-core) || { fail 'wall3t-core UID unavailable'; CORE_UID='UNAVAILABLE'; }
CORE_GID=$(id -g wall3t-core) || { fail 'wall3t-core GID unavailable'; CORE_GID='UNAVAILABLE'; }
ORCHESTRATOR_UID=$(id -u wall3t-orchestrator) || { fail 'wall3t-orchestrator UID unavailable'; ORCHESTRATOR_UID='UNAVAILABLE'; }
ORCHESTRATOR_GID=$(id -g wall3t-orchestrator) || { fail 'wall3t-orchestrator GID unavailable'; ORCHESTRATOR_GID='UNAVAILABLE'; }
IPC_GID=$(getent group wall3t-ipc | cut -d: -f3) || { fail 'wall3t-ipc GID unavailable'; IPC_GID='UNAVAILABLE'; }

if [[ $CORE_UID =~ ^[0-9]+$ && $CORE_GID =~ ^[0-9]+$ && $ORCHESTRATOR_UID =~ ^[0-9]+$ && $ORCHESTRATOR_GID =~ ^[0-9]+$ && $IPC_GID =~ ^[0-9]+$ ]]; then
  pass 'numeric identities are numeric'
else
  fail 'one or more identity values are not numeric'
fi

cat >"$EVIDENCE_DIR/numeric-identities.env" <<EOF
CORE_UID=$CORE_UID
CORE_GID=$CORE_GID
ORCHESTRATOR_UID=$ORCHESTRATOR_UID
ORCHESTRATOR_GID=$ORCHESTRATOR_GID
IPC_GID=$IPC_GID
EOF
printf 'production:%s:%s\n' "$ORCHESTRATOR_UID" "$IPC_GID" >"$EVIDENCE_DIR/expected-production-profile.txt"

# Record group membership as a review input. Do not infer approval from names.
if [[ $IPC_GID =~ ^[0-9]+$ ]]; then
  getent group wall3t-ipc >"$EVIDENCE_DIR/ipc-group-membership.txt" || fail 'IPC group membership unavailable'
  members=$(getent group wall3t-ipc | cut -d: -f4)
  printf 'members=%s\n' "$members" >>"$EVIDENCE_DIR/ipc-group-membership.txt"
else
  fail 'cannot record IPC group membership without numeric GID'
fi

# DEP-01: capture the exact units systemd resolves on the target host.
UNIT_CAPTURE_FAILURES=0
capture_unit() {
  local name=$1
  local unit=$2
  local content
  if ! content=$(systemctl cat "$unit" 2>&1); then
    printf 'capture_status=FAILED\nunit=%s\n' "$unit" >"$EVIDENCE_DIR/$name"
    fail "$name command failed"
    UNIT_CAPTURE_FAILURES=$((UNIT_CAPTURE_FAILURES + 1))
  elif grep -Eiq -- "$SECRET_PATTERN" <<<"$content"; then
    printf 'capture_status=REDACTED_SECRET_PATTERN\nunit=%s\n' "$unit" >"$EVIDENCE_DIR/$name"
    fail "secret-shaped content detected in rendered unit: $unit"
    UNIT_CAPTURE_FAILURES=$((UNIT_CAPTURE_FAILURES + 1))
  else
    printf '%s\n' "$content" >"$EVIDENCE_DIR/$name"
    pass "$name"
  fi
}
capture_unit rendered-wallet-core-socket wall3t-wallet-core.socket
capture_unit rendered-wallet-core-service wall3t-wallet-core.service
capture_unit rendered-orchestrator-service wall3t-orchestrator.service
record_checked systemd-unit-properties systemctl show \
  wall3t-wallet-core.socket wall3t-wallet-core.service wall3t-orchestrator.service \
  -p Id -p FragmentPath -p DropInPaths -p User -p Group -p SupplementaryGroups \
  -p ExecStart -p EnvironmentFiles -p Listen -p SocketUser -p SocketGroup -p SocketMode
record_checked systemd-analyze-verify systemd-analyze verify \
  wall3t-wallet-core.socket wall3t-wallet-core.service wall3t-orchestrator.service

if (( UNIT_CAPTURE_FAILURES != 0 )); then
  fail 'placeholder validation skipped because rendered unit capture was incomplete'
elif grep -RInE '<[^>]+>|__+|REPLACE|CHANGE_ME|/path/to|example\.com|\{\{[^}]+\}\}' \
  "$EVIDENCE_DIR/rendered-wallet-core-socket" \
  "$EVIDENCE_DIR/rendered-wallet-core-service" \
  "$EVIDENCE_DIR/rendered-orchestrator-service"; then
  fail 'unresolved deployment placeholder found in rendered units'
else
  pass 'rendered units contain no known placeholders'
fi

# Exact installed artifacts bound by the release manifest template.
ARTIFACTS=(
  /usr/lib/wall3t/wallet_core_socket
  /etc/systemd/system/wall3t-wallet-core.socket
  /etc/systemd/system/wall3t-wallet-core.service
  /etc/systemd/system/wall3t-orchestrator.service
  /usr/lib/wall3t/wallet-core-readiness
  /etc/tmpfiles.d/wall3t.conf
  /etc/wall3t/wallet-core.env
  /etc/wall3t/orchestrator.env
)

: >"$EVIDENCE_DIR/installed-artifact-hashes.txt"
: >"$EVIDENCE_DIR/installed-artifact-metadata.txt"
for path in "${ARTIFACTS[@]}"; do
  if [[ -f "$path" ]]; then
    sha256sum "$path" >>"$EVIDENCE_DIR/installed-artifact-hashes.txt" || fail "hash failed: $path"
    stat -c '%F %U:%G %a %A %n' "$path" >>"$EVIDENCE_DIR/installed-artifact-metadata.txt" || fail "metadata failed: $path"
    if [[ -L "$path" ]]; then fail "artifact is a symlink: $path"; fi
  else
    fail "required artifact missing: $path"
  fi
done

ORCHESTRATOR_TREE=/opt/wall3t/orchestrator
if [[ -d "$ORCHESTRATOR_TREE" && ! -L "$ORCHESTRATOR_TREE" ]]; then
  tar --sort=name --mtime='UTC 1970-01-01' --owner=0 --group=0 --numeric-owner \
    -C /opt/wall3t -cf - orchestrator | sha256sum >"$EVIDENCE_DIR/orchestrator-tree.sha256" \
    || fail 'orchestrator tree hash failed'
  stat -c '%F %U:%G %a %A %n' "$ORCHESTRATOR_TREE" >>"$EVIDENCE_DIR/installed-artifact-metadata.txt"
else
  fail 'orchestrator release tree missing or is a symlink'
fi

# Capture only public configuration metadata and reject obvious secret-shaped content.
for config in /etc/wall3t/wallet-core.env /etc/wall3t/orchestrator.env; do
  if [[ -f "$config" ]]; then
    scan_result="$EVIDENCE_DIR/$(basename "$config").secret-scan"
    if grep -Eiq -- "$SECRET_PATTERN" "$config"; then
      printf 'scan_status=FAIL\nsource=%s\nreason=secret-shaped-pattern\n' "$config" >"$scan_result"
      fail "secret-shaped content detected in $config"
    else
      printf 'scan_status=PASS\nsource=%s\n' "$config" >"$scan_result"
      pass "no obvious secret-shaped content in $config"
    fi
  fi
done

printf 'failures=%s\n' "$FAILURES" >"$EVIDENCE_DIR/collector-result.txt"
if (( FAILURES != 0 )); then
  echo 'DEP-01/DEP-02 evidence collection: FAIL' >&2
  exit 1
fi
echo 'DEP-01/DEP-02 evidence collection: PASS'
