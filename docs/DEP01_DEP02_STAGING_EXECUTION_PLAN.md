# DEP-01/DEP-02 Production-Staging Evidence Collection Plan

**Scope:** target-host evidence collection for production-shaped staging  
**Collector:** `tools/collect_dep01_dep02_target_evidence.sh`  
**Owner:** release operations  
**Required reviewers:** wallet-core owner, operations owner, independent security reviewer  
**Execution mode:** root on the approved staging host; read-only collection except for the restricted evidence directory

## 1. Objective

Collect objective evidence for the two high-severity deployment findings that concern installation correctness and numeric peer authorization:

- **DEP-01:** rendered systemd units, resolved paths, placeholder rejection, `systemd-analyze verify`, and exact installed artifact hashes.
- **DEP-02:** numeric service UIDs/GIDs, IPC-group membership, production profile, service-manager identity settings, and identity evidence needed for peer authorization review.

This plan does not authorize production release. A passing staging collection is necessary evidence but does not replace target-host verification, signed provenance, rollback evidence, or independent approval.

## 2. Preconditions checklist

Complete and record these items before execution:

- [ ] Approved staging host/asset ID is recorded.
- [ ] Maintenance window and change ticket are open.
- [ ] Operator and rollback commander are named.
- [ ] Staging host is not handling live-chain broadcasts, private keys, seed phrases, or production credentials.
- [ ] The staging checkout is the administrator-approved immutable `main` commit.
- [ ] The checkout has no uncommitted or generated files.
- [ ] The installed Rust binary, Elixir release, units, readiness probe, tmpfiles rule, and configuration are the candidate artifacts under review.
- [ ] `wall3t-core`, `wall3t-orchestrator`, and `wall3t-ipc` are the intended staging identities.
- [ ] The evidence filesystem is local, root-owned, and has sufficient capacity.
- [ ] The evidence destination is not `/tmp`, a shared mount, a socket directory, or a world/group-writable location.
- [ ] `sudo -n`/root access is approved and available.
- [ ] The independent reviewer and evidence handoff location are identified.
- [ ] The host asset ID is independently matched against the staging inventory or change ticket; hostname alone is not accepted.
- [ ] UTC time is synchronized and the time source/status is recorded for evidence ordering.
- [ ] Required commands and versions are available: `id`, `getent`, `systemctl`, `systemd-analyze`, `sha256sum`, `stat`, `findmnt`, `df`, `git`, and `python3`.
- [ ] The exact approved collector hash is known before execution.
- [ ] The evidence directory is new and empty; an existing directory is never reused.
- [ ] Every manifest-bound prerequisite artifact exists before collection begins.
- [ ] The staged services are stopped or their active state is explicitly recorded, so collection cannot be mistaken for a live rollback or release action.

## 3. Prepare the evidence directory

Use a release-specific, root-owned directory. Do not place evidence in the source checkout.

```sh
export RELEASE_ID='{{release-id}}'
export EVIDENCE_PARENT="/root/wall3t-release-evidence/$RELEASE_ID"
export EVIDENCE_DIR="$EVIDENCE_PARENT/dep01-dep02"
test ! -L "$EVIDENCE_PARENT" || { echo 'FAIL: evidence parent is a symlink'; exit 1; }
install -d -o root -g root -m 0700 "$EVIDENCE_PARENT"
test "$(realpath -e "$EVIDENCE_PARENT")" = "$EVIDENCE_PARENT"
read -r PARENT_UID PARENT_GID PARENT_MODE < <(stat -c '%u %g %a' "$EVIDENCE_PARENT")
test "$PARENT_UID" = 0 -a "$PARENT_GID" = 0 || { echo 'FAIL: evidence parent is not root-owned'; exit 1; }
test $((8#$PARENT_MODE & 077)) -eq 0 || { echo 'FAIL: evidence parent is group/world writable'; exit 1; }
test ! -e "$EVIDENCE_DIR" -a ! -L "$EVIDENCE_DIR" || {
  echo 'FAIL: final evidence directory already exists; use a new release-specific path'
  exit 1
}
# Do not create EVIDENCE_DIR here. The collector creates it atomically and
# verifies root ownership and mode 0700 before writing any evidence.
findmnt --target "$EVIDENCE_PARENT"
findmnt -no FSTYPE,OPTIONS,TARGET --target "$EVIDENCE_PARENT"
df -Pk "$EVIDENCE_PARENT"
df -Pi "$EVIDENCE_PARENT"
stat -c '%F %U:%G %a %A %n' "$EVIDENCE_PARENT"
```

