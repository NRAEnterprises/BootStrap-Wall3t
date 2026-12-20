# BootStrap Wall3t restricted evidence index

**Classification:** Restricted release evidence; not a release authorization  
**Purpose:** Bind target-host evidence to one release, host asset, immutable commit, signed manifest, maintenance window, and independent review.  
**Storage:** Local approved filesystem, root-owned, mode `0700`; never a public repository, ordinary support bundle, or unencrypted shared location.

## 1. Release and host identity

```text
release_id={{RELEASE_ID}}
repository=https://github.com/NRAEnterprises/BootStrap-Wall3t
approved_branch=main
approved_commit={{40_HEX_COMMIT}}
previous_approved_commit={{40_HEX_COMMIT}}
candidate_commit={{40_HEX_COMMIT}}
target_host_asset_id={{INVENTORY_ASSET_ID}}
target_hostname={{FQDN}}
os_image={{OS_IMAGE_AND_VERSION}}
kernel={{KERNEL_VERSION}}
systemd={{SYSTEMD_VERSION}}
rust_version={{RUST_TOOLCHAIN_VERSION}}
elixir_version={{ELIXIR_VERSION}}
otp_version={{OTP_VERSION}}
package_inventory_reference={{REFERENCE}}
change_ticket={{CHANGE_TICKET_ID}}
maintenance_window_start_utc={{TIMESTAMP}}
maintenance_window_end_utc={{TIMESTAMP}}
operator={{IDENTITY_OR_CONTROL_ID}}
rollback_commander={{IDENTITY_OR_CONTROL_ID}}
observer={{IDENTITY_OR_CONTROL_ID}}
wallet_core_owner={{IDENTITY_OR_CONTROL_ID}}
operations_owner={{IDENTITY_OR_CONTROL_ID}}
independent_security_reviewer={{IDENTITY_OR_CONTROL_ID}}
evidence_root={{ABSOLUTE_ROOT_OWNED_PATH}}
evidence_filesystem={{FSTYPE_AND_MOUNT_OPTIONS}}
evidence_directory_mode=0700
evidence_directory_owner=root:root
```

Host identity must be matched to the staging inventory or change ticket. Hostname alone is insufficient.

The staging host must not handle live-chain broadcasts, private keys, seed phrases, production credentials, key rotation, or financial-strategy activation.

## 2. Manifest and provenance

```text
manifest_reference={{RESTRICTED_REFERENCE}}
manifest_sha256={{64_HEX_SHA256}}
manifest_signature_reference={{RESTRICTED_REFERENCE}}
manifest_signature_sha256={{64_HEX_SHA256}}
manifest_verification=PASS
manifest_signing_backend={{HSM_OR_KMS_REFERENCE}}
manifest_signing_key_id={{NON_SECRET_KEY_ID}}
source_commit={{40_HEX_COMMIT}}
source_checkout_clean=PASS
build_record_reference={{RESTRICTED_REFERENCE}}
build_record_sha256={{64_HEX_SHA256}}
sbom_reference={{RESTRICTED_REFERENCE}}
sbom_sha256={{64_HEX_SHA256}}
cve_record_reference={{RESTRICTED_REFERENCE}}
cve_record_sha256={{64_HEX_SHA256}}
collector_reference={{RESTRICTED_REFERENCE}}
collector_sha256={{64_HEX_SHA256}}
```

The manifest must bind every installed artifact, unit, readiness probe, tmpfiles rule, public configuration file, and this evidence index or its release record. Signature verification must be performed through the approved signing boundary.

## 3. Numeric identity and filesystem evidence

```text
wall3t_core_uid={{DECIMAL_UID}}
wall3t_core_gid={{DECIMAL_GID}}
wall3t_orchestrator_uid={{DECIMAL_UID}}
wall3t_orchestrator_gid={{DECIMAL_GID}}
wall3t_ipc_gid={{DECIMAL_GID}}
production_profile=production:{{ORCHESTRATOR_UID}}:{{IPC_GID}}
ipc_group_members_reference={{RESTRICTED_REFERENCE}}
ipc_group_members_sha256={{64_HEX_SHA256}}
service_identity_evidence_reference={{RESTRICTED_REFERENCE}}
service_identity_evidence_sha256={{64_HEX_SHA256}}
identity_drift_check=PASS
```

