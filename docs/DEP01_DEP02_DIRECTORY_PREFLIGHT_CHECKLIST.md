# DEP-01/DEP-02 directory-preflight checklist

Use this checklist on the approved staging host during an authorized maintenance window. Run the checks as `root` from the approved, clean release checkout. Record command output and evidence references in the staging change record.

The final evidence directory must not exist before the collector runs. The collector creates it atomically with owner `root:root` and mode `0700`.

## Release and host record

Record these values before execution:

- [ ] Staging host asset ID: `____________________________`
- [ ] Hostname and FQDN: `____________________________`
- [ ] Release ID: `____________________________`
- [ ] Approved commit: `____________________________`
- [ ] Collector SHA-256: `____________________________`
- [ ] Operator: `____________________________`
- [ ] Change ticket: `____________________________`
- [ ] Maintenance window UTC: `____________________________`
- [ ] Evidence parent: `____________________________`
- [ ] Evidence directory: `____________________________`

## Preconditions

- [ ] Confirm the host is the approved staging host.
- [ ] Confirm the shell is running as root.
- [ ] Confirm no live-chain activity or financial execution is part of this procedure.
- [ ] Confirm the release checkout is clean.
- [ ] Confirm the evidence filesystem is local and approved for restricted evidence.
- [ ] Confirm the evidence parent already exists.
- [ ] Do not place evidence inside the source checkout.
- [ ] Do not copy private keys, credentials, authenticated payloads, or replay-journal contents into the evidence directory.

```sh
set -Eeuo pipefail

cd /opt/wall3t/release-source

test "$EUID" -eq 0
test -d .git

git status --porcelain=v1
test -z "$(git status --porcelain=v1)"
```

## Define the release-specific paths

Use a new release-specific final directory. Do not reuse a previous evidence directory.

```sh
export RELEASE_ID='{{release-id}}'
export EVIDENCE_PARENT="/root/wall3t-release-evidence/$RELEASE_ID"
export EVIDENCE_DIR="$EVIDENCE_PARENT/dep01-dep02"

printf 'release_id=%s\n' "$RELEASE_ID"
printf 'evidence_parent=%s\n' "$EVIDENCE_PARENT"
printf 'evidence_dir=%s\n' "$EVIDENCE_DIR"
```

## Validate the evidence parent

The collector requires an existing parent. Stop if any check fails.

```sh
test -d "$EVIDENCE_PARENT"
test ! -L "$EVIDENCE_PARENT"
test "$(realpath -e -- "$EVIDENCE_PARENT")" = "$EVIDENCE_PARENT"

read -r PARENT_UID PARENT_GID PARENT_MODE < \
  <(stat -c '%u %g %a' -- "$EVIDENCE_PARENT")

test "$PARENT_UID" = 0
test "$PARENT_GID" = 0
test $((8#$PARENT_MODE & 077)) -eq 0

stat -c '%F %U:%G %a %A %n' -- "$EVIDENCE_PARENT"
findmnt --target "$EVIDENCE_PARENT"
findmnt -no FSTYPE,OPTIONS,TARGET --target "$EVIDENCE_PARENT"
df -Pk "$EVIDENCE_PARENT"
df -Pi "$EVIDENCE_PARENT"
```

Record:

- [ ] Parent exists.
- [ ] Parent is not a symlink.
- [ ] Every resolved parent component matches the approved path.
- [ ] Parent owner is `root:root`.
- [ ] Parent has no group or other permission bits.
- [ ] Filesystem type and mount options are approved.
- [ ] Free space and inode capacity are sufficient.

## Confirm the final evidence path is absent

These checks must pass before the collector is invoked.

```sh
test "$EVIDENCE_DIR" = /*
test "$EVIDENCE_DIR" != "/"
test ! -e "$EVIDENCE_DIR"
test ! -L "$EVIDENCE_DIR"
```

Do not run `install -d`, `mkdir`, or another command against `"$EVIDENCE_DIR"`. The collector must create this final component atomically.

- [ ] Final path is absolute.
- [ ] Final path is not `/`.
- [ ] Final path does not exist.
- [ ] Final path is not a valid or broken symlink.
- [ ] No stale evidence files are present at the final path.

## Verify the reviewed collector and harness

