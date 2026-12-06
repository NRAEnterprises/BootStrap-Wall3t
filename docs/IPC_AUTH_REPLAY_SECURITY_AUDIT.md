# Unix Peer Authorization and Replay Protection Security Audit

**Project:** BootStrap Wall3t  
**Review date:** 2026-12-06  
**Reviewed commit:** `9597506` (`main`)  
**Scope:** Rust Unix IPC peer authorization, systemd socket activation and declared `ListenStream`, authenticated BWAU replay protection, staging and regression evidence.

## Executive verdict

The local Unix IPC boundary is strongly fail-closed for the reviewed controls. The wallet-core endpoint checks peer credentials before reading application frames, requires an explicit typed production profile, validates supplementary-group membership for production peers, consumes exactly one systemd-activated FD 3, and now binds the inherited descriptor directly to the configured pathname using the kernel-reported Unix socket address. Authenticated application requests are decoded and signature-verified before their replay nonce is atomically consumed into a durable journal. A repeated valid envelope is returned as an explicit `ERR replay:` response and remains denied after process restart.

This review does **not** approve production deployment. The target host still needs installation-specific artifact paths, numeric identity inventory, actual Elixir release verification, replay backup/restore evidence, signed artifact controls, host policy validation, and independent security approval. The local sandbox evidence demonstrates implementation behavior, not production-host certification.

## Reviewed components

| Component | Review focus |
|---|---|
| `rust/wallet-core/src/ipc.rs` | Typed IPC profile, UID/GID checks, supplementary-group attestation, fail-closed peer errors |
| `rust/wallet-core/src/bin/wallet_core_socket.rs` | FD 3 activation, descriptor pathname binding, authorization-before-frame ordering, BWAU dispatch and replay errors |
| `rust/wallet-core/src/replay.rs` | Signature-before-consumption ordering, durable nonce journal, duplicate denial, corruption handling |
| `deploy/systemd/wall3t-wallet-core.socket` | `ListenStream`, socket ownership, mode, accept model, service association |
| `deploy/systemd/wall3t-wallet-core.service` | FD 3 lifecycle, executable paths, readiness sequencing, service hardening |
| `deploy/systemd/wall3t-orchestrator.service` | External Rust lifecycle and orchestrator dependency ordering |
| `deploy/tmpfiles.d/wall3t.conf` | Root-owned runtime directory and replay-state layout |
| `tools/test_systemd_socket_activation.sh` | Disposable systemd activation, authorized request, replay denial, unauthorized peer |
| `tools/test_systemd_rollback_drill.sh` | Failed candidate rejection, journal preservation, replay denial after rollback |
| `tools/test_ipc_transport_faults.sh` | Timeout, disconnect, path substitution, bounded transport, saturation, restart and log hygiene |

## Control analysis

### Unix peer authorization

The production profile is parsed only in the form:

```text
production:<expected-peer-uid>:<expected-ipc-gid>
```

Unknown, incomplete, or extra-component profiles are rejected. In production, unavailable peer attestation fails closed. The endpoint obtains Unix peer credentials and compares the peer UID exactly. The effective or primary GID must match the configured IPC GID, or the implementation must positively attest that the configured GID is present in the peer's supplementary groups.

Authorization occurs after read/write deadlines are configured but before `read_frame_limited` and before BWAU decoding. An unauthorized client therefore cannot cause application parsing, signature verification, replay-state access, or policy execution. The endpoint may return a bounded `ERR peer:...` response, but it does not expose OS paths, credentials, payloads, or secrets.

The production profile deliberately differs from development behavior. Development can use the current process identity for local tests, while production requires explicit numeric identity metadata and available peer attestation. There is no silent fallback from a malformed production profile to development.

### Descriptor and pathname binding

The production socket unit declares:

```ini
ListenStream=/run/wall3t/wallet-core/wallet-core.sock
SocketUser=wall3t-core
SocketGroup=wall3t-ipc
SocketMode=0660
Accept=no
Service=wall3t-wallet-core.service
```

