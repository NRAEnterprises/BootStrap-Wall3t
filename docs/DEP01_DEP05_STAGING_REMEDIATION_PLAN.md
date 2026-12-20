# DEP-01 through DEP-05 Staging Remediation Plan

**Status:** Execution plan; not release authorization  
**Scope:** Approved production-shaped staging host  
**Repository:** `NRAEnterprises/BootStrap-Wall3t`  
**Current merged main:** `dabb024`  
**Required approvers:** wallet-core owner, operations owner, independent security reviewer, administrator

This plan turns the open DEP-01 through DEP-05 findings into an evidence-driven staging sequence. It must be executed only on the approved staging asset, during an authorized maintenance window, with no live-chain broadcasts, private keys, seed phrases, production credentials, key rotation, or financial-strategy activation.

A successful disposable sandbox run is supplementary implementation evidence. It does not close any target-host gate.

## 1. Closure map

| Finding | Closure evidence | Blocking owner |
|---|---|---|
| DEP-01 installation correctness | Immutable commit, signed manifest, rendered units, `systemd-analyze verify`, exact installed hashes, path/placeholder/ownership review | Operations owner |
| DEP-02 numeric peer authorization | Numeric IDs, exclusive IPC membership, locked service accounts, rendered `User`/`Group`/`SupplementaryGroups`, peer-authorization tests, drift controls | Operations + wallet-core owners |
| DEP-03 replay durability and rollback | Accepted fixture, pre/post journal hashes, atomic snapshot/restore evidence, failed-candidate drill, restored replay denial, unchanged health hash | Rollback commander + wallet-core owner |
| DEP-04 installed Elixir lifecycle | Actual release launcher, external Rust lifecycle, authenticated health before Elixir readiness, failure propagation, no second Rust process | Operations + wallet-core owners |
| DEP-05 independent assurance | Independent review of source, build, manifest, host evidence, controls, faults, rollback, logs, and residual risk; signed verdict | Independent security reviewer |

No finding is closed by a command exit code alone. Evidence must be bound to the host asset, maintenance window, immutable commit, signed manifest, operator, and reviewer.

## 2. Authority and preflight gates

Before changing or starting services, record in the change ticket:

- Staging asset ID, hostname, OS image, kernel, systemd, Rust, Elixir, OTP, and package versions.
- Approved `main` commit and release ID.
- Previous approved release and candidate release identifiers.
- Operator, rollback commander, observer, wallet-core owner, operations owner, and independent reviewer.
- Maintenance window and evidence retention location.
- Confirmation that the host cannot broadcast transactions or access production credentials.

Abort before collection if the host cannot be independently matched to the staging inventory, UTC time is not synchronized, the checkout is dirty, the collector hash is not pre-approved, the evidence directory is reused, or any prerequisite artifact is missing.

## 3. DEP-01 and DEP-02 remediation sequence

### 3.1 Verify the approved checkout and collector

Run from the administrator-approved immutable checkout; do not edit files on the staging host:

```sh
set -eu
cd /opt/wall3t/release-source
sha256sum tools/collect_dep01_dep02_target_evidence.sh
bash -n tools/collect_dep01_dep02_target_evidence.sh
git status --porcelain=v1
git rev-parse HEAD
git diff --exit-code
```

The recorded commit and collector SHA-256 must match the signed release record. A non-empty status, any diff, or an unexpected collector hash is a release finding.

### 3.2 Verify identities and filesystem prerequisites

Record identities numerically without relying on names alone:

```sh
id wall3t-core
id wall3t-orchestrator
getent group wall3t-ipc
passwd --status wall3t-core
passwd --status wall3t-orchestrator

CORE_UID="$(id -u wall3t-core)"
CORE_GID="$(id -g wall3t-core)"
ORCHESTRATOR_UID="$(id -u wall3t-orchestrator)"
ORCHESTRATOR_GID="$(id -g wall3t-orchestrator)"
IPC_GID="$(getent group wall3t-ipc | cut -d: -f3)"
printf 'CORE_UID=%s\nCORE_GID=%s\nORCHESTRATOR_UID=%s\nORCHESTRATOR_GID=%s\nIPC_GID=%s\n' \
  "$CORE_UID" "$CORE_GID" "$ORCHESTRATOR_UID" "$ORCHESTRATOR_GID" "$IPC_GID"
printf 'production:%s:%s\n' "$ORCHESTRATOR_UID" "$IPC_GID"
```

