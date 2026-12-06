# DEP-03 Replay-Journal Integrity Integration Test Scenario

**Scenario ID:** `DEP03-REPLAY-ROLLBACK-001`  
**Purpose:** Prove that a request accepted before a failed upgrade remains rejected after the previous release is restored.  
**Scope:** Rust wallet-core, systemd socket activation, authorized Elixir/orchestrator peer, replay journal, failed candidate, and rollback artifacts.  
**Release impact:** A failure is a high-severity DEP-03 release blocker.

## 1. Test invariant

Let `N` be a valid public fixture nonce and let `J_accept` be the replay-journal bytes immediately after the previous-approved release accepts `N`.

The required invariant is:

```text
accept(previous, N) = PASS
hash(J_after_failed_candidate) = hash(J_accept)
restore(previous, same journal)
replay(previous, N) = DENY_REPLAY
hash(J_after_rollback) = hash(J_accept)
```

The test MUST fail if the journal is deleted, truncated, reset, rewound, replaced by an older snapshot, mutated by the failed candidate, or silently repaired to allow `N` again.

## 2. Preconditions

Run only on an approved disposable production-shaped staging environment or the authorized target host during a maintenance window. The environment MUST have the previous approved release, candidate release reference, approved public fixture, systemd, the production-shaped IPC profile, and an evidence directory owned by root with mode `0700`.

The test MUST NOT broadcast a transaction, use live-chain credentials, rotate keys, or place raw BWAU payloads or signatures in the evidence bundle. The fixture is public and secret-free. Record only response classes, bounded error codes, hashes, metadata, and timestamps.

Required variables:

```sh
RELEASE_ID='{{release-id}}'
EVIDENCE_DIR="/root/wall3t-release-evidence/$RELEASE_ID/dep03-replay"
PREVIOUS_COMMIT='{{previous-approved-commit}}'
CANDIDATE_COMMIT='{{candidate-commit}}'
REPLAY_JOURNAL='{{absolute-installed-replay-journal-path}}'
SOCKET_PATH='/run/wall3t/wallet-core/wallet-core.sock'
FIXTURE='fixtures/bwau/evm_simulation_ticket_v1.json'
```

The exact journal path MUST come from the rendered production configuration or manifest; it MUST NOT be guessed.

## 3. Evidence naming convention

The test writes only restricted metadata and hashes:

| Evidence | Meaning |
|---|---|
| `test-metadata.txt` | Test ID, host, release IDs, operator, timestamps |
| `baseline-service-status.txt` | Initial systemd states and PIDs |
| `journal-before-accepted.sha256` | Journal hash before consuming the fixture |
| `journal-after-accepted.sha256` | Hash after `N` is accepted |
| `accepted-result.txt` | Bounded `PASS` response class |
| `replay-denial-before-upgrade.txt` | Bounded replay-denial result |
| `journal-at-upgrade.sha256` | Hash used as rollback invariant baseline |
| `candidate-failure-result.txt` | Bounded candidate failure/readiness result |
| `journal-after-failed-candidate.sha256` | Hash after failed candidate attempt |
| `previous-artifact-verification.txt` | Previous artifact/hash verification |
| `journal-after-rollback.sha256` | Hash after previous release restoration |
| `replay-denial-after-rollback.txt` | Bounded replay-denial result |
| `fresh-nonce-result.txt` | Result for a distinct fresh nonce, if permitted |
| `health-before.sha256` / `health-after.sha256` | Health non-mutation comparison |
| `test-result.txt` | Final PASS/FAIL and invariant comparisons |

Never write the fixture envelope, signature, replay-journal contents, or credentials to these files.

## 4. Exact execution sequence

### Step 1 — Baseline identity and service state

Record the target host, previous/candidate commit IDs, installed artifact hashes, numeric UIDs/GIDs, active profile, service states, socket metadata, and the exact journal path. Confirm there is one wallet-core process and no unexpected socket path.

Record the initial journal hash:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-before-accepted.sha256"
```

If the journal is absent, unreadable, a symlink, or owned/mode-controlled incorrectly, stop. Do not create or repair it as part of this test.

### Step 2 — Accept the known fixture nonce

Start the previous-approved socket, wallet-core, authenticated readiness exchange, and orchestrator in the approved order. Submit the public fixture as the authorized orchestrator peer.

Expected result:

```text
PASS: valid fixture accepted exactly once
```

Record only the bounded response class in `accepted-result.txt`. Hash the journal:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-accepted.sha256"
cp "$EVIDENCE_DIR/journal-after-accepted.sha256" "$EVIDENCE_DIR/journal-at-upgrade.sha256"
```

