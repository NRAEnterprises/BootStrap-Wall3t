# BootStrap Wall3t — Phase 10 Release-Gate Presentation Script

**Purpose:** Present the production-hardening requirements, current evidence, unresolved blockers, and release decision criteria for the Rust wallet-core IPC endpoint and Elixir orchestrator.

**Repository baseline:** `main` at commit `6d50b80cb203d404ac095383fcab0f0ffaa2c5395`

**Status:** Review and acceptance script. This document does not authorize production deployment.

---

## Slide 1 — Phase 10 release gate

**On-slide message:** Production release requires evidence, not implementation intent.

**Speaker script:**

Phase 10 is the transition from a hardened implementation to a controlled production release. The release decision cannot rely on source code, unit syntax checks, or disposable staging alone. It requires signed provenance, target-host verification, recovery evidence, independent security review, and separate administrator authorization. The current verdict remains not production-approved until the mandatory gates are closed.

The governing principle is simple: every artifact, identity, state transition, and recovery action must be independently verifiable without exposing wallet secrets or authenticated payloads.

---

## Slide 2 — Scope and trust boundary

**On-slide message:** Rust wallet-core is the signing and policy trust boundary.

**Speaker script:**

The production scope contains four linked elements: the systemd-created Unix socket, the Rust wallet-core service, the Elixir orchestration release, and the durable replay journal. Systemd owns socket creation. Rust validates the inherited descriptor, peer credentials, authenticated envelopes, and replay state. Elixir supervises workflows but must not receive raw keys or start a second Rust endpoint.

The browser, agents, RPC providers, discovery services, and strategy inputs remain outside the signing trust boundary. They may provide typed requests or untrusted observations, but only wallet-core can authorize authenticated execution.

---

## Slide 3 — Phase 10 exit criteria

**On-slide message:** No unresolved critical blocker and no production-shaped development defaults.

**Speaker script:**

The build plan defines Phase 10 deliverables as signed or reproducible builds, hardware-backed release keys, two-person release approval, dependency and SBOM controls, fuzzing and property testing, external security review, privacy and legal review, incident response, backup and restore drills, and staged testnet or canary deployment.

The exit gate requires no unresolved critical blocker. Production configuration must not contain development secrets, open RPCs, wildcard CORS, insecure administrative endpoints, or mock transaction paths. Any unresolved critical failure blocks the affected release feature rather than being hidden behind a broader permission or a development profile.

---

## Slide 4 — Release identity and provenance

**On-slide message:** The installed bytes must be bound to an immutable release record.

**Speaker script:**

The release begins with an immutable repository commit, clean checkout, exact Rust and Elixir toolchain versions, operating-system image, kernel, systemd version, dependency inventory, and build logs. The release manifest records SHA-256 hashes for every installed artifact, not merely a source-tree copy.

The manifest covers the Rust binary, Elixir release, systemd socket and service units, readiness probe, tmpfiles rule, environment templates, and the release checklist. It also records target-host numeric identities and the exact production profile. Any unresolved placeholder, hash mismatch, unexpected path, ownership mismatch, or mode mismatch is a release blocker.

---

## Slide 5 — DEP-01: rendered paths and signed manifest

**On-slide message:** Installation-specific paths must be rendered, hashed, signed, and verified.

**Speaker script:**

DEP-01 is high severity because a valid-looking unit can start the wrong binary, wrong release, or no release at all. The target host must render all paths and compare the resulting files to the signed manifest. The manifest must reject unresolved placeholders and must bind the exact installed bytes to the approved commit.

The repository now contains a manifest template, but it is not a signed release manifest. The template is an input to release engineering, not evidence of target-host installation. Closure requires a rendered manifest, detached signature, verified public signing-key fingerprint, installed-file hashes, unit verification output, and restricted evidence retention.

---

## Slide 6 — DEP-02 and DEP-06: identity and peer authorization

**On-slide message:** Authorization depends on numeric identities and host behavior.

**Speaker script:**

DEP-02 requires immutable target-host records for the Rust UID, Elixir UID, IPC GID, and release operator. Names alone are insufficient because Linux peer authorization is numeric. The IPC group must contain only approved members, and account or group drift must trigger review.

DEP-06 extends this requirement to actual host behavior. Rust uses Linux `SO_PEERCRED` for UID and primary GID, then checks supplementary groups through `/proc/<pid>/status` when production authorization requires it. The code fails closed when peer attestation is unavailable. Source tests cover these branches, but target-host closure still requires proof that the deployed kernel, procfs policy, namespaces, and systemd behavior preserve those assumptions.

---

## Slide 7 — DEP-07: artifact and service-manager trust

**On-slide message:** Unit hardening reduces exposure; it does not prove artifact integrity.

**Speaker script:**

DEP-07 addresses the residual trust placed in root, systemd, the package manager, and release directories. The units already apply `NoNewPrivileges`, `PrivateTmp`, `ProtectSystem=strict`, `ProtectHome`, kernel and control-group protection, restricted address families, and explicit writable paths.

Those controls do not prove that a privileged actor cannot replace the binary, unit, environment file, or socket owner. Closure requires signed artifacts, measured deployment manifests, root-controlled release directories, integrity monitoring, and privileged-change audit logs. The residual root or init-system compromise must remain explicit in the threat model.

---

## Slide 8 — DEP-03 and DEP-08: replay state and rollback

