# DEP-07 Canonical Release Manifest and HSM Signing Specification

**Status:** Target-host/release-builder specification; not release authorization  
**Scope:** BootStrap Wall3t production-candidate artifacts, provenance, manifest canonicalization, HSM/KMS signing, verification, and evidence handoff  
**Normative language:** **MUST**, **MUST NOT**, **SHOULD**, and **MAY** are normative.

## 1. Security objective

DEP-07 proves that the source, build, target-host configuration, installed artifacts, and approval record are the exact objects reviewed for release. A valid signature over the wrong or incomplete manifest is not sufficient. The signed manifest therefore binds the immutable source commit, clean build inputs, target-host identities, rendered service configuration, exact installed bytes, ownership and modes, public signing identity, and the independent-review record.

The signing private key MUST remain inside the approved HSM, KMS, or signing service. It MUST NOT be copied to the target host, repository, shell variable, process argument, environment file, manifest directory, or evidence bundle.

## 2. Roles and trust boundaries

- **Release builder:** creates a clean checkout and public manifest values; cannot extract the signing key.
- **Target-host operator:** captures installed paths, identities, units, hashes, and runtime evidence as root during an approved maintenance window.
- **Signing service/HSM:** performs the signature operation and returns only the detached signature and public key metadata permitted by policy.
- **Verifier:** independently verifies canonical bytes, signature, artifact hashes, ownership/modes, and unit assertions.
- **Independent security reviewer:** receives the complete evidence bundle and records `APPROVED`, `CONDITIONALLY APPROVED`, or `REJECTED`.
- **Administrator:** separately authorizes or rejects the release after reviewing the owner and security decisions.

No single person SHOULD both produce the release evidence and be the sole independent approver.

## 3. Manifest schema requirements

The manifest MUST validate as `wall3t.release-manifest.v1` and MUST be rendered from `docs/SIGNED_RELEASE_MANIFEST.template.yaml` using the approved renderer. It MUST contain:

### 3.1 Release identity

- Manifest ID
- Release name and version
- Release channel
- Creation timestamp in UTC
- Approved immutable 40-hex `main` commit
- Repository remote and branch
- Clean-checkout and submodule verification results

### 3.2 Build provenance

- Immutable builder identity
- Build start and finish timestamps
- Exact Rust toolchain
- Exact Elixir and OTP versions
- OS image identifier and digest
- Kernel release/build ID
- systemd version
- Build-log SHA-256
- SBOM path and SHA-256
- Source-archive SHA-256
- Reproducibility result, or an explicit statement that reproducibility is not claimed

### 3.3 Target-host identity

- Target hostname or asset ID
- Numeric `wall3t-core` UID/GID
- Numeric `wall3t-orchestrator` UID/GID
- Numeric `wall3t-ipc` GID
- Release-operator account and UID
- SHA-256 of the restricted identity inventory
- Evidence reference for the inventory
- Exact production profile: `production:<ORCHESTRATOR_UID>:<IPC_GID>`

Names alone MUST NOT be accepted as identity evidence.

### 3.4 Artifact inventory

The manifest MUST list each exact installed artifact with:

- Stable artifact ID
- Kind
- Absolute target-host path
- SHA-256 of exact installed bytes
- Owner
- Group
- Mode
- Integrity-monitoring or immutability status

At minimum, the inventory MUST include:

- Rust wallet-core executable
- Elixir orchestrator release tree or normalized release archive
- Wallet-core socket unit
- Wallet-core service unit
- Orchestrator service unit
- Readiness probe
- tmpfiles rule
- Wallet-core environment template
- Orchestrator environment template
- Production release checklist

The Elixir tree hash MUST be deterministic: sorted entries, fixed timestamp policy, numeric owner/group, and no untracked/generated files.

### 3.5 Rendered-unit assertions

The manifest MUST assert:

- No unresolved placeholders
- `systemd-analyze verify` passes
- Wallet-core and orchestrator executable paths match the manifest
- Environment-file paths match the manifest
- Socket path is `/run/wall3t/wallet-core/wallet-core.sock`
- Socket is created only by systemd
- Socket mode is `0660`
- Socket owner is `wall3t-core`
- Socket group is `wall3t-ipc`
- Exactly one inherited file descriptor is used
- The inherited descriptor is FD 3
- The production profile matches the recorded numeric identities

### 3.6 Provenance and approvals

The manifest MUST reference:

- Clean checkout evidence
- Dependency-lockfile hash
- Build logs
- Artifact hash report
- Rendered-unit report
- Target-host inventory
- Independent reviewer identity, verdict, and evidence
- Wallet-core owner decision
- Operations owner decision
- Administrator authorization or rejection

## 4. Public-only content rule

The manifest, canonical payload, detached signature, and evidence index MUST NOT contain:

- Private keys
- Mnemonics or seed phrases
- RPC passwords
- Bearer tokens
- Signer handles
- Authenticated BWAU payloads
- Private environment values
- Raw replay-journal contents

A secret-shaped-content scan MUST run before signing. A positive result is a release blocker and the affected evidence bundle MUST be quarantined for review.

## 5. Canonicalization contract

