# Deployment sign-off checklist

Use this checklist for the approved staging release before any production authorization request. It combines the DEP-01/DEP-02 directory-preflight controls with the CodeQL release gate. Complete it from the approved staging host and attach the referenced evidence to the change record.

A staging pass does not authorize production release. Production still requires target-host evidence, signed manifest verification, rollback evidence, and independent security approval.

## Release identity

- [ ] Release ID: `____________________________`
- [ ] Approved release commit: `____________________________`
- [ ] Staging host asset ID: `____________________________`
- [ ] Hostname and FQDN: `____________________________`
- [ ] Change ticket: `____________________________`
- [ ] Maintenance window UTC: `____________________________`
- [ ] Operator: `____________________________`
- [ ] Deployment owner: `____________________________`
- [ ] Evidence parent: `____________________________`
- [ ] Evidence directory: `____________________________`

For the directory and CodeQL work recorded in this repository, the reviewed application release commit is `3379eb2388fe7525f410dbc72fc3e76439c73961`. The documentation follow-up commit is `699870d8f089dd2b46dc40dd7e0b0cd48564dcdc`.

## Release and host preconditions

- [ ] The host is the approved staging host.
- [ ] The shell is running as `root`.
- [ ] The release checkout is the approved clean checkout.
- [ ] The checkout has no uncommitted changes.
- [ ] The collector hash matches the approved release record.
- [ ] Rust, systemd, and required target-host commands are installed.
- [ ] The approved service identities and IPC group exist.
- [ ] No live-chain activity or financial execution is part of this procedure.
- [ ] Private keys, credentials, authenticated payloads, and replay-journal contents will not be copied into evidence.

```sh
set -Eeuo pipefail
cd /opt/wall3t/release-source

test "$EUID" -eq 0
test -d .git
test -z "$(git status --porcelain=v1)"
git rev-parse HEAD
```

## Directory-preflight gate

### Define the paths

```sh
export RELEASE_ID='{{release-id}}'
export EVIDENCE_PARENT="/root/wall3t-release-evidence/$RELEASE_ID"
export EVIDENCE_DIR="$EVIDENCE_PARENT/dep01-dep02"
```

### Validate the existing parent

The parent must already exist. Do not create the final evidence directory before invoking the collector.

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

- [ ] Parent exists.
- [ ] Parent is not a symlink.
- [ ] Parent canonical path equals the approved path.
- [ ] Parent owner is `root:root`.
- [ ] Parent has no group or other permission bits.
- [ ] Parent filesystem and mount options are approved.
- [ ] Free space and inode capacity are sufficient.

### Validate the absent final path

```sh
test "$EVIDENCE_DIR" = /*
test "$EVIDENCE_DIR" != "/"
test ! -e "$EVIDENCE_DIR"
test ! -L "$EVIDENCE_DIR"
```

- [ ] Final path is absolute.
- [ ] Final path is not `/`.
- [ ] Final path does not exist.
- [ ] Final path is not a valid or broken symlink.
- [ ] No prior evidence files can be reused.

Do not run `install -d`, `mkdir`, or another command against `"$EVIDENCE_DIR"`. The collector must create the final component atomically.

### Verify the reviewed scripts

```sh
COLLECTOR=tools/collect_dep01_dep02_target_evidence.sh
HARNESS=tools/test_dep01_dep02_evidence_directory.sh

sha256sum "$COLLECTOR"
bash -n "$COLLECTOR"
bash -n "$HARNESS"
stat -c '%F %U:%G %a %A %n' "$COLLECTOR" "$HARNESS"
git diff --exit-code
```

- [ ] Collector hash matches the approved release record.
- [ ] Both scripts pass Bash parsing.
- [ ] The checkout has no diff.
- [ ] Script ownership and modes are approved.

### Run the directory-security harness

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

- [ ] Existing evidence directory is rejected.
- [ ] Final-path symlink is rejected.
- [ ] Symlinked parent is rejected.
- [ ] Parent with group/other permission bits is rejected.
- [ ] Fresh directory is created as `root:root`, mode `0700`.
- [ ] Harness temporary workspace is removed.

### Run the collector

```sh
"$COLLECTOR" --evidence-dir "$EVIDENCE_DIR"
```

Expected result:

```text
DEP-01/DEP-02 evidence collection: PASS
```

- [ ] Collector exits zero.
- [ ] `collector-result.txt` records `failures=0`.
- [ ] The collector output is attached to the change record.

A nonzero collector result is a release blocker. Allocate a new evidence path for any rerun. Never reuse a failed evidence directory.