Systemd creates the socket and transfers exactly one listener as FD 3. Rust requires matching `LISTEN_PID` and `LISTEN_FDS=1`, converts only FD 3, confirms it is a Unix listener, and now compares `UnixListener::local_addr().as_pathname()` with the configured pathname. Abstract, unnamed, and mismatched descriptors are rejected before filesystem metadata validation.

The subsequent metadata validation remains important: the expected path must be a non-symlink Unix socket with the approved owner, group, mode, and safe parent components. Rust does not bind, unlink, chmod, or replace the systemd-created path in activation mode.

This closes the previous descriptor-to-path gap. The remaining trust assumption is the systemd/root boundary: a compromised service manager or privileged operator can replace the unit, binary, environment, or socket configuration. That residual risk requires signed release manifests, root-only unit paths, file-integrity monitoring, and privileged-change auditing.

### BWAU authentication and replay ordering

Application requests take this sequence:

```text
peer authorization
  -> bounded frame read
  -> AuthenticatedEnvelope::decode
  -> signature, key, context, and expiry verification
  -> durable nonce consumption
  -> application result
```

`PersistentNonceRegistry::verify_and_consume` verifies the authenticated envelope before consuming its nonce. The replay key includes signer, key ID, and a 16-byte nonce. This prevents a nonce accepted under one signer or key ID from silently becoming a valid replay in another domain.

The nonce registry uses a bounded persistent format with magic and version fields. A write clones and prunes expired state, rejects zero or duplicate nonces, enforces the maximum entry count, serializes the new state, writes a temporary file, calls `sync_all`, and atomically renames the temporary file into place. Corrupt or truncated registry state fails during startup rather than being silently repaired or reset.

A failed signature or malformed authenticated envelope does not consume a nonce. A repeated valid envelope returns:

```text
ERR replay:authenticated envelope nonce was already consumed
```

The exact error prefix is now required by the disposable systemd staging harness. This distinguishes replay denial from generic transport, peer, or decode errors.

### Health/application separation

The HREQ/HCHL/HACK/HOK health path is selected after peer authorization but before BWAU decoding. Health requests do not enter the replay registry and do not consume application nonces. Readiness requires the exact state bitset `0x1F` and protocol epoch at least 1 in the Elixir lifecycle gate.

Health success proves transport and wallet-core readiness only. It does not authorize an application envelope, prove that a particular BWAU is valid, or bypass replay checks.

## Systemd configuration inspection

### Socket unit

`deploy/systemd/wall3t-wallet-core.socket` declares the expected production endpoint:

```text
/run/wall3t/wallet-core/wallet-core.sock
```

The socket is non-accepting (`Accept=no`), uses mode `0660`, assigns ownership to `wall3t-core:wall3t-ipc`, removes the node when stopped, and explicitly associates the listener with `wall3t-wallet-core.service`.

### Wallet-core service

`deploy/systemd/wall3t-wallet-core.service` passes the same absolute socket pathname as the first executable argument while relying on systemd to provide FD 3. It uses the dedicated `wall3t-core:wall3t-ipc` identity, root-owned environment configuration, a separate replay-state directory, `NoNewPrivileges`, filesystem protection, `AF_UNIX` restriction, and `ReadWritePaths` limited to wallet-core state.

The service ordering is socket → wallet-core → orchestrator. The readiness helper is run from `ExecStartPost`, while the actual Elixir release is expected to perform the authenticated health exchange before declaring its management plane ready.

### Orchestrator service

`wall3t-orchestrator.service` requires and binds to wallet-core, runs as `wall3t-orchestrator:wall3t-ipc`, sets `WALL3T_RUST_SERVICE_EXTERNAL=1`, and points `WALL3T_SOCKET_PATH` at the same declared socket path. Its comments correctly prohibit the Elixir application from starting a second wallet-core process in external lifecycle mode.

### Runtime directories

`deploy/tmpfiles.d/wall3t.conf` declares:

```text
d /run/wall3t 0750 root wall3t-ipc -
d /run/wall3t/wallet-core 2750 root wall3t-ipc -
d /var/lib/wall3t 0750 root wall3t-core -
d /var/lib/wall3t/wallet-core 0700 wall3t-core wall3t-core -
```