Canonicalization MUST use the approved `yaml-canonical-form-v1` implementation. The implementation MUST:

1. Parse YAML according to the approved schema.
2. Reject duplicate keys, unknown schema fields, invalid types, invalid timestamps, invalid hex lengths, invalid modes, and unresolved placeholders.
3. Normalize maps deterministically.
4. Normalize list ordering only where the schema defines a stable key; otherwise preserve the schema-defined order.
5. Normalize booleans, integers, strings, and UTC timestamps according to the schema.
6. Emit deterministic UTF-8 canonical bytes with the approved newline and encoding rules.
7. Exclude exactly the `signature` block from the signed payload.
8. Produce the same bytes on every approved builder and verifier.
9. Refuse to canonicalize a manifest containing prohibited secret-shaped content.

The signer MUST sign the canonical bytes, not the human-edited YAML file. After inserting `signature.signed_payload_sha256`, the manifest MUST be canonicalized again and the final digest MUST be compared with the recorded digest. No generic text editor may modify signed fields after the final canonicalization.

## 6. HSM/KMS signing workflow

### 6.1 Preconditions

Before signing, the release operator MUST:

1. Use an approved clean checkout.
2. Confirm the approved immutable commit and branch.
3. Capture the build, dependency, SBOM, target-host, unit, identity, and artifact evidence.
4. Confirm the approved renderer, canonicalizer, signing wrapper, and verifier are installed.
5. Confirm the public signing-key ID and fingerprint match the release-control record.
6. Confirm the signing key is active, not revoked, and authorized for production candidates.
7. Confirm the maintenance window, change ticket, release ID, and approver identities.
8. Confirm no live-chain activity or key rotation is included.

If any precondition fails, signing MUST stop.

### 6.2 Render and digest

1. Render the template from public `manifest-values.json`.
2. Reject every remaining `{{...}}` or deployment placeholder.
3. Scan the rendered manifest for prohibited secret-shaped content.
4. Canonicalize while excluding the signature block.
5. Calculate SHA-256 of the canonical bytes.
6. Insert that digest using the approved manifest update tool.
7. Canonicalize again.
8. Recalculate and confirm the digest is stable.

The canonical payload digest MUST be recorded in the manifest and in a separate evidence file.

### 6.3 HSM/KMS signature

The approved wrapper MUST accept a non-secret key reference and public key metadata, plus the canonical input and output path. The private key MUST remain in the HSM/KMS.

The wrapper MUST:

- Use an approved production key
- Enforce algorithm, key usage, and digest policy
- Return a detached signature only
- Avoid printing signed bytes or private material
- Avoid placing private material in arguments or environment variables
- Record an auditable signing event containing release ID, key ID, operator/control identity, timestamp, and result

The signature file MUST be stored with restricted ownership and mode. Its SHA-256 MUST be recorded separately.

### 6.4 Verification

The approved verifier MUST check:

- Manifest schema
- No unresolved placeholders
- Canonical payload digest
- Signature validity
- Public signing-key ID
- Public signing-key fingerprint
- Approved commit
- Installed artifact hashes
- Ownership and modes
- Rendered-unit assertions
- `systemd-analyze verify` result
- No prohibited secret-shaped content

Required result:

```text
signature verification: PASS
canonical payload digest: PASS
installed artifact hashes: PASS
ownership and modes: PASS
rendered units: PASS
no unresolved placeholders: PASS
```

Any failed check blocks DEP-07.

## 7. Required evidence bundle

The restricted evidence bundle MUST include, at minimum:

- Immutable commit reference
- Clean-checkout/build record
- Manifest YAML
- Canonical manifest bytes
- Manifest SHA-256
- Detached signature
- Signature SHA-256
- Public signing-key ID and fingerprint
- Identity inventory and hash
- Installed artifact hash report
- Installed artifact ownership/mode report
- Rendered unit report
- `systemd-analyze verify` output
- SBOM and dependency/CVE record
- File-integrity monitoring evidence
- Privileged-change audit evidence
- Target-host context
- Independent reviewer record
- Owner approvals
- Administrator decision

Evidence MUST contain metadata, hashes, statuses, and bounded error classes only. It MUST NOT contain authenticated payloads, signatures embedded as raw application data, credentials, or private material beyond the detached release signature itself.

## 8. Blocking rules

DEP-07 MUST remain open if any of the following is true:

- Manifest placeholder remains
- Commit is not the administrator-approved immutable commit
- Any installed hash differs from the manifest
- Ownership or mode differs from the manifest
- `systemd-analyze verify` fails
- Signature or canonical digest fails
- Public key metadata does not match the approved record
- Release directory is unrestricted
- Integrity monitoring or privileged-change auditing is missing
- Private or authenticated material appears in the bundle
- Independent security review has not received the complete bundle

The approved runbook tools MUST be used. An ad hoc YAML serializer, shell-based signature approximation, unsigned manifest, or manually copied hash report MUST NOT be substituted for the approved process.

## 9. Status for this repository

As of the current sandbox review, DEP-07 remains open. The repository contains the template and runbook, but no target-host signed manifest, detached signature, approved HSM/KMS execution record, installed artifact hash match, or independent review record has been produced.