`wall3t-core` and `wall3t-orchestrator` must be non-root, non-login, locked service identities. `wall3t-ipc` must contain only approved members. Any numeric drift or unexpected member blocks DEP-02.

Verify the manifest-bound paths without printing environment contents:

```sh
for path in \
  /usr/lib/wall3t/wallet_core_socket \
  /usr/lib/wall3t/wallet-core-readiness \
  /etc/systemd/system/wall3t-wallet-core.socket \
  /etc/systemd/system/wall3t-wallet-core.service \
  /etc/systemd/system/wall3t-orchestrator.service \
  /etc/tmpfiles.d/wall3t.conf \
  /etc/wall3t/wallet-core.env \
  /etc/wall3t/orchestrator.env \
  /opt/wall3t/orchestrator; do
  test -e "$path" || { echo "FAIL missing prerequisite: $path"; exit 1; }
  test ! -L "$path" || { echo "FAIL symlinked prerequisite: $path"; exit 1; }
done

stat -c '%F %U:%G %a %A %n' \
  /run/wall3t /run/wall3t/wallet-core \
  /var/lib/wall3t/wallet-core \
  /etc/wall3t/wallet-core.env /etc/wall3t/orchestrator.env
```

The expected production layout is `/run/wall3t` `root:wall3t-ipc` `0750`, `/run/wall3t/wallet-core` `root:wall3t-ipc` `2750`, replay state outside the socket directory and restricted to `wall3t-core`, and root-owned environment files with mode `0640`. Do not dump their contents into evidence.

### 3.3 Prepare and validate the restricted evidence directory

Use a new local root-owned directory outside the checkout:

```sh
export RELEASE_ID='{{release-id}}'
export EVIDENCE_DIR="/root/wall3t-release-evidence/$RELEASE_ID/dep01-dep02"
test ! -e "$EVIDENCE_DIR" || { echo 'FAIL evidence directory already exists'; exit 1; }
install -d -o root -g root -m 0700 "$EVIDENCE_DIR"
test "$(realpath -e "$EVIDENCE_DIR")" = "$EVIDENCE_DIR"
findmnt --target "$EVIDENCE_DIR"
findmnt -no FSTYPE,OPTIONS,TARGET --target "$EVIDENCE_DIR"
df -Pk "$EVIDENCE_DIR"
df -Pi "$EVIDENCE_DIR"
stat -c '%F %U:%G %a %A %n' "$EVIDENCE_DIR"
timedatectl show -p NTPSynchronized -p TimeUSec
```

Reject network/shared filesystems, symlinked components, group/other writable paths, insufficient capacity, unsynchronized clocks, and unexpected pre-existing files.

### 3.4 Execute the corrected collector

Record service state before collection, then run exactly:

```sh
systemctl is-active wall3t-wallet-core.socket wall3t-wallet-core.service wall3t-orchestrator.service \
  > "$EVIDENCE_DIR/service-state-before-collection.txt" 2>&1 || true

/opt/wall3t/release-source/tools/collect_dep01_dep02_target_evidence.sh \
  --evidence-dir "$EVIDENCE_DIR"
```

The collector must exit zero. Its evidence inventory must include rendered units, numeric identity files, IPC membership, systemd properties and verification, installed hashes and metadata, orchestrator tree hash, collector result, and metadata. Review the bounded output for secrets before handoff.

The corrected collector behavior from PR #3 is fail-closed: failed `systemctl cat` calls are counted as failures, and placeholder validation is skipped with an explicit failure rather than reporting a false `PASS`. A successful placeholder `PASS` is meaningful only after all three unit captures succeeded.

### 3.5 DEP-01 review gates

The operations owner compares every rendered `ExecStart`, `EnvironmentFile`, socket, readiness, replay-state, working-directory, and release path with the signed manifest. Confirm:

- `systemd-analyze verify` passes.
- No placeholder or unresolved path remains.
- Installed artifacts are present, non-symlinked, and hash-match the manifest.
- Owners and modes match the manifest.
- The Elixir release tree hash is deterministic and recorded.
- The socket is systemd-created and the Rust process consumes inherited FD 3.

