#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

usage() {
  cat >&2 <<'EOF'
Usage: collect_dep06_target_evidence.sh --evidence-dir DIR [--run-harnesses]

Run as root on the approved production target host during a maintenance window.
The script is read-only except for creating the evidence directory and writing
its evidence files. It never prints environment values, authenticated payloads,
private keys, signatures, or replay-journal contents.
EOF
  exit 2
}

EVIDENCE_DIR=''
RUN_HARNESSES=0
while (($#)); do
  case "$1" in
    --evidence-dir) (($# >= 2)) || usage; EVIDENCE_DIR=$2; shift 2 ;;
    --run-harnesses) RUN_HARNESSES=1; shift ;;
    *) usage ;;
  esac
done
[[ -n "$EVIDENCE_DIR" ]] || usage
[[ $EUID -eq 0 ]] || { echo 'FAIL: run as root on the target host' >&2; exit 1; }
[[ "$EVIDENCE_DIR" = /* ]] || { echo 'FAIL: evidence directory must be absolute' >&2; exit 1; }

# Evidence is deliberately one-shot. Never reuse a directory or follow a
# symlink while creating root-owned evidence files.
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

exec > >(tee "$EVIDENCE_DIR/collector-output.txt") 2>&1

pass() { printf 'PASS %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*" >&2; FAILURES=$((FAILURES + 1)); }
SECRET_PATTERN='(BEGIN[[:space:]]+[^[:space:]]*[[:space:]]+PRIVATE[[:space:]]+KEY|private[_-]?key|mnemonic|seed[[:space:]_-]*phrase|bearer[[:space:]]+token|rpc[_-]?password|password|api[_-]?key|secret|signer[_-]?handle)'
record() {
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
  fi
}
FAILURES=0

printf 'DEP-06 target-host evidence collection\n'
printf 'host=%s\n' "$(hostname --fqdn 2>/dev/null || hostname)"
printf 'captured_at_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf 'kernel=%s\n' "$(uname -r)"

for command in bash cat chown chmod cut date findmnt getent grep hostname id lsns mkdir passwd ps readlink realpath sed ss stat systemctl systemd systemd-analyze tar tee uname; do
  command -v "$command" >/dev/null || { echo "FAIL missing command: $command" >&2; exit 1; }
done
pass 'required commands present'

record id-wall3t-core id wall3t-core
record id-wall3t-orchestrator id wall3t-orchestrator
record passwd-identities getent passwd wall3t-core wall3t-orchestrator
record group-wall3t-ipc getent group wall3t-ipc

CORE_UID=$(id -u wall3t-core) || fail 'wall3t-core UID unavailable'
ORCHESTRATOR_UID=$(id -u wall3t-orchestrator) || fail 'wall3t-orchestrator UID unavailable'
IPC_GID=$(getent group wall3t-ipc | cut -d: -f3) || fail 'wall3t-ipc GID unavailable'
printf 'CORE_UID=%s\nORCHESTRATOR_UID=%s\nIPC_GID=%s\n' \
  "$CORE_UID" "$ORCHESTRATOR_UID" "$IPC_GID" \
  > "$EVIDENCE_DIR/numeric-identities.env"
printf 'production:%s:%s\n' "$ORCHESTRATOR_UID" "$IPC_GID" \
  > "$EVIDENCE_DIR/expected-production-profile.txt"
pass 'numeric identity inventory collected'

record passwd-status-core passwd --status wall3t-core
record passwd-status-orchestrator passwd --status wall3t-orchestrator
record kernel uname -a
record proc-version cat /proc/version
record systemd-version systemd --version
record proc-mount findmnt --target /proc
record run-mount findmnt --target /run
record var-lib-mount findmnt --target /var/lib
record proc-stat stat -c '%F %U:%G %a %n' /proc /proc/self/status
record proc-self-status grep -E '^(Name|Pid|Uid|Gid|Groups|NSpid):' /proc/self/status

if [[ -r /proc/self/status ]]; then
  pass '/proc/self/status readable'
else
  fail '/proc/self/status not readable'
fi
if grep -q '^Groups:' /proc/self/status; then
  pass 'procfs Groups field present'
else
  fail 'procfs Groups field missing'
fi

CORE_PID=$(systemctl show -p MainPID --value wall3t-wallet-core.service) || CORE_PID=0
ORCH_PID=$(systemctl show -p MainPID --value wall3t-orchestrator.service) || ORCH_PID=0
printf 'CORE_PID=%s\nORCH_PID=%s\n' "$CORE_PID" "$ORCH_PID" > "$EVIDENCE_DIR/service-pids.txt"

for pair in core:"$CORE_PID" orchestrator:"$ORCH_PID"; do
  role=${pair%%:*}; pid=${pair#*:}
  if [[ "$pid" =~ ^[1-9][0-9]*$ ]] && [[ -r "/proc/$pid/status" ]]; then
    record "${role}-process" ps -o pid,ppid,uid,gid,args -p "$pid"
    record "${role}-proc-status" grep -E '^(Name|Pid|PPid|Uid|Gid|Groups|NSpid):' "/proc/$pid/status"
    record "${role}-namespaces" bash -c "for ns in user pid mnt net; do printf '%s ' \"\$ns\"; readlink /proc/$pid/ns/\"\$ns\"; done"
    record "${role}-lsns" lsns -p "$pid"
  else
    fail "${role} service MainPID unavailable"
  fi
done

record wallet-core-systemd-identity systemctl show wall3t-wallet-core.service \
  -p User -p Group -p SupplementaryGroups -p MainPID -p FragmentPath -p DropInPaths
record orchestrator-systemd-identity systemctl show wall3t-orchestrator.service \
  -p User -p Group -p SupplementaryGroups -p MainPID -p FragmentPath -p DropInPaths
record rendered-wallet-core-unit systemctl cat wall3t-wallet-core.service
record rendered-orchestrator-unit systemctl cat wall3t-orchestrator.service
record rendered-socket-unit systemctl cat wall3t-wallet-core.socket
record systemd-analyze-verify systemd-analyze verify \
  wall3t-wallet-core.socket wall3t-wallet-core.service wall3t-orchestrator.service

if grep -RInE '^capture_status=' \
  "$EVIDENCE_DIR/rendered-wallet-core-unit" \
  "$EVIDENCE_DIR/rendered-orchestrator-unit" \
  "$EVIDENCE_DIR/rendered-socket-unit"; then
  fail 'rendered unit capture incomplete; placeholder validation skipped'
elif grep -RInE '<[^>]+>|__+|REPLACE|CHANGE_ME|/path/to|example\.com|\{\{[^}]+\}\}' \
  "$EVIDENCE_DIR/rendered-wallet-core-unit" \
  "$EVIDENCE_DIR/rendered-orchestrator-unit" \
  "$EVIDENCE_DIR/rendered-socket-unit"; then
  fail 'unresolved deployment placeholder found in rendered units'
else
  pass 'rendered units contain no known placeholders'
fi

SOCKET=/run/wall3t/wallet-core/wallet-core.sock
if [[ -e "$SOCKET" ]]; then
  record socket-metadata stat -c '%F %U:%G %a %n' \
    /run/wall3t /run/wall3t/wallet-core "$SOCKET"
  record unix-sockets ss -xlpn
else
  fail 'production socket is absent while services are expected to be active'
fi

if (( RUN_HARNESSES )); then
  REPO_ROOT=${REPO_ROOT:-/opt/wall3t/release-source}
  [[ -x "$REPO_ROOT/tools/test_split_account_ipc.sh" ]] || fail 'split-account harness unavailable'
  [[ -x "$REPO_ROOT/tools/test_ipc_profiles.sh" ]] || fail 'IPC profile harness unavailable'
  if (( FAILURES == 0 )); then
    record split-account-harness "$REPO_ROOT/tools/test_split_account_ipc.sh" || true
    record ipc-profile-harness "$REPO_ROOT/tools/test_ipc_profiles.sh" || true
  fi
else
  printf '%s\n' 'SKIP harnesses; rerun with --run-harnesses from the approved clean checkout' \
    > "$EVIDENCE_DIR/harness-status.txt"
fi

printf 'failures=%s\n' "$FAILURES"
if (( FAILURES != 0 )); then
  echo 'DEP-06 evidence collection: FAIL' >&2
  exit 1
fi
echo 'DEP-06 evidence collection: PASS'
