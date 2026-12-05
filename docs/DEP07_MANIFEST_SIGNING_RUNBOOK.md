# DEP-07 Signed Release Manifest Runbook

**Status:** Target-host procedure template; not release authorization.

This runbook creates the signed manifest required for DEP-07 artifact-integrity evidence. It assumes an approved canonicalizer, signing service, and public verification identity already exist. It does not define a cryptographic scheme or invent a signing backend.

The release-signing private key must remain inside the approved HSM, KMS, or signing service. Never copy it to the target host, repository, shell variable, manifest directory, or evidence bundle.

## 1. Preconditions

Run as root on the approved target host or release builder:

```sh
set -Eeuo pipefail
umask 077

export RELEASE_ID='{{RELEASE_ID}}'
export APPROVED_COMMIT='{{40_HEX_APPROVED_MAIN_COMMIT}}'
export EVIDENCE_ROOT="/root/wall3t-release-evidence/${RELEASE_ID}"
export TEMPLATE='/opt/wall3t/release-source/docs/SIGNED_RELEASE_MANIFEST.template.yaml'
export MANIFEST="$EVIDENCE_ROOT/SIGNED_RELEASE_MANIFEST.yaml"
export CANONICAL="$EVIDENCE_ROOT/SIGNED_RELEASE_MANIFEST.c14n"
export SIGNATURE="$EVIDENCE_ROOT/SIGNED_RELEASE_MANIFEST.yaml.sig"

install -d -o root -g root -m 0700 "$EVIDENCE_ROOT"

for command in wall3t-manifest-render wall3t-manifest-c14n wall3t-release-sign wall3t-release-verify sha256sum systemd-analyze; do
  command -v "$command" >/dev/null || {
    echo "FAIL: approved command not installed: $command" >&2
    exit 1
  }
done

test -f "$TEMPLATE" || { echo 'FAIL: manifest template missing' >&2; exit 1; }
```

The commands above must fail before rendering if the approved canonicalizer or signing wrapper is unavailable. Do not replace them with an ad hoc YAML serializer or a shell-based signature approximation.

## 2. Capture public target-host release inputs

```sh
id wall3t-core > "$EVIDENCE_ROOT/id-wall3t-core.txt"
id wall3t-orchestrator > "$EVIDENCE_ROOT/id-wall3t-orchestrator.txt"
getent group wall3t-ipc > "$EVIDENCE_ROOT/getent-wall3t-ipc.txt"

CORE_UID="$(id -u wall3t-core)"
ORCHESTRATOR_UID="$(id -u wall3t-orchestrator)"
IPC_GID="$(getent group wall3t-ipc | cut -d: -f3)"

printf '%s\n' \
  "CORE_UID=$CORE_UID" \
  "ORCHESTRATOR_UID=$ORCHESTRATOR_UID" \
  "IPC_GID=$IPC_GID" \
  > "$EVIDENCE_ROOT/numeric-identities.env"

printf '%s\n' \
  "host=$(hostname --fqdn 2>/dev/null || hostname)" \
  "captured_at_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  "kernel=$(uname -r)" \
  "systemd=$(systemd --version | head -n1)" \
  > "$EVIDENCE_ROOT/target-host-context.txt"
```

## 3. Hash exact installed artifacts

```sh
sha256sum \
  /usr/lib/wall3t/wallet_core_socket \
  /etc/systemd/system/wall3t-wallet-core.socket \
  /etc/systemd/system/wall3t-wallet-core.service \
  /etc/systemd/system/wall3t-orchestrator.service \
  /usr/lib/wall3t/wallet-core-readiness \
  /etc/tmpfiles.d/wall3t.conf \
  /etc/wall3t/wallet-core.env \
  /etc/wall3t/orchestrator.env \
  > "$EVIDENCE_ROOT/installed-artifact-hashes.txt"

tar --sort=name --mtime='UTC 1970-01-01' \
  --owner=0 --group=0 --numeric-owner \
  -C /opt/wall3t -cf - orchestrator \
  | sha256sum > "$EVIDENCE_ROOT/orchestrator-tree.sha256"

stat -c '%F %U:%G %a %n' \
  /usr/lib/wall3t/wallet_core_socket \
  /opt/wall3t/orchestrator \
  /etc/systemd/system/wall3t-wallet-core.socket \
  /etc/systemd/system/wall3t-wallet-core.service \
  /etc/systemd/system/wall3t-orchestrator.service \
  /usr/lib/wall3t/wallet-core-readiness \
  /etc/tmpfiles.d/wall3t.conf \
  /etc/wall3t/wallet-core.env \
  /etc/wall3t/orchestrator.env \
  > "$EVIDENCE_ROOT/installed-artifact-metadata.txt"
```

## 4. Verify rendered units and target-host configuration

```sh
systemctl daemon-reload
systemd-analyze verify \
  /etc/systemd/system/wall3t-wallet-core.socket \
  /etc/systemd/system/wall3t-wallet-core.service \
  /etc/systemd/system/wall3t-orchestrator.service \
  > "$EVIDENCE_ROOT/systemd-analyze-verify.txt" 2>&1

systemctl cat \
  wall3t-wallet-core.socket \
  wall3t-wallet-core.service \
  wall3t-orchestrator.service \
  > "$EVIDENCE_ROOT/rendered-units.txt"

if grep -RInE '<[^>]+>|__+|REPLACE|CHANGE_ME|/path/to|example\.com|\{\{[^}]+\}\}' \
  /etc/systemd/system/wall3t-wallet-core.socket \
  /etc/systemd/system/wall3t-wallet-core.service \
  /etc/systemd/system/wall3t-orchestrator.service \
  /etc/tmpfiles.d/wall3t.conf \
  /etc/wall3t; then
  echo 'FAIL: unresolved deployment placeholder' >&2
  exit 1
fi
```