Required path and mode records:

```text
runtime_root=/run/wall3t
runtime_root_stat={{REFERENCE}}
runtime_root_expected=root:wall3t-ipc:0750
wallet_core_runtime=/run/wall3t/wallet-core
wallet_core_runtime_stat={{REFERENCE}}
wallet_core_runtime_expected=root:wall3t-ipc:2750
socket_path=/run/wall3t/wallet-core/wallet-core.sock
socket_stat={{REFERENCE}}
socket_expected=wall3t-core:wall3t-ipc:0660
replay_journal={{ABSOLUTE_PATH_FROM_RENDERED_UNIT_OR_MANIFEST}}
replay_journal_stat={{REFERENCE}}
replay_journal_expected=wall3t-core:wall3t-core:0700
```

Record whether every path component was checked for symlinks, traversal, mount substitution, and unexpected write access.

## 4. DEP-01 and DEP-02 collection results

```text
DEP01_collector_result=PASS/FAIL
DEP02_collector_result=PASS/FAIL
DEP01_DEP02_evidence_directory={{ABSOLUTE_PATH}}
DEP01_DEP02_collector_exit_code={{0_OR_NONZERO}}
DEP01_DEP02_collector_result_reference={{RESTRICTED_REFERENCE}}
DEP01_DEP02_collector_result_sha256={{64_HEX_SHA256}}
collector_started_at_utc={{TIMESTAMP}}
collector_finished_at_utc={{TIMESTAMP}}
host_time_sync=PASS/FAIL
working_tree_clean=PASS/FAIL
prerequisite_artifacts_present=PASS/FAIL
```

Expected collector inventory:

```text
collector-metadata.txt
id-wall3t-core
id-wall3t-orchestrator
passwd-identities
group-wall3t-ipc
passwd-status-core
passwd-status-orchestrator
numeric-identities.env
expected-production-profile.txt
ipc-group-membership.txt
rendered-wallet-core-socket
rendered-wallet-core-service
rendered-orchestrator-service
systemd-unit-properties
systemd-analyze-verify
installed-artifact-hashes.txt
installed-artifact-metadata.txt
orchestrator-tree.sha256
collector-result.txt
```

A collector `PASS` is valid only when the host identity, immutable commit, collector SHA-256, manifest, evidence directory, and timestamps independently match this index.

## 5. Rendered systemd and installed artifact evidence

| Asset ID | Installed path | Required owner:group | Required mode | Reference | SHA-256 | Manifest SHA-256 | Match | Symlink check | Owner | Complete |
|---|---|---|---:|---|---|---|---|---|---|---|
| A-001 | `/usr/lib/wall3t/wallet_core_socket` | `root:root` | `0755` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |
| A-002 | `/usr/lib/wall3t/wallet-core-readiness` | `root:root` | `0755` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |
| A-003 | `/etc/systemd/system/wall3t-wallet-core.socket` | `root:root` | `0644` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |
| A-004 | `/etc/systemd/system/wall3t-wallet-core.service` | `root:root` | `0644` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |
| A-005 | `/etc/systemd/system/wall3t-orchestrator.service` | `root:root` | `0644` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |
| A-006 | `/etc/tmpfiles.d/wall3t.conf` | `root:root` | `0644` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |
| A-007 | `/etc/wall3t/wallet-core.env` | `root:wall3t-core` | `0640` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |
| A-008 | `/etc/wall3t/orchestrator.env` | `root:wall3t-orchestrator` | `0640` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |
| A-009 | `/opt/wall3t/orchestrator` | `root:root` | `{{APPROVED}}` | `{{REF}}` | `{{64_HEX}}` | `{{64_HEX}}` | `PASS/FAIL` | `PASS/FAIL` | `{{OWNER}}` | `[ ]` |

Rendered unit evidence:

