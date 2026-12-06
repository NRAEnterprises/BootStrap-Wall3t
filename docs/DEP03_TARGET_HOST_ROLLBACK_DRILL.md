# DEP-03 Target-Host Rollback Drill and Replay-Journal Verification Protocol

**Status:** Target-host procedure; not production authorization  
**Scope:** Rust wallet-core, Elixir orchestrator, systemd socket activation, replay journal, rollback artifacts, and recovery evidence  
**Objective:** Demonstrate that a failed upgrade can be rolled back without deleting, rewinding, replacing, or ambiguously restoring replay state.

## 1. Safety and authority gates

Perform this drill only:

- On the approved target host or an installation-equivalent production staging host
- During an authorized maintenance window
- With a named operator and rollback commander
- With the previous approved release and candidate release identified
- With no live-chain transaction, broadcast, key rotation, or financial-strategy activation
- With an independent observer or reviewer assigned to the evidence record

The disposable `tools/test_systemd_rollback_drill.sh` harness is implementation evidence only. It does not close the target-host DEP-03 gate.

Do not run destructive rollback commands until the stop ordering, journal path, artifact paths, and restoration source have been reviewed by the rollback commander.

## 2. Required inputs and evidence directory

Record the following before changing the host:

- Release ID and change ticket
- Previous approved commit and candidate commit
- Previous and candidate Rust binary hashes
- Previous and candidate Elixir release hashes
- Previous and candidate unit hashes
- Target hostname/asset ID
- Numeric `wall3t-core` UID/GID
- Numeric `wall3t-orchestrator` UID/GID
- Numeric `wall3t-ipc` GID
- Socket path: `/run/wall3t/wallet-core/wallet-core.sock`
- Replay journal path from the installed production configuration
- Evidence directory, owner, mode, and local-filesystem status
- Operator, rollback commander, observer, start time, and maintenance window

Use a root-owned `0700` evidence directory. Store metadata, hashes, statuses, and bounded error output only. Do not copy the replay journal into the evidence bundle unless the approved policy explicitly permits an encrypted, access-controlled snapshot; the normal evidence bundle contains hashes, not journal contents.

## 3. Baseline capture

1. Confirm the target host is the approved host and record kernel, systemd, Rust, Elixir, OTP, and package versions.
2. Confirm the currently running release matches the previous approved manifest.
3. Capture `systemctl status` and `systemctl show` for:
   - `wall3t-orchestrator.service`
   - `wall3t-wallet-core.service`
   - `wall3t-wallet-core.socket`
4. Capture rendered units and socket metadata.
5. Confirm the replay journal is on the approved local state filesystem, separate from the socket directory, owned by the approved service identity, and mode `0700`.
6. Confirm no second wallet-core process is running.
7. Confirm the journal is readable only by the approved wallet-core boundary.
8. Calculate the baseline journal hash without exposing its contents:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-before.sha256"
stat -c '%F %U:%G %a %A %s %n' "$REPLAY_JOURNAL" \
  > "$EVIDENCE_DIR/journal-before.metadata"
```

9. Record the current journal device, inode, size, and modification timestamp separately. These metadata values are useful for detecting replacement even when a hash is unchanged.
10. Submit one public, approved fixture BWAU request through the authorized orchestrator peer. Record only the bounded result and request nonce/reference, never the payload or signature.
11. Confirm the request is accepted once and that the journal hash changes as expected. Save the post-acceptance hash as:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-accepted-request.sha256"
```

12. Submit the exact same fixture again and confirm replay denial. Record the bounded denial result.
13. Confirm the accepted nonce is now part of the security state that must survive rollback.

## 4. Integrity-preserving journal snapshot

The snapshot method MUST be approved for the target filesystem. It MUST preserve the journal as an atomic, complete file and MUST NOT truncate or rewrite the live journal.

1. Stop new workflow admission through the orchestrator according to the approved maintenance procedure.
2. Stop services in this order:

```text
orchestrator → wallet-core → socket
```

3. Confirm no process has the journal open before snapshotting.
4. Flush the filesystem according to the approved procedure.
5. Copy or snapshot the journal to the protected rollback location using an atomic method.
6. Apply restrictive ownership and mode to the snapshot.
7. Hash both source and snapshot:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-source-at-snapshot.sha256"
sha256sum "$SNAPSHOT" > "$EVIDENCE_DIR/journal-snapshot.sha256"
stat -c '%F %U:%G %a %A %s %n' "$SNAPSHOT" \
  > "$EVIDENCE_DIR/journal-snapshot.metadata"
```

8. Compare source and snapshot hashes. A mismatch blocks the drill.
9. Record the snapshot identifier, location, creation timestamp, and retention policy without adding journal contents to the evidence bundle.

## 5. Failed-candidate upgrade

1. Verify the candidate manifest and artifact hashes before installation.
2. Stop the previous release using the approved stop order.
3. Install or activate a deliberately failing candidate reference in the disposable/approved staging path. The failure MUST be controlled and must not modify the replay journal.
4. Start the socket and candidate service only as defined by the production dependency graph.
5. Confirm the candidate fails readiness or fails its controlled health check.
6. Confirm the orchestrator does not declare readiness and no workflow can continue.
7. Confirm no second wallet-core endpoint or unexpected socket exists.
8. Stop the failed candidate and socket. Do not delete the journal.
9. Recalculate the live journal hash:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-failed-candidate.sha256"
```