Any mismatch leaves DEP-01 open.

### 3.6 DEP-02 peer and drift gates

Capture and review:

```sh
systemctl show wall3t-wallet-core.service wall3t-orchestrator.service \
  -p User -p Group -p SupplementaryGroups -p ExecStart -p EnvironmentFiles \
  > "$EVIDENCE_DIR/service-identity-properties.txt"

systemctl status wall3t-wallet-core.socket wall3t-wallet-core.service wall3t-orchestrator.service \
  > "$EVIDENCE_DIR/service-status.txt" 2>&1 || true
```

Run the approved authorized-peer, wrong-UID, wrong-group, forged-envelope, and pre-decode rejection tests on the host. Confirm account/group changes require deployment approval and service restart, and that boot/deployment monitoring detects numeric or group drift. DEP-02 remains open until the host-specific peer evidence is independently reviewed.

## 4. DEP-03 target-host rollback drill

### 4.1 Required inputs

Before the maintenance window, populate and review:

```sh
export RELEASE_ID='{{release-id}}'
export EVIDENCE_DIR="/root/wall3t-release-evidence/$RELEASE_ID/dep03-replay"
export PREVIOUS_COMMIT='{{previous-approved-commit}}'
export CANDIDATE_COMMIT='{{candidate-commit}}'
export REPLAY_JOURNAL='{{absolute-path-from-rendered-production-config}}'
export SOCKET_PATH='/run/wall3t/wallet-core/wallet-core.sock'
export FIXTURE='/opt/wall3t/release-source/fixtures/bwau/evm_simulation_ticket_v1.json'
```

Do not guess `REPLAY_JOURNAL`; derive it from the rendered unit, signed manifest, and approved configuration. The fixture must be public, deterministic, and secret-free. Confirm the previous release, deliberately failing candidate, signed rollback artifacts, atomic snapshot method, and restoration source with the rollback commander.

### 4.2 Baseline capture

```sh
install -d -o root -g root -m 0700 "$EVIDENCE_DIR"
hostname --fqdn > "$EVIDENCE_DIR/host.txt"
uname -a > "$EVIDENCE_DIR/kernel.txt"
systemd --version > "$EVIDENCE_DIR/systemd-version.txt"
systemctl status wall3t-orchestrator.service wall3t-wallet-core.service wall3t-wallet-core.socket \
  > "$EVIDENCE_DIR/baseline-service-status.txt" 2>&1 || true
systemctl show wall3t-orchestrator.service wall3t-wallet-core.service wall3t-wallet-core.socket \
  > "$EVIDENCE_DIR/baseline-service-properties.txt"
systemctl cat wall3t-wallet-core.socket wall3t-wallet-core.service wall3t-orchestrator.service \
  > "$EVIDENCE_DIR/baseline-rendered-units.txt"
stat -c '%F %U:%G %a %A %s %d %i %Y %n' "$REPLAY_JOURNAL" \
  > "$EVIDENCE_DIR/journal-before.metadata"
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-before.sha256"
```

Abort if the journal is absent, unreadable, a symlink, incorrectly owned/mode-controlled, on an unapproved filesystem, or open by an unexpected process. Confirm only one wallet-core process exists and the socket path is systemd-controlled.

### 4.3 Consume and verify the public fixture

Start only through the approved dependency graph. The required logical order is:

```text
socket → wallet-core → authenticated health readiness → orchestrator
```

Submit the approved fixture through the authorized Elixir/orchestrator peer. Record only a bounded result such as `PASS: valid fixture accepted exactly once`; never write the envelope, signature, or journal contents to evidence.

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-accepted-request.sha256"
cp "$EVIDENCE_DIR/journal-after-accepted-request.sha256" \
   "$EVIDENCE_DIR/journal-at-upgrade.sha256"