```text
rendered_units_reference={{RESTRICTED_REFERENCE}}
rendered_units_sha256={{64_HEX_SHA256}}
systemd_analyze_verify_reference={{RESTRICTED_REFERENCE}}
systemd_analyze_verify_sha256={{64_HEX_SHA256}}
systemd_analyze_verify=PASS/FAIL
placeholder_scan=PASS/FAIL
resolved_paths_match_manifest=PASS/FAIL
systemd_dependency_order_match=PASS/FAIL
```

## 6. Peer-authorization evidence

```text
peer_test_harness_reference={{RESTRICTED_REFERENCE}}
peer_test_harness_sha256={{64_HEX_SHA256}}
peer_test_commit={{40_HEX_COMMIT}}
peer_test_started_at_utc={{TIMESTAMP}}
peer_test_finished_at_utc={{TIMESTAMP}}
authorized_orchestrator_peer=PASS/FAIL
wrong_uid_rejected=PASS/FAIL
wrong_group_rejected=PASS/FAIL
pre_decode_rejection=PASS/FAIL
so_peercred_attestation=PASS/FAIL
supplementary_group_attestation=PASS/FAIL
unauthorized_peer_bwaudecode_observed=NO/YES
forged_envelope_rejected=PASS/FAIL
```

Required bounded results:

```text
authorized valid request: OK
replayed valid request: ERR replay:
wrong UID: ERR peer:...
wrong group: connection denied or ERR peer:...
unauthorized valid envelope before decode: ERR peer:...
```

Do not store raw envelopes, signatures, credentials, or private material in the evidence index.

## 7. DEP-03 replay and rollback evidence

```text
DEP03_result=PASS/FAIL
DEP03_scenario_id=DEP03-REPLAY-ROLLBACK-001
DEP03_evidence_reference={{RESTRICTED_REFERENCE}}
DEP03_evidence_sha256={{64_HEX_SHA256}}
replay_journal_path={{ABSOLUTE_PATH}}
snapshot_method={{APPROVED_FILESYSTEM_METHOD}}
snapshot_reference={{RESTRICTED_REFERENCE}}
snapshot_sha256={{64_HEX_SHA256}}
journal_before_sha256={{64_HEX_SHA256}}
journal_after_accepted_sha256={{64_HEX_SHA256}}
journal_at_upgrade_sha256={{64_HEX_SHA256}}
journal_after_failed_candidate_sha256={{64_HEX_SHA256}}
journal_after_rollback_sha256={{64_HEX_SHA256}}
failed_candidate_journal_unchanged=PASS/FAIL
previous_release_restored=PASS/FAIL
replay_denied_before_upgrade=PASS/FAIL
replay_denied_after_rollback=PASS/FAIL
health_journal_unchanged=PASS/FAIL
fresh_nonce_policy_result={{BOUNDED_RESULT}}
unauthorized_peer_result={{BOUNDED_RESULT}}
invalid_envelope_result={{BOUNDED_RESULT}}
unexpected_socket_check=PASS/FAIL
journal_restore_ambiguous=NO/YES
```

The required invariant is:

```text
accept(previous, N) = PASS
hash(J_after_failed_candidate) = hash(J_accept)
restore(previous, same journal)
replay(previous, N) = DENY_REPLAY
hash(J_after_rollback) = hash(J_accept)
```

Any mismatch, replay acceptance, ambiguous restore, unexpected socket, or candidate journal mutation is a release blocker.

## 8. DEP-04 installed Elixir lifecycle evidence

```text
DEP04_result=PASS/FAIL
elixir_release_reference={{RESTRICTED_REFERENCE}}
elixir_release_sha256={{64_HEX_SHA256}}
elixir_launcher={{ABSOLUTE_INSTALLED_LAUNCHER}}
elixir_launcher_sha256={{64_HEX_SHA256}}
elixir_version={{VERSION}}
otp_version={{VERSION}}
external_rust_lifecycle=PASS/FAIL
WALL3T_RUST_SERVICE_EXTERNAL=1
WALL3T_SOCKET_PATH=/run/wall3t/wallet-core/wallet-core.sock
authenticated_health_result=PASS/FAIL
health_state_flags=0x1F
health_protocol_epoch={{INTEGER_GE_1}}
readiness_before_supervision=PASS/FAIL
wallet_core_failure_propagation=PASS/FAIL
second_rust_process_detected=NO/YES
health_replay_hash_unchanged=PASS/FAIL
```