The operator must reject network or shared filesystems, symlinked path components, insufficient free space/inodes, and any evidence path with group/other write access. Record the filesystem type, mount options, free-space result, and capacity check in the change evidence. The final evidence directory must remain absent until the collector creates it atomically; never pre-create or reuse it.

Record the release ID, host asset ID, operator, commit, and start timestamp in the change ticket before running the collector.

## 4. Confirm the collector and checkout

From the approved clean checkout:

```sh
cd /opt/wall3t/release-source
sha256sum tools/collect_dep01_dep02_target_evidence.sh
bash -n tools/collect_dep01_dep02_target_evidence.sh
stat -c '%F %U:%G %a %A %n' tools/collect_dep01_dep02_target_evidence.sh
tools/test_dep01_dep02_evidence_directory.sh
git status --porcelain=v1
git rev-parse HEAD
git diff --exit-code
```

The collector must be the reviewed version from the approved commit. The recorded hash must match the signed manifest or review record, `git status --porcelain=v1` must be empty, and `git diff --exit-code` must pass. Do not edit it on the staging host. If any check differs, stop and open a release finding.

The directory-security harness uses an isolated disposable workspace and must pass before target-host evidence collection. It verifies rejection of existing evidence directories, final-path symlinks, symlinked parents, and group/world-writable parents, and verifies creation of a fresh root-owned mode-`0700` directory. A harness failure is a release blocker.

Before execution, verify the manifest-bound prerequisite paths without printing their contents:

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
  test -e "$path" || { echo "FAIL: missing prerequisite $path"; exit 1; }
  test ! -L "$path" || { echo "FAIL: symlinked prerequisite $path"; exit 1; }
done
```

Record the output of `timedatectl show -p NTPSynchronized -p TimeUSec` or the approved equivalent. Record `systemctl is-active` for the three relevant units before collection. These checks prevent an evidence bundle from being misattributed to the wrong host or collected during an uncontrolled state transition.

## 5. Execute the collector

Run as root during the approved window:

```sh
/opt/wall3t/release-source/tools/collect_dep01_dep02_target_evidence.sh \
  --evidence-dir "$EVIDENCE_DIR"