```

Submit the identical fixture immediately again. It must return a bounded replay denial. A second acceptance, timeout, ambiguous response, or application decoding failure fails the drill.

### 4.4 Atomic journal snapshot

Stop admission and services in the reviewed order:

```text
orchestrator → wallet-core → socket
```

Confirm no process holds the journal open. Use only the approved filesystem-specific atomic copy/snapshot method. Do not use a blind `cp` against a live, concurrently written journal; do not delete, truncate, rewind, or reset it.

Hash source and snapshot and record restrictive ownership/mode:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-source-at-snapshot.sha256"
sha256sum "$SNAPSHOT" > "$EVIDENCE_DIR/journal-snapshot.sha256"
stat -c '%F %U:%G %a %A %s %d %i %Y %n' "$SNAPSHOT" \
  > "$EVIDENCE_DIR/journal-snapshot.metadata"
cmp -s "$EVIDENCE_DIR/journal-source-at-snapshot.sha256" \
       "$EVIDENCE_DIR/journal-snapshot.sha256"
```

A mismatch blocks the drill. The normal evidence bundle contains hashes and metadata, not the journal contents.

### 4.5 Activate the deliberately failing candidate

Verify candidate artifact hashes before activation. The candidate must fail before authenticated readiness and must not have a code path or permission to mutate the replay journal. Start it through the production systemd dependency graph.

Required bounded observations:

- Candidate readiness fails.
- Elixir/orchestrator readiness is not declared.
- No workflow executes.
- No second wallet-core process or endpoint appears.
- The socket is absent or remains safely systemd-controlled.

Stop the failed candidate and socket without touching the journal, then hash:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-failed-candidate.sha256"
cmp -s "$EVIDENCE_DIR/journal-after-failed-candidate.sha256" \
       "$EVIDENCE_DIR/journal-at-upgrade.sha256"
```

Any change is a high-severity failure, including timestamp-only rewrite, truncation, repair, replacement, or candidate startup mutation.

### 4.6 Restore and verify the previous release

Restore the previous signed Rust binary, Elixir release, units, readiness probe, tmpfiles rule, and public configuration from the approved rollback location. Verify every artifact against the previous manifest, ownership, and mode before activation:

```sh
systemctl daemon-reload
systemctl reset-failed wall3t-wallet-core.socket wall3t-wallet-core.service wall3t-orchestrator.service || true
systemctl start wall3t-wallet-core.socket
systemctl start wall3t-wallet-core.service
systemctl is-active --quiet wall3t-wallet-core.service
# The installed Elixir release must complete its authenticated health gate.
systemctl start wall3t-orchestrator.service
systemctl is-active --quiet wall3t-orchestrator.service
```

Before starting, if the socket node is a regular file, directory, or symlink, stop and escalate. Do not automatically remove it. Confirm exactly one wallet-core process and the expected production profile.

### 4.7 Prove replay preservation after rollback

Submit the exact previously accepted fixture through the authorized orchestrator peer. It must return bounded replay denial:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-rollback.sha256"
cmp -s "$EVIDENCE_DIR/journal-after-rollback.sha256" \
       "$EVIDENCE_DIR/journal-at-upgrade.sha256"
```