```sh
COLLECTOR=tools/collect_dep01_dep02_target_evidence.sh
HARNESS=tools/test_dep01_dep02_evidence_directory.sh

sha256sum "$COLLECTOR"
bash -n "$COLLECTOR"
bash -n "$HARNESS"
stat -c '%F %U:%G %a %A %n' "$COLLECTOR" "$HARNESS"
git rev-parse HEAD
git diff --exit-code
```

Compare the collector hash and commit with the approved release record. Stop if the checkout is modified or the hash differs.

## Run the disposable directory-security harness

The harness uses an isolated temporary workspace. It does not use the release evidence path.

```sh
"$HARNESS"
```

Expected result:

```text
PASS existing evidence directory
PASS symlinked evidence directory
PASS symlinked evidence parent
PASS group-writable evidence parent
PASS fresh root-owned mode-0700 evidence directory
DEP-01/DEP-02 evidence directory rejection harness: PASS
```

- [ ] Existing directory rejection passed.
- [ ] Final-path symlink rejection passed.
- [ ] Symlinked-parent rejection passed.
- [ ] Parent permission rejection passed.
- [ ] Fresh `root:root` mode `0700` creation passed.
- [ ] Temporary harness workspace was removed.

## Run the collector

Run the collector only after all preceding checks pass.

```sh
"$COLLECTOR" --evidence-dir "$EVIDENCE_DIR"
```

Expected success output:

```text
DEP-01/DEP-02 evidence collection: PASS
```

A nonzero exit status is a release blocker. Do not rerun with a reused directory. Allocate a new release-specific evidence path and investigate the failure.

## Verify the created evidence directory

```sh
test -d "$EVIDENCE_DIR"
test ! -L "$EVIDENCE_DIR"
read -r EVIDENCE_UID EVIDENCE_GID EVIDENCE_MODE < \
  <(stat -c '%u %g %a' -- "$EVIDENCE_DIR")
test "$EVIDENCE_UID" = 0
test "$EVIDENCE_GID" = 0
test "$EVIDENCE_MODE" = 700

findmnt --target "$EVIDENCE_DIR"
stat -c '%F %U:%G %a %A %n' -- "$EVIDENCE_DIR"
find "$EVIDENCE_DIR" -xdev -type l -print -quit | \
  grep -q . && { echo 'FAIL: symlink found in evidence bundle' >&2; exit 1; } || true
```

- [ ] Evidence directory is a directory.
- [ ] Evidence directory is not a symlink.
- [ ] Owner is `root:root`.
- [ ] Mode is `0700`.
- [ ] Evidence filesystem is approved.
- [ ] No symlink exists inside the bundle.

## Review evidence contents for secret safety

List names and sizes without printing file contents:

```sh
find "$EVIDENCE_DIR" -xdev -type f -printf '%M %u:%g %s %p\n' | sort
```

Review each file using the approved restricted review process. Do not copy sensitive content into tickets or chat.

- [ ] No private key material is present.
- [ ] No credentials or bearer tokens are present.
- [ ] No authenticated payloads are present.
- [ ] No replay-journal contents are present.
- [ ] Rendered unit captures contain no secret-shaped values.
- [ ] Secret-scan files contain status and source metadata only.
- [ ] `collector-result.txt` records `failures=0`.
- [ ] Required unit captures, identity records, artifact hashes, and metadata files exist.

## Failure handling

Stop collection and open a staging finding if any of these conditions occurs:

- The host identity does not match the approved staging host.
- The checkout is modified or the collector hash differs.
- The evidence parent is missing, symlinked, non-canonical, non-root-owned, or group/other-permissioned.
- The final evidence path already exists or is a symlink.
- The harness fails.
- The collector returns nonzero.
- Any required artifact is missing or symlinked.
- A rendered unit contains an unresolved placeholder or secret-shaped content.
- Any evidence file contains restricted content.

Do not delete an unexpected pre-existing path automatically. Preserve it for incident review and escalate to the deployment owner.

## Sign-off record

- [ ] Operator completed every check.
- [ ] Staging evidence directory path: `____________________________`
- [ ] Evidence bundle review reference: `____________________________`
- [ ] Collector result reference: `____________________________`
- [ ] Deployment owner: `____________________________`
- [ ] Independent security reviewer: `____________________________`
- [ ] Staging decision: `PASS / FAIL / BLOCKED`
- [ ] Reviewer signature and timestamp: `____________________________`

A staging pass does not authorize production release. Production requires its own approved target-host evidence, signed manifest verification, rollback evidence, and independent security approval.