Submit the identical fixture immediately again. Expected result:

```text
PASS: replay denied before upgrade
```

A second acceptance is an immediate test failure.

### Step 3 — Stop safely and begin candidate transition

Stop the orchestrator, wallet-core, and socket in that order. Confirm the socket is absent or controlled by systemd and confirm no process holds the journal unexpectedly. Do not delete or replace the journal.

Record the service state and socket metadata before activating the candidate.

### Step 4 — Activate a deliberately failing candidate

Install or select a controlled candidate that fails before authenticated readiness. The candidate MUST be known to fail and MUST NOT have permission or code paths that rewrite the journal. Start it through the same systemd dependency relationship used by production.

Expected results:

- Candidate does not become ready.
- Orchestrator does not declare readiness.
- No workflow executes.
- No second wallet-core endpoint appears.
- Socket is stopped or unavailable after candidate failure.

Record only bounded failure state in `candidate-failure-result.txt`.

### Step 5 — Verify journal non-mutation during candidate failure

Hash the journal again:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-failed-candidate.sha256"
```

Require byte-for-byte equality between `journal-after-failed-candidate.sha256` and `journal-at-upgrade.sha256`. Any difference is a failure, including a hash change caused by a candidate startup, failed request, repair routine, truncation, or timestamp rewrite.

### Step 6 — Restore the previous-approved release

Restore the previous-approved binary, Elixir release, systemd units, readiness probe, tmpfiles rule, public configuration, ownership, and modes from the approved rollback location. Verify them against the previous manifest before startup. Run `systemctl daemon-reload`.

Start in this order:

```text
socket → wallet-core → authenticated health readiness → orchestrator
```

Require the installed previous release to report readiness using the expected production profile. Confirm no second wallet-core process exists.

### Step 7 — Re-test the consumed nonce

Submit the exact same public fixture containing `N` through the authorized orchestrator peer.

Expected result:

```text
PASS: replay denied after rollback
```

Record only the bounded response class. Any acceptance, timeout, ambiguous result, or failure before application-level replay evaluation fails the test.

Hash the journal:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/journal-after-rollback.sha256"
```

Require equality between `journal-after-rollback.sha256` and `journal-at-upgrade.sha256`.

### Step 8 — Verify fresh nonce and health non-mutation

If the previous release is expected to accept a distinct fresh fixture, submit a fixture with a distinct nonce and record only the bounded result. This proves the journal was not made unusable by rollback.

Run the non-consuming authenticated health exchange and hash before and after:

```sh
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/health-before.sha256"
# run approved health/readiness exchange only
sha256sum "$REPLAY_JOURNAL" > "$EVIDENCE_DIR/health-after.sha256"
cmp -s "$EVIDENCE_DIR/health-before.sha256" "$EVIDENCE_DIR/health-after.sha256"
```

A health check that changes the replay hash fails the test.

## 5. Required assertions

The test passes only when every assertion below is true:

| Assertion | Required result |
|---|---|
| Previous release accepts fixture `N` initially | Pass exactly once |
| Same `N` replayed before upgrade | Denied |
| Candidate readiness | Fails closed |
| Orchestrator during candidate failure | Not ready; no workflow runs |
| Journal during candidate failure | Hash unchanged |
| Previous release restoration | Artifact and unit hashes match manifest |
| Same `N` replayed after rollback | Denied |
| Journal after rollback | Hash equals `journal-at-upgrade` |
| Fresh distinct nonce | Expected policy result |
| Health exchange | Does not change journal hash |
| Unauthorized peer | Rejected before BWAU decoding |
| Invalid/forged envelope | Rejected |
| Unexpected socket/path | Absent or safely systemd-controlled |
| Evidence | No payloads, credentials, or private material |

## 6. Failure handling

On any failed assertion, stop the orchestrator, wallet-core, and socket in that order. Preserve bounded status, hashes, service states, and socket metadata. Do not delete, truncate, reset, or overwrite the journal. Do not broaden permissions or fall back to the development profile. Escalate the incident to the rollback commander and keep release authorization suspended.

## 7. Existing harness mapping

The repository’s `tools/test_systemd_rollback_drill.sh` implements the disposable analogue of this scenario:

- It accepts a valid fixture and records the replay hash.
- It activates a broken candidate.
- It requires the failed-candidate hash to equal the baseline hash.
- It restores the previous binary and unit.
- It requires replay denial after rollback.
- It requires the final hash to equal the baseline hash.

The target-host execution must additionally bind the test to the signed manifest, actual installed Elixir release, approved identities, actual replay path, target-host artifact hashes, and production evidence controls.