The socket parent is root-owned and not writable by wallet-core or the IPC group, leaving systemd as the socket-node creator. Replay state is outside the socket directory and writable only by wallet-core.

## Test evidence

### Passing checks

- `cargo test --all-targets`: **66 tests passed**
  - 54 library tests
  - 3 socket-endpoint tests
  - 9 integration tests
- `cargo fmt --all -- --check`: **passed**
- `cargo clippy --all-targets -- -D warnings`: **passed**
- `tools/test_split_account_ipc.sh`: **passed**
- `tools/test_systemd_rollback_drill.sh`: **passed**
- `tools/test_systemd_socket_activation.sh`: **passed**
  - metadata readiness
  - inherited FD 3
  - authorized health and BWAU
  - exact replay-denial assertion
  - unauthorized same-group attacker rejection
- `tools/test_ipc_transport_faults.sh`: timeout, disconnect, path-substitution, and bounded transport phases passed before its Elixir-dependent phase.
- The direct pathname-binding unit test passed for both matching and mismatched expected paths.

The systemd staging run reported the expected disposable result:

```text
wallet-core metadata readiness: PASS
systemd socket activation staging: PASS
```

The rollback drill preserved the replay journal and continued to deny the previously consumed nonce after the failed candidate was withdrawn and the previous release was restored.

### Unavailable checks

The sandbox does not contain `mix` or `elixir`. Consequently, these Elixir-dependent checks could not execute:

- `mix test`
- `tools/test_ipc_profiles.sh` after its Rust phase
- `tools/test_ipc_transport_faults.sh` after its transport phase
- `tools/test_elixir_rust_socket.sh`
- `tools/test_socket_restart_recovery.sh`

`pytest` is also not installed, so Python prototype/fixture tests were not runnable. These are environment limitations, not passing results, and must be rerun in a complete CI or release environment.

Standalone `systemd-analyze verify` reports missing installation-specific executable paths for `/usr/lib/wall3t/wallet_core_socket`, `/usr/lib/wall3t/wallet-core-readiness`, and `/opt/wall3t/orchestrator/bin/wall3t_orchestrator`. This is expected for an uninstalled source checkout and confirms that target-host rendering remains a release gate. The disposable staging harness installs temporary equivalents and passes.

## Findings and disposition

| ID | Severity | Finding | Disposition |
|---|---|---|---|
| IPC-AUTH-01 | High | Numeric UID/GID and supplementary-group values remain deployment inputs rather than immutable host inventory. | Open. Record `id`/`getent` output, lock identities, and verify drift at deployment and boot. |
| IPC-AUTH-02 | High | The actual installed Elixir release and its external-lifecycle readiness path were not executable in this sandbox. | Open. Run the installed release as `wall3t-orchestrator` and prove health gating and failure propagation. |
| IPC-REPLAY-01 | High | Replay state is local-file based; target-host backup, restore, and filesystem-failure evidence is still required. | Open. Run atomic backup/restore and rollback drills with journal hashes and readiness refusal on ambiguity. |
| IPC-REPLAY-02 | Medium | The staging script now distinguishes replay denial, but the full Elixir-driven socket E2E could not run without Mix. | Open verification gate. Rerun in complete CI/release environment. |
| IPC-SYS-01 | Medium | Standalone unit verification cannot resolve installation-specific executable paths in the source checkout. | Expected source-checkout limitation; close only with target-host rendered-unit verification and artifact hashes. |
| IPC-SYS-02 | Medium | A privileged systemd/root compromise defeats local IPC and filesystem controls. | Residual risk. Require signed artifacts, restricted release directories, integrity monitoring, and privileged-change audit. |
| IPC-LOG-01 | Low | Sandbox staging and fault tests check secret-free behavior, but target-host journal and crash-dump policy is not independently evidenced. | Open operational gate. Define retention, access, redaction, export, and destruction controls. |

## Acceptance recommendation

Accept the reviewed implementation changes for continued development and merge through the repository PR workflow. Do not mark the wallet-core IPC as production-approved until the open findings involving target-host identities, installed Elixir readiness, replay backup/restore, installation paths, artifact integrity, host policy, and independent review have been closed or formally accepted with compensating controls.