**On-slide message:** Replay state is security state and must survive failed upgrades.

**Speaker script:**

The replay journal cannot be treated as a disposable cache. Before a change, operators record its cryptographic hash. A failed candidate must not alter or rewind it. The socket must be withdrawn safely, the previous approved binary and units must be restored, and a previously consumed nonce must remain rejected.

The disposable rollback harness proves those assertions in a production-shaped staging setup. It does not certify the target host. Closure requires the same drill using the installed artifacts, approved identities, target-host backup and restore procedure, monitoring, access controls, and retained evidence. Any journal mismatch or ambiguous state blocks readiness.

---

## Slide 9 — DEP-04 and DEP-09: installed Elixir readiness

**On-slide message:** The installed orchestrator health exchange is the authoritative readiness gate.

**Speaker script:**

The Elixir release must run in external Rust lifecycle mode. It must not start a second wallet-core process. Before the supervision tree reports ready, it must connect as `wall3t-orchestrator` and complete the authenticated, non-consuming exchange `HREQ → HCHL → HACK → HOK`.

The expected health response contains state flags `0x1F` and protocol epoch at least one. The exchange does not submit a BWAU request and must not mutate the replay journal. The target-host drill must prove startup failure when the socket, peer identity, challenge, response, or readiness flags are invalid. Stopping wallet-core must stop or block the orchestrator through the service dependency.

---

## Slide 10 — DEP-10 and DEP-11: evidence safety and hardening compatibility

**On-slide message:** Diagnostics must be useful without becoming a secret archive.

**Speaker script:**

DEP-10 requires a target-host policy for journald, crash dumps, coredumps, support bundles, rollback archives, CI artifacts, redaction, access control, export, retention, and destruction. Evidence should retain hashes, states, identities, bounded error classes, and timestamps, but never authenticated payloads, signatures, credentials, or private material.

DEP-11 requires the exact runtime needs of Rust and Elixir to be enumerated before any hardening restriction is weakened. Required paths, syscalls, capabilities, address families, and writable locations must be documented. Exceptions must be minimal, explicit, justified, and independently reviewed.

---

## Slide 11 — DEP-12 and deployment separation

**On-slide message:** Development Compose is not a production node deployment.

**Speaker script:**

DEP-12 prevents operators from confusing a development convenience with a production security architecture. Docker Compose remains development-only. Its loopback bindings, injected configuration, and development services do not replace systemd socket ownership, signed artifact provenance, target-host account controls, or production monitoring.

The release process must keep the Compose path clearly labeled, pin operational image digests if it is retained for development, and prevent it from being presented as a production node deployment. A separate containerized production architecture would require its own threat model and review.

---

## Slide 12 — Acceptance evidence package

**On-slide message:** Evidence must be reproducible, bounded, and independently reviewable.

**Speaker script:**

The acceptance package should contain the signed manifest and detached-signature verification, clean-checkout and build evidence, SBOM and dependency records, rendered-unit hashes, numeric identity inventory, filesystem ownership and mode checks, process-ownership output, authenticated health results, replay-journal hashes, rollback results, failure-propagation results, log-redaction results, and target-host monitoring or backup evidence.

Each result must identify the host, commit, artifact hashes, operator, time, and change ticket. Evidence must be stored in a restricted location. Secret-bearing artifacts must be rejected, redacted, or destroyed according to the approved retention policy.

---

## Slide 13 — Independent review and two-person authorization

**On-slide message:** Implementation approval and deployment approval are separate decisions.

**Speaker script:**

The independent security reviewer must not be the implementer or deployment operator. The reviewer evaluates the source diff, build provenance, rendered units, environment injection, filesystem controls, peer authorization, replay persistence, rollback evidence, logging policy, and residual threat model.

The security verdict is recorded separately from the administrator’s final release authorization. A conditional approval must identify each compensating control, owner, expiry date, and operational monitoring requirement. No production claim may rely solely on unit syntax checks, local tests, or sandbox staging.

---

## Slide 14 — Current assessment and release decision

**On-slide message:** Current decision: do not release.

**Speaker script:**

The current implementation has strong local controls and useful staging evidence. The source-level peer authorization, authenticated envelope boundary, replay handling, systemd socket activation, health separation, and rollback assertions are material progress.

However, DEP-01 through DEP-05 remain release blockers. DEP-06 through DEP-12 require closure or formally approved compensating controls. The current sandbox verification found only the manifest template, no signed manifest, no detached signature, and no target-host installed artifacts. Therefore, source-reference hashes cannot be substituted for target-host certification.

The correct decision is to keep production disabled, complete target-host evidence, obtain independent approval, and then record administrator authorization separately.

---

## Slide 15 — Closure sequence

**On-slide message:** Close gates in order; never broaden permissions to bypass a failed gate.

**Speaker script:**

The closure sequence is: render and sign the release manifest; verify target-host identities and artifacts; validate kernel and procfs assumptions; run the installed Elixir readiness drill; complete backup, restore, and rollback testing; finalize logging and evidence controls; review exact service hardening requirements; obtain independent security approval; and only then authorize a staged release.

Any path mismatch, identity drift, readiness failure, replay mismatch, missing signature, secret-bearing log, process duplication, or missing approval remains a deployment failure. It is not a reason to use the development profile, broaden permissions, disable peer checks, or reset replay state.

**Closing line:** Decentralize trust, verify everything, and let the code speak.