```

The command must exit zero only when all required identity, unit, placeholder, artifact, and metadata checks pass. A nonzero exit is evidence of an open finding, not a reason to rerun with weaker permissions or altered paths.

The collector is intentionally focused. It records numeric identities, group membership, rendered units, systemd properties, unit verification output, exact installed artifact hashes, ownership/modes, and bounded configuration scans. It does not collect replay-journal contents or secret material.

## 6. Evidence inventory checklist

Verify that the following files exist and are root-owned with restricted modes:

- [ ] `collector-metadata.txt`
- [ ] `id-wall3t-core`
- [ ] `id-wall3t-orchestrator`
- [ ] `passwd-identities`
- [ ] `group-wall3t-ipc`
- [ ] `passwd-status-core`
- [ ] `passwd-status-orchestrator`
- [ ] `numeric-identities.env`
- [ ] `expected-production-profile.txt`
- [ ] `ipc-group-membership.txt`
- [ ] `rendered-wallet-core-socket`
- [ ] `rendered-wallet-core-service`
- [ ] `rendered-orchestrator-service`
- [ ] `systemd-unit-properties`
- [ ] `systemd-analyze-verify`
- [ ] `installed-artifact-hashes.txt`
- [ ] `installed-artifact-metadata.txt`
- [ ] `orchestrator-tree.sha256`
- [ ] `collector-result.txt`
- [ ] `collector-metadata.txt` includes the verified host and UTC capture time.
- [ ] Evidence directory contains no unexpected files from a prior run.

The evidence reviewer must confirm that no file contains private keys, credentials, authenticated payloads, raw signatures, or replay-journal contents.

## 7. DEP-01 review gates

The operations owner reviews:

- [ ] All three units are rendered from the actual staging host.
- [ ] `systemd-analyze verify` passes.
- [ ] No unresolved placeholders appear in rendered units.
- [ ] `ExecStart`, `EnvironmentFile`, socket, readiness, and state paths match the approved manifest.
- [ ] Required artifacts exist at the exact manifest paths.
- [ ] Installed hashes match the candidate manifest.
- [ ] Artifact owners, groups, and modes match the manifest.
- [ ] No required artifact is a symlink or unexpected path substitution.
- [ ] Elixir release tree hash is deterministic and recorded.
- [ ] Any mismatch is recorded as a release finding and blocks DEP-01 closure.

## 8. DEP-02 review gates

The operations owner and wallet-core owner review:

- [ ] Core UID/GID are recorded numerically.
- [ ] Orchestrator UID/GID are recorded numerically.
- [ ] IPC GID is recorded numerically.
- [ ] `wall3t-ipc` has only approved members.
- [ ] Service identities are non-root, non-login, and locked.
- [ ] The rendered production profile is exactly `production:<ORCHESTRATOR_UID>:<IPC_GID>`.
- [ ] Systemd `User`, `Group`, and `SupplementaryGroups` match the approved profile.
- [ ] Identity and group changes require restart and deployment approval.
- [ ] The staging host’s kernel/procfs behavior is separately captured where required by DEP-06.
- [ ] Any numeric drift or unexpected group member blocks DEP-02 closure.

The collector's successful exit is not enough if the host identity, collector hash, manifest commit, or evidence-directory provenance cannot be independently matched. Those mismatches keep DEP-01/DEP-02 open.

## 9. Handoff and integrity protection

After review, create a restricted evidence index containing the release ID, host asset ID, collector hash, collector result, evidence-file list, and SHA-256 for each evidence file. Do not alter evidence files after indexing.

Transfer the bundle through the approved restricted evidence channel. The independent security reviewer must receive the index, hashes, approved manifest, rendered units, and the associated change ticket. The reviewer must be able to verify that the evidence was collected from the stated host and commit.

Retain the original staging evidence according to the release-retention policy. Do not place it in a public repository, build artifact, support bundle, or unencrypted shared location.

## 10. Failure and abort conditions

Stop the procedure and mark DEP-01/DEP-02 open if:

- Any required command is unavailable.
- The collector is not the approved immutable version.
- The evidence directory is not local and root-restricted.
- Any unit contains a placeholder or unresolved path.
- `systemd-analyze verify` fails.
- An artifact is missing, unexpectedly symlinked, or hash-mismatched.
- Numeric identity values cannot be obtained.
- An unexpected IPC-group member exists.
- Service identity or mode differs from the approved manifest.
- Secret-shaped material appears in configuration or evidence.
- [ ] The host is not the approved staging asset.
- [ ] The collector exits nonzero.
- [ ] Evidence directory existed before the run, was reused, or contains unexpected files.
- [ ] Evidence filesystem is network-backed, shared, symlinked, capacity-constrained, or group/other-writable.
- [ ] Host clock is unsynchronized or capture timestamps cannot be ordered.
- [ ] Collector hash, checkout commit, or working-tree status does not match the approved record.
- [ ] A prerequisite artifact is missing, active-state provenance is ambiguous, or the target host cannot be independently identified.

Do not fix failures by broadening permissions, changing the production profile, rerunning as a different identity, editing units in place, or deleting evidence. Open a finding, preserve the bounded failure output, and escalate to the release commander.

## 11. Completion record

At completion, record:

```text
release_id=
commit=
host_asset_id=
collector_sha256=
evidence_index_sha256=
started_at_utc=
finished_at_utc=
collector_result=PASS/FAIL
DEP-01=OPEN/CLOSED-PENDING-REVIEW
DEP-02=OPEN/CLOSED-PENDING-REVIEW
operations_owner=
wallet_core_owner=
independent_reviewer=
change_ticket=
```

A collector `PASS` means only that the scripted staging checks passed. DEP-01 and DEP-02 are closed only after the evidence is matched to the signed release manifest and accepted by the designated owners and independent security reviewer.