### Verify the created evidence directory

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
```

- [ ] Evidence directory is a directory, not a symlink.
- [ ] Evidence directory owner is `root:root`.
- [ ] Evidence directory mode is `0700`.
- [ ] Evidence filesystem is approved.

### Review the evidence bundle

List names and metadata without printing file contents:

```sh
find "$EVIDENCE_DIR" -xdev -type f -printf '%M %u:%g %s %p\n' | sort
```

- [ ] Numeric identity records are present.
- [ ] IPC group membership evidence is present.
- [ ] Rendered unit captures are present.
- [ ] Systemd properties and verification output are present.
- [ ] Installed artifact hashes and metadata are present.
- [ ] Orchestrator tree hash is present.
- [ ] No private keys or credentials are present.
- [ ] No authenticated payloads are present.
- [ ] No replay-journal contents are present.
- [ ] Secret-scan files contain status and source metadata only.
- [ ] Rendered units contain no unresolved placeholders.
- [ ] Rendered units contain no secret-shaped values.
- [ ] No unexpected symlink exists inside the evidence bundle.

## CodeQL release gate

The application release commit under review is:

```text
3379eb2388fe7525f410dbc72fc3e76439c73961
```

The associated CodeQL workflow is:

- Workflow: `Push on main`
- Run: `#47`
- Run ID: `48883579404`
- Conclusion: `success`
- [Workflow link](https://github.com/NRAEnterprises/BootStrap-Wall3t/actions/runs/48883579404)

### Language results

| Language | Job | Result | Public check-run annotations |
|---|---|---|---:|
| Rust | Analyze (rust) | Success | 0 |
| Python | Analyze (python) | Success | 0 |
| Go | Analyze (go) | Success | 0 |
| JavaScript/TypeScript | Analyze (javascript-typescript) | Success | 0 |

- [ ] Rust analysis completed successfully.
- [ ] Python analysis completed successfully.
- [ ] Go analysis completed successfully.
- [ ] JavaScript/TypeScript analysis completed successfully.
- [ ] Every CodeQL job has a successful conclusion.
- [ ] Public check-run annotation count is zero for every CodeQL job.
- [ ] CodeQL workflow URL and run metadata are attached to the release record.

The CodeQL workflow result confirms successful execution and zero public check-run annotations. The persisted repository Code Scanning Alerts inventory requires authenticated GitHub security access. Record that inventory separately before final security approval.

### Related quality workflow

The companion **Code Quality — Push on main #46** workflow also completed successfully for the same application release commit.

- [ ] Go quality analysis passed.
- [ ] Python quality analysis passed.
- [ ] JavaScript/TypeScript quality analysis passed.
- [ ] Quality workflow reference is attached.

[Code Quality workflow #46](https://github.com/NRAEnterprises/BootStrap-Wall3t/actions/runs/48883579357)

## Release blockers

Mark each item `OPEN`, `CLOSED`, or `N/A` with an evidence reference.

| Finding or gate | Status | Evidence reference | Owner | Due date |
|---|---|---|---|---|
| Directory parent ownership or permissions |  |  |  |  |
| Symlink or path substitution |  |  |  |  |
| Existing final evidence path |  |  |  |  |
| Collector failure |  |  |  |  |
| Missing artifact or unit |  |  |  |  |
| Secret-shaped evidence content |  |  |  |  |
| CodeQL job failure |  |  |  |  |
| CodeQL annotation |  |  |  |  |
| Authenticated alert inventory |  |  |  |  |
| Rollback or target-host evidence |  |  |  |  |

Any open high-severity finding blocks approval. Conditional approval requires a recorded residual risk, compensating control, named owner, monitoring method, due date, expiry date, suspension trigger, and administrator acceptance.

## Four-tier sign-off

### Tier 1 — Wallet-core owner

- [ ] Directory-preflight evidence reviewed.
- [ ] Collector result reviewed.
- [ ] Artifact and unit hashes reviewed.
- [ ] CodeQL language results reviewed.
- [ ] Open findings recorded.
- [ ] Decision: `APPROVED / REJECTED / NOT READY`
- Name: `____________________________`
- Signature and UTC timestamp: `____________________________`

### Tier 2 — Operations owner

- [ ] Staging host identity reviewed.
- [ ] Parent and final evidence-directory ownership/modes reviewed.
- [ ] Systemd unit and artifact evidence reviewed.
- [ ] Rollback and recovery evidence reviewed.
- [ ] Monitoring and audit controls reviewed.
- [ ] Decision: `APPROVED / REJECTED / NOT READY`
- Name: `____________________________`
- Signature and UTC timestamp: `____________________________`

### Tier 3 — Independent security reviewer

- [ ] Reviewer is independent of implementation and deployment execution.
- [ ] Directory-preflight controls and harness evidence reviewed.
- [ ] CodeQL workflow and annotation results reviewed.
- [ ] Authenticated Code Scanning alert inventory reviewed.
- [ ] Residual risks have owners, controls, monitoring, due dates, expiry dates, and suspension triggers.
- [ ] Decision: `APPROVED / CONDITIONALLY APPROVED / REJECTED / NOT READY`
- Name: `____________________________`
- Signature and UTC timestamp: `____________________________`

### Tier 4 — Administrator

- [ ] Tiers 1 through 3 are complete.
- [ ] All release blockers are closed or formally accepted.
- [ ] Any conditional approval has a bounded expiry and suspension trigger.
- [ ] Production target-host evidence requirements are satisfied.
- [ ] Decision: `AUTHORIZED / NOT AUTHORIZED`
- Name: `____________________________`
- Signature and UTC timestamp: `____________________________`

## Final disposition

- Staging result: `PASS / FAIL / BLOCKED`
- Production release result: `AUTHORIZED / NOT AUTHORIZED`
- Evidence bundle reference: `____________________________`
- CodeQL workflow reference: `____________________________`
- Authenticated alert inventory reference: `____________________________`
- Release commander: `____________________________`
- Final decision UTC timestamp: `____________________________`