10. Compare it byte-for-byte with `journal-source-at-snapshot.sha256` and `journal-after-accepted-request.sha256`, according to the documented expected state. Any unexpected change blocks rollback.

## 6. Restore previous release

1. Restore the previous approved Rust binary, Elixir release, unit files, readiness probe, tmpfiles rule, and public environment metadata from the signed rollback location.
2. Verify each restored artifact against the previous approved manifest before starting services.
3. Verify ownership and modes.
4. Run `systemctl daemon-reload`.
5. Reapply the reviewed runtime-directory provisioning rule if required; never use broad `rm -f` cleanup against the socket path.
6. Confirm the socket path is absent or is a confirmed systemd-owned socket. If a regular file, directory, or symlink is present, stop and escalate; do not remove it automatically.
7. Start services in order:

```text
socket → wallet-core → authenticated health readiness → orchestrator
```

8. Confirm readiness includes the non-consuming authenticated health exchange and the expected production profile.
9. Confirm the orchestrator is the installed approved release and that no second Rust process exists.

## 7. Replay-journal verification after rollback

1. Calculate the post-rollback journal hash:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-rollback.sha256"
stat -c '%F %U:%G %a %A %s %n' "$REPLAY_JOURNAL" \
  > "$EVIDENCE_DIR/journal-after-rollback.metadata"
```

2. Compare the post-rollback hash with the expected pre-failure hash. The journal MUST NOT be older, truncated, reset, or replaced by an unapproved snapshot.
3. Submit the exact previously accepted public fixture again. It MUST be rejected as a replay.
4. Record only the bounded replay-denial result.
5. Submit a fresh approved fixture with a distinct nonce through the authorized peer. Confirm normal acceptance if the rollback release is expected to support it.
6. Confirm a forged or invalid envelope is rejected.
7. Confirm an unauthorized UID or group is rejected before application decoding.
8. Confirm health checks do not mutate the journal. Hash the journal before and after health checks and require equality.
9. Confirm corrupt, truncated, ambiguous, or duplicate replay state causes readiness failure rather than automatic repair, reset, or truncation.

## 8. Acceptance criteria

The drill passes only if all of these are true:

- Candidate failure is detected and bounded.
- Orchestrator readiness is blocked while wallet-core is unavailable.
- No stale or unexpected socket remains reachable.
- Journal hash is unchanged by the failed candidate attempt, except for the explicitly recorded accepted fixture transition.
- Previous approved artifacts match their manifest after restoration.
- Post-rollback journal hash matches the approved expected state.
- Previously accepted nonce is still rejected.
- A new valid nonce follows the expected policy.
- Health traffic does not consume or mutate replay state.
- Unauthorized peers and invalid envelopes remain rejected.
- Runtime ownership, modes, identity, and profile remain correct.
- Logs and evidence contain no secrets, BWAU payloads, signatures, or private material.
- All start/end times, commit IDs, artifact hashes, journal hashes, service states, socket metadata, and bounded results are preserved.

Any journal mismatch, unexpected socket, identity drift, readiness failure, secret-bearing output, or ambiguous restore is a failed drill and a release blocker.

## 9. Failure handling

If any step fails:

1. Stop orchestrator, wallet-core, and socket in that order.
2. Do not broaden permissions or switch to the development profile.
3. Do not delete, truncate, reset, or overwrite the replay journal.
4. Preserve service status, artifact hashes, journal hashes, socket metadata, and bounded error output.
5. Isolate any unexpected path or socket; do not automatically remove a regular file, directory, or symlink.
6. Escalate to the rollback commander and incident owner.
7. Keep production authorization suspended until the mismatch or failure is explained, corrected, and independently reviewed.

## 10. Required evidence index

The final restricted evidence index SHOULD include:

- `release-identity.txt`
- `baseline-service-status.txt`
- `baseline-rendered-units.txt`
- `journal-before.sha256`
- `journal-after-accepted-request.sha256`
- `journal-source-at-snapshot.sha256`
- `journal-snapshot.sha256`
- `journal-after-failed-candidate.sha256`
- `journal-after-rollback.sha256`
- Journal metadata reports
- Previous and candidate artifact hash reports
- Numeric identity and IPC-group evidence
- Socket metadata
- Readiness result
- Authorized-request result
- Replay-denial result
- Unauthorized-peer result
- Post-rollback service status
- Operator and rollback-commander timestamps
- Incident reference if the drill failed

The evidence index MUST reference the signed release manifest and the independent security review. The disposable staging drill remains supplementary evidence; it cannot substitute for this target-host procedure.