Systemd property evidence:

```text
wallet_core_socket_properties_reference={{REF}}
wallet_core_socket_properties_sha256={{64_HEX_SHA256}}
wallet_core_service_properties_reference={{REF}}
wallet_core_service_properties_sha256={{64_HEX_SHA256}}
orchestrator_service_properties_reference={{REF}}
orchestrator_service_properties_sha256={{64_HEX_SHA256}}
```

## 9. DEP-06 through DEP-12 residual-risk register

Every unresolved finding requires an executable control, named owner, monitoring method, due date, expiry date, and suspension trigger. Unknown artifact identity, ambiguous replay state, unverified installed Elixir readiness, secret leakage, and uncontrolled identity drift cannot be conditionally approved.

| ID | Finding | Residual risk | Compensating control | Owner/control ID | Monitor/evidence | Due date | Expiry date | Suspension trigger | Status |
|---|---|---|---|---|---|---|---|---|---|
| DEP-06 | Kernel/procfs/namespace/`SO_PEERCRED` host behavior | `{{RISK}}` | `{{EXECUTABLE_CONTROL}}` | `{{OWNER}}` | `{{MONITOR_REFERENCE}}` | `{{DATE}}` | `{{DATE}}` | `{{TRIGGER}}` | `OPEN/CLOSED/ACCEPTED` |
| DEP-07 | Signed manifest, installed binding, integrity monitoring, privileged changes | `{{RISK}}` | `{{EXECUTABLE_CONTROL}}` | `{{OWNER}}` | `{{MONITOR_REFERENCE}}` | `{{DATE}}` | `{{DATE}}` | `{{TRIGGER}}` | `OPEN/CLOSED/ACCEPTED` |
| DEP-08 | Target-host rollback drill | `{{RISK}}` | `{{EXECUTABLE_CONTROL}}` | `{{OWNER}}` | `{{MONITOR_REFERENCE}}` | `{{DATE}}` | `{{DATE}}` | `{{TRIGGER}}` | `OPEN/CLOSED/ACCEPTED` |
| DEP-09 | Installed Elixir health exchange as readiness authority | `{{RISK}}` | `{{EXECUTABLE_CONTROL}}` | `{{OWNER}}` | `{{MONITOR_REFERENCE}}` | `{{DATE}}` | `{{DATE}}` | `{{TRIGGER}}` | `OPEN/CLOSED/ACCEPTED` |
| DEP-10 | Logging, redaction, retention, and access control | `{{RISK}}` | `{{EXECUTABLE_CONTROL}}` | `{{OWNER}}` | `{{MONITOR_REFERENCE}}` | `{{DATE}}` | `{{DATE}}` | `{{TRIGGER}}` | `OPEN/CLOSED/ACCEPTED` |
| DEP-11 | Exact runtime hardening compatibility | `{{RISK}}` | `{{EXECUTABLE_CONTROL}}` | `{{OWNER}}` | `{{MONITOR_REFERENCE}}` | `{{DATE}}` | `{{DATE}}` | `{{TRIGGER}}` | `OPEN/CLOSED/ACCEPTED` |
| DEP-12 | Compose separation and production-node distinction | `{{RISK}}` | `{{EXECUTABLE_CONTROL}}` | `{{OWNER}}` | `{{MONITOR_REFERENCE}}` | `{{DATE}}` | `{{DATE}}` | `{{TRIGGER}}` | `OPEN/CLOSED/ACCEPTED` |

## 10. Evidence file digest inventory

One row is required for every file in the restricted evidence directory. Do not include a directory digest in place of individual file digests.