## 5. Create public manifest values

Create `manifest-values.json` through the approved release process. It must contain public metadata only:

```text
manifest ID
release version
approved commit
builder identity
build timestamps
Rust toolchain
Elixir/OTP versions
OS image, kernel, systemd versions
numeric target-host identities
artifact paths, hashes, owners, groups, modes
public signing-key ID and fingerprint
evidence references
```

It must not contain private keys, mnemonics, bearer tokens, RPC passwords, signer handles, or authenticated payloads.

## 6. Render and validate the manifest

```sh
export VALUES="$EVIDENCE_ROOT/manifest-values.json"
test -f "$VALUES"

wall3t-manifest-render \
  --template "$TEMPLATE" \
  --values "$VALUES" \
  --output "$MANIFEST"

if grep -nE '\{\{[^}]+\}\}' "$MANIFEST"; then
  echo 'FAIL: unresolved manifest placeholder' >&2
  exit 1
fi

if grep -nEi \
  'BEGIN .*PRIVATE KEY|mnemonic|seed phrase|bearer[[:space:]]+token|rpc[_-]?password|signer[_-]?handle' \
  "$MANIFEST"; then
  echo 'FAIL: prohibited secret-shaped content in manifest' >&2
  exit 1
fi
```

## 7. Canonicalize and calculate signed payload digest

The schema requires the approved `yaml-canonical-form-v1` process. The signature payload must exclude the signature block exactly as defined by the approved canonicalizer.

```sh
wall3t-manifest-c14n \
  --schema wall3t.release-manifest.v1 \
  --exclude-signature-block \
  --input "$MANIFEST" \
  --output "$CANONICAL"

sha256sum "$CANONICAL" > "$EVIDENCE_ROOT/signed-payload.sha256"
```

Populate the manifest’s `signature.signed_payload_sha256` field from the resulting digest using the approved manifest update tool. Do not edit the signed payload with a generic text editor after canonicalization.

Then repeat canonicalization and digest calculation:

```sh
wall3t-manifest-c14n \
  --schema wall3t.release-manifest.v1 \
  --exclude-signature-block \
  --input "$MANIFEST" \
  --output "$CANONICAL"
sha256sum "$CANONICAL" > "$EVIDENCE_ROOT/signed-payload.sha256"
```

## 8. Sign through the approved HSM/KMS wrapper

The key reference is a non-secret identifier. It is not a private key value.

```sh
export SIGNING_KEY_REF='{{APPROVED_HSM_OR_KMS_KEY_REFERENCE}}'
export SIGNING_KEY_ID='{{PUBLIC_SIGNING_KEY_ID}}'
export SIGNING_KEY_FINGERPRINT='{{PUBLIC_KEY_FINGERPRINT}}'

wall3t-release-sign \
  --key-ref "$SIGNING_KEY_REF" \
  --key-id "$SIGNING_KEY_ID" \
  --key-fingerprint "$SIGNING_KEY_FINGERPRINT" \
  --input "$CANONICAL" \
  --output "$SIGNATURE"

chmod 0640 "$SIGNATURE"
sha256sum "$SIGNATURE" > "$EVIDENCE_ROOT/signature.sha256"
```

The private key must never appear in process arguments, shell history, environment variables, standard output, evidence files, or the target filesystem.

## 9. Verify signature and installed artifact binding

```sh
wall3t-release-verify \
  --manifest "$MANIFEST" \
  --signature "$SIGNATURE" \
  --public-key-id "$SIGNING_KEY_ID" \
  --public-key-fingerprint "$SIGNING_KEY_FINGERPRINT" \
  --target-root / \
  --require-no-placeholders \
  --require-installed-hash-match \
  --require-owner-mode-match \
  --require-systemd-analyze-pass \
  > "$EVIDENCE_ROOT/manifest-verification.txt"
```

Required result:

```text
signature verification: PASS
canonical payload digest: PASS
installed artifact hashes: PASS
ownership and modes: PASS
rendered units: PASS
no unresolved placeholders: PASS
```

Any failure blocks DEP-07.

## 10. Evidence checklist

- [ ] Manifest has no unresolved placeholders.
- [ ] Manifest commit matches the approved immutable commit.
- [ ] All installed hashes match the manifest.
- [ ] Ownership and modes match the manifest.
- [ ] `systemd-analyze verify` passes.
- [ ] Signature verifies against canonical bytes.
- [ ] Public signing-key ID and fingerprint match the approved record.
- [ ] Release directories are restricted.
- [ ] File-integrity monitoring is active or compensating controls are approved.
- [ ] Privileged-change auditing is active.
- [ ] No private or authenticated material is present.
- [ ] Independent security reviewer receives the complete evidence bundle.

The signing commands above are intentionally wrappers around an approved signer and canonicalizer. If those tools do not exist, stop. Do not substitute an unreviewed signing method for DEP-07 closure.