If policy permits, submit a distinct fresh public nonce and record only its bounded policy result. Run the non-consuming authenticated health exchange and require no hash change:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/health-before.sha256"
# run the approved installed-Elixir health/readiness exchange
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/health-after.sha256"
cmp -s "$EVIDENCE_DIR/health-before.sha256" "$EVIDENCE_DIR/health-after.sha256"
```

Also verify unauthorized UID/group rejection, forged-envelope rejection, and corrupt/truncated/ambiguous journal state causing readiness failure rather than reset or repair, using approved test fixtures only.

### 4.8 DEP-03 acceptance invariant

The evidence index must prove exactly:

```text
accept(previous, N) = PASS
hash(J_after_failed_candidate) = hash(J_accept)
restore(previous, same journal)
replay(previous, N) = DENY_REPLAY
hash(J_after_rollback) = hash(J_accept)
```

Required files include baseline status, accepted result, candidate failure result, previous artifact verification, all journal hashes and metadata, post-rollback status, bounded replay denial, health hashes, socket metadata, and final `test-result.txt`. A failed assertion leaves services stopped, preserves bounded evidence, and escalates to the rollback commander.

## 5. DEP-04 installed Elixir lifecycle remediation

The production unit sets `WALL3T_RUST_SERVICE_EXTERNAL=1` and points `WALL3T_SOCKET_PATH` at the systemd socket. `Wall3t.Application.start/2` calls `Wall3t.WalletCore.Readiness.ensure_ready/0` before starting the supervision tree. In external mode, readiness must complete `HREQ → HCHL → HACK → HOK` with flags `0x1F` and protocol epoch at least 1. Elixir must not start `Wall3t.WalletCore.RustService` or any second Rust process.

Run on the installed release, not merely from Mix in the source checkout:

1. Verify the release tree hash and launcher path against the signed manifest.
2. Verify the installed environment has external lifecycle enabled and the approved socket path.
3. Start socket and wallet-core; verify metadata readiness.
4. Start the actual Elixir release launcher as `wall3t-orchestrator`.
5. Confirm the authenticated health exchange completes before the application reports ready.
6. Stop wallet-core and verify the orchestrator becomes unready/stops and no workflow continues.
7. Start wallet-core with a controlled health failure and verify the orchestrator refuses readiness.
8. Confirm process ownership and that only one Rust endpoint exists.
9. Confirm a health exchange leaves the replay journal byte-for-byte unchanged.
10. Preserve bounded status, process, readiness, and log output with secret scans.

The repository test `tools/test_elixir_rust_socket.sh` validates the reference transport, health non-mutation, valid acceptance, replay denial, and malformed-envelope rejection, but it is not a substitute for the installed release test. The target-host evidence must identify the actual Elixir release, OTP runtime, launcher, process tree, systemd unit, and failure-propagation result.

## 6. DEP-05 independent security approval

The independent reviewer must not be the implementer, build operator, deployment operator, wallet-core owner, or operations owner. Deliver a read-only evidence package containing:

- Immutable source commit, PR #3 diff, build/toolchain record, SBOM/dependency/CVE record.
- Signed manifest, canonical digest, detached signature verification, and installed hash comparison.
- DEP-01/02 collector output and evidence index, with host identity and timestamps.
- Rendered units, environment metadata review, filesystem ownership/modes, and peer-authorization results.
- DEP-03 rollback evidence, journal hashes, atomic snapshot method, restore verification, and replay denial.
- DEP-04 installed Elixir readiness and failure-propagation evidence.
- Secret-free logs, redaction/retention/access-control evidence, integrity monitoring, and privileged-change audit evidence.
- Residual-risk register for DEP-06 through DEP-12, including owner, executable compensating control, monitoring method, due date, expiry, and automatic suspension trigger where applicable.

The reviewer records one of `APPROVED`, `CONDITIONALLY APPROVED`, or `REJECTED`, explains every open finding, and signs the review reference. Conditional approval is not valid for unknown artifact identity, unverifiable signatures, ambiguous replay state, unverified installed Elixir readiness, secret leakage, uncontrolled identity drift, development-profile fallback, broadened socket permissions, or replay reset/truncation.

## 7. Evidence index and formal closure

After collection and review, create a restricted index containing release ID, host asset ID, commit, manifest digest/signature digest, collector hash, evidence-file list, SHA-256 for every evidence file, operator, timestamps, and result. Do not modify evidence after indexing.

The wallet-core owner and operations owner then complete their sign-off statements. The independent reviewer records the security verdict. The administrator separately records authorization. Until all four records exist and DEP-06 through DEP-12 are closed or formally accepted with valid compensating controls, the final state remains:

```text
PRODUCTION RELEASE NOT AUTHORIZED
```

## 8. Abort conditions

Stop and preserve bounded evidence if any of the following occurs:

- Wrong host, dirty checkout, unknown collector/manifest/signature, unsynchronized clock, or reused evidence directory.
- Missing artifact, unresolved placeholder, hash mismatch, unexpected symlink, unsafe ownership/mode, or failed `systemd-analyze verify`.
- Numeric ID drift, unknown IPC member, unavailable peer attestation, wrong process owner, or second Rust endpoint.
- Candidate mutates the journal, snapshot hashes differ, restore is ambiguous, replay is accepted after rollback, or health changes replay state.
- Elixir starts without authenticated readiness, readiness failure does not propagate, or logs/evidence contain payloads, signatures, credentials, or private material.

Do not fix a failure by broadening permissions, editing units in place, changing the production profile, deleting evidence, resetting replay state, or rerunning under a weaker boundary. Keep release authorization suspended and escalate to the release/rollback commander.