| Sequence | Evidence path relative to evidence root | Type | Owner:group | Mode | Size bytes | SHA-256 | Captured UTC | Source command/reference | Secret scan | Reviewer | Accepted |
|---:|---|---|---|---:|---:|---|---|---|---|---|---|
| 001 | `{{RELATIVE_PATH}}` | `metadata/hash/status` | `{{OWNER}}` | `{{MODE}}` | `{{SIZE}}` | `{{64_HEX_SHA256}}` | `{{TIMESTAMP}}` | `{{REFERENCE}}` | `PASS/FAIL` | `{{REVIEWER}}` | `[ ]` |
| 002 | `{{RELATIVE_PATH}}` | `metadata/hash/status` | `{{OWNER}}` | `{{MODE}}` | `{{SIZE}}` | `{{64_HEX_SHA256}}` | `{{TIMESTAMP}}` | `{{REFERENCE}}` | `PASS/FAIL` | `{{REVIEWER}}` | `[ ]` |
| 003 | `{{RELATIVE_PATH}}` | `metadata/hash/status` | `{{OWNER}}` | `{{MODE}}` | `{{SIZE}}` | `{{64_HEX_SHA256}}` | `{{TIMESTAMP}}` | `{{REFERENCE}}` | `PASS/FAIL` | `{{REVIEWER}}` | `[ ]` |

```text
evidence_file_count={{INTEGER}}
evidence_index_created_at_utc={{TIMESTAMP}}
evidence_index_sha256={{64_HEX_SHA256}}
evidence_index_immutable_after={{TIMESTAMP}}
unexpected_files=NONE/LIST_REFERENCE
secret_scan_result=PASS/FAIL
```

## 11. SHA-256 validation rules

Use SHA-256 in lowercase hexadecimal with exactly 64 characters. Hash the exact bytes of the file. Do not hash a display rendering, decompressed interpretation, or copied text representation.

Validate each digest field:

```sh
sha256sum --check evidence-index.sha256
```

The checksum file must use normalized records in this form:

```text
<64-lowercase-hex-digest>  <relative-path>
```

Generate a restricted inventory from the evidence root without following symlinks:

```sh
cd "$EVIDENCE_DIR"
find . -xdev -type f -print0 \
  | sort -z \
  | xargs -0 sha256sum > evidence-index.sha256
```

Review the inventory before accepting it:

```sh
awk '
  length($1) != 64 || $1 !~ /^[0-9a-f]+$/ || $2 !~ /^\.\// {
    print "invalid checksum record: " $0 > "/dev/stderr"
    bad=1
  }
  END { exit bad }
' evidence-index.sha256

sha256sum --check evidence-index.sha256
```

Confirm every indexed file remains a regular file and has not become a symlink:

```sh
while IFS= read -r -d '' path; do
  test -f "$path" || { echo "FAIL non-regular evidence path: $path"; exit 1; }
  test ! -L "$path" || { echo "FAIL symlinked evidence path: $path"; exit 1; }
done < <(find . -xdev -type f -print0)
```

Hash the signed manifest, detached signature, installed artifacts, rendered units, collector outputs, rollback evidence, and this index separately. A directory hash alone does not replace per-file hashes.

After indexing, do not alter, reorder, overwrite, or regenerate evidence files. If any evidence changes, create a new release-specific evidence directory and index.

## 12. Review and authorization record

```text
wallet_core_owner_decision=APPROVED/REJECTED
wallet_core_owner_reference={{REFERENCE}}
wallet_core_owner_timestamp_utc={{TIMESTAMP}}
operations_owner_decision=APPROVED/REJECTED
operations_owner_reference={{REFERENCE}}
operations_owner_timestamp_utc={{TIMESTAMP}}
independent_security_verdict=APPROVED/CONDITIONALLY_APPROVED/REJECTED
independent_security_review_reference={{REFERENCE}}
independent_security_review_sha256={{64_HEX_SHA256}}
independent_security_reviewer_timestamp_utc={{TIMESTAMP}}
administrator_authorization=AUTHORIZED/CONDITIONALLY_AUTHORIZED/NOT_AUTHORIZED
administrator_authorization_reference={{REFERENCE}}
administrator_timestamp_utc={{TIMESTAMP}}
final_release_verdict=APPROVED/CONDITIONALLY_APPROVED/REJECTED
```

The final release verdict remains `PRODUCTION RELEASE NOT AUTHORIZED` until all mandatory evidence is complete, DEP-01 through DEP-05 are closed, DEP-06 through DEP-12 are closed or formally accepted with valid controls, the independent security verdict is recorded, and the administrator records separate authorization.
