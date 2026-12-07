# M1.1 — Capture-core correction and requalification

7 December 2026 · **M1 and M1.1 owner-accepted and closed within disposable capture-core scope.**

The owner reviewed the qualification report and accepted M1/M1.1 on 7 December
2026 for the explicitly disposable capture-core scope. The original M1 run remains
a failed qualification run; correction and requalification do not retrospectively
change that disposition. No production operational acceptance is claimed. No
independent owner experimental rerun is recorded by this closure.

M1.1 was separately authorised
following review of its stop. Nothing below converts the first run into a pass or
claims production operational acceptance. The historical M1 report is retained below.

## Evidence preservation before editing

All 66 first-run evidence entries in `/private/tmp/m1-first-20261207/EVIDENCE_SHA256SUMS`
verified before edits. All five original implementation/report hashes verified
against the then-current files. Exact private copies were preserved at
`/private/tmp/m1-first-implementation-preserved-20261207/`, including their manifest.
The first-run directory and BE.1B.2 evidence were not modified. New projects and
output paths were used for diagnosis and both corrected runs.

## Root cause: observed sequence versus inference

Fresh diagnostic project `db2-m1diag11` reproduced the original architecture with
an owned write-table blocker and a second identified holder. It used a 12-second
server lock wait and a 0.2-second outer acquisition deadline; the original core
requested a 30-second server wait. Diagnostic evidence is retained in the final
run's `diagnosis/` directory.

| Diagnostic event | Seconds from diagnostic start | Observed result |
| --- | --- | --- |
| Blocker established | 0.207145 | Owned connection 28 held the table write lock. |
| Holder identified | 0.207559 | Owned connection 29 and its local process resource recorded. |
| Outer acquisition deadline | 0.411849 | No FTWRL acknowledgement; session 29 observed Waiting for backup lock. |
| Original client cancellation completed | 1.624582 | Original close path raised termination-unconfirmed. |
| Post-cancellation inspection | 1.625956 | Local client exit 143, but server session 29 still Waiting for backup lock. |
| Blocker explicitly released | 1.627033 | Only the owned blocker was released. |
| Subsequent holder inspection | 1.684315 | Session 29 absent. |

This demonstrates that terminating the local client was not immediate cancellation
of its blocked server operation. The original code also queued UNLOCK behind the
blocked FTWRL, used a single immediate termination observation rather than bounded
resolution polling, and classified absence of cycling dump sessions separately
from the still-pending root holder. The failed test lacked finally-protected
blocker cleanup and the suite was not fail-fast, so a later case encountered the
unresolved lifecycle. The exact first-run server timing was not instrumented;
the diagnostic sequence explains the observed failure without claiming unseen
first-run events or that cleanup retrospectively satisfied its deadline.

## Corrections, within the existing five-file scope

- Preserve the dedicated no-reconnect holder. For a failed acquisition, do not
  queue UNLOCK behind it: cancel only the original recorded holder connection,
  verified against the holder resource/process identity and disposable server
  process epoch. Independently observe that session disappear within the remaining
  cancellation budget. Do not terminate the unrelated blocker or manage arbitrary
  sessions. Record cancellation request and positive session-resolution times.
- Persist failed acquisition as INVALID with separate source resolution and
  CANCELLED holder disposition only after confirmation. Unconfirmed cleanup remains
  an error/stop, never success. Close owned descriptors and sync destination data.
- Fail-fast qualification; owned blocker cleanup in finally; between-test checks
  require zero cycling sessions and no residual fixture root holders/blockers.
- Create representative views, routine and trigger with explicit `cycling@%`
  application definers before capture. Do not alter captured SQL or restore grants.
- Add real stopped-compressor deadlines, real surviving-source refusal, actual
  controller SIGTERM/restart refusal, holder-loss zero-exit regression and actual
  dump-session-loss/no-retry checks. Qualification-only faults remain clearly named.

## Fresh qualification runs and evidence

First corrected run: `db2-m1requal11`, `/private/tmp/m11-requal-20261207/`;
10 methods passed in 29.588 seconds, including DB.4A restore. Then per-test fixture
resolution checks and a native dump-session-loss/no-retry case were added and the
final files were rerun on a new project.

Final run: `db2-m1final11`, `/private/tmp/m11-final-20261207/`;
**11 methods passed in 34.084 seconds**, fail-fast enabled. The launcher emitted
`M1_DISPOSABLE_CAPTURE_QUALIFIED` only after final DB.2 verification and scoped
teardown. Retained `tests.log`, `results.json`, per-case states, actual source files,
`restore.log`, `restore-verification.json`, `restored-definitions.txt`, environment
and teardown logs distinguish successful results from deliberately injected faults.
Checksums and an exact implementation snapshot accompany the final evidence.

Reproduction, only after owner authorisation of a fresh repeat:

```sh
bash tests/verify_maintenance_capture_disposable.sh \
  db2-m1NEW /private/tmp/m11-NEW
```

Choose unused lowercase project and output identities matching the launcher's guard.
Do not reuse the original or corrected evidence paths. No production configuration
or credential is loaded. A failed run retains evidence/resources for inspection;
never continue unrelated tests against unresolved earlier work.

## Final actual outcomes

| Requirement | Final result and qualification |
| --- | --- |
| FTWRL and writer blocking | Actual ordinary/root UPDATEs blocked with 1205; original-session release verified. |
| Five sequential streams | ATTESTED, SEALED, RESOLVED, RELEASED; same holder, protected synthetic metadata and five zero source/compressor results. |
| Blocked acquisition | Actual 0.2-second acquisition deadline; owned server-session cancellation positively confirmed while the unrelated blocker remained live. Whole case 0.739952 s; cancellation request to observed disappearance 0.168102 s, within the 3-second cancellation budget. |
| Real stalled capture | SIGSTOP stopped gzip; actual pipe backpressure hit the independent 2-second capture deadline. INVALID, RESOLVED, RELEASED; whole case 2.495516 s including resolution. Not merely an injected deadline exception. |
| Real surviving owned source work | A live dump was stopped with its database session still present. Resolution observation returned false, capture remained INVALID/UNRESOLVED and release HELD. The holder answered on its original connection. Only subsequent explicit fixture-owner cancellation and positive resolution permitted release. |
| Worker/transport/compressor interruption | Actual owned process terminations returned invalid captures and positively resolved cleanup. Docker streaming is not SSH qualification. |
| Holder loss with zero source exits | Early liveness checks were deliberately suppressed in this regression only; actual holder loss and Gold mutation occurred during read three. All five source/compressor results exited zero; Raw retained 10, Gold captured 77; original-session end acknowledgement failed and capture stayed INVALID/UNSEALED. Mandatory end-acknowledgement was not suppressed. |
| Holder non-reconnect | Actual owned server-session termination made original client queries fail; no replacement holder session was accepted. |
| Dump connection loss/no retry | Exactly one active dump session in the exclusive synthetic fixture was terminated after stream progress. Only the first two reads completed; no retry/new successful attempt occurred. INVALID/RESOLVED/RELEASED. This attribution depends on the dedicated disposable fixture, not a production shared username. |
| Persistence faults | Injected pre-attestation persistence failure prevented attestation. A separate actual fsync-call exception preserved unaccepted state/no package. This is not exhaustive filesystem crash qualification. |
| Controller interruption/restart | Actual SIGTERM at the third-read barrier produced INVALID/RESOLVED state. A new controller refused the existing output identity without changing its bytes. Fresh FTWRL acquisition did not rehabilitate that capture. SIGKILL/host reboot are not qualified. |
| Release/acknowledgement | Original-session release passed; injected response loss after actual unlock preserved UNKNOWN release and prevented package sealing. |
| Post-attestation package failure | Historical ATTESTED source remained; package UNSEALED, resolution RESOLVED and release RELEASED. |
| No routine backup effects | No attempt/run/retention/freshness implementation is invoked; synthetic Admin object-count guard unchanged. No ordinary latest_success publication. No unrelated production audit claim. |

## Native restore and pre-bootstrap checks

The final five-file SHA-256 set restored through the unchanged DB.4A implementation
into the fresh separate DB.2 restore volume, exit zero, **6.714099 seconds** through
the recorded verification. Before application bootstrap, the cross-schema view
returned the matching 10/10 state; the routine was callable; Aria data and migration-
like checksum matched; 12,000 payload rows totalled 24,576,000 bytes; native view and
routine security remained DEFINER with `cycling@%`; the trigger definer/action
survived. A subsequent synthetic insert verified trigger function. No captured
definer rewriting, elevated restore grants or Platform bootstrap occurred.

The original root-definer error 1227 remains a compatibility finding in immutable
first-run evidence. Production definition/definer inventory and restore-account
compatibility remain later gates.

## Versions, measurements and qualification limits

Final server: `11.8.8-MariaDB-ubu2404`, Linux ARM64/aarch64, pinned DB.2 digest.
Source dump: `11.8.8-MariaDB`, client 10.19 for debian-linux-gnu aarch64.
The dump options and client-help caveat recorded in the original report below
remain unchanged. This does not inherit Mac-client 13.0.2 qualification.

Final per-read seconds: Admin 0.147024, Raw 0.147872, Reference 2.637205,
Silver 0.150275, Gold 0.145825; sum 3.228201 s. Full successful capture case was
3.741870 s. Five streams totalled 24,726,720 uncompressed bytes. The slow-destination
case observed a 65,536-byte maximum application pending buffer; kernel/Docker
buffers and total RSS were not separately measured. These synthetic timings and
repetitive payload compression do not size production.

This is only a reusable disposable capture core: no SSH, production systemd,
maintenance lockdown/reboot enforcement, production session attribution, actual
application/image package, production compatibility or estate performance claim.
Live ownership is not inferred from a persisted state after process death. No
maintenance reopening exists; owner-controlled reopening remains separate. No
permanent service, general admission or remote orchestration was added.

All three new disposable projects (diagnostic and two qualification runs) were
removed through scoped DB.2 teardown. The final runner's between-test checks and
final DB.2 verification passed. Exact resource-absence and first-evidence integrity
checks are reported at handoff. Concurrent Platform development was left untouched.
The accepted scope is the fixed sequential disposable capture core and its
recorded tests: dedicated holder, destination-side streaming/compression, independent
deadlines, positive resolution, durable attestation, irreversible invalidity, separate
package sealing and release. It excludes production integration. Full BE.2, D.6.3
Stage 2 and production recovery-point acquisition remain unauthorised.

## Permanent private retention and repository evidence

Complete originals are retained at
`/Users/tim/Documents/Cycling/audits/m1-maintenance-capture-20261207/`
(directory 0700, files 0600). Five archives preserve the original failed run,
original implementation, diagnosis, intermediate corrected run and final run.
All archive member bytes were compared with the temporary originals; original
manifests remain unchanged. Archives/files and directory metadata were synced.
No temporary evidence was changed or deleted. This establishes persistent local
private retention, not independent encrypted-volume, sync-exclusion or off-host
backup verification.

Private inventory: **8 files, 376,056 bytes**, including five complete archives,
`ORIGINAL-INVENTORIES.json`, retention notes and `SHA256SUMS`. Archive member counts
are 68, 6, 5, 84 and 101 respectively (including manifests where present).

The [repository package](../tests/evidence/m1-maintenance-capture/README.txt) at
`tests/evidence/m1-maintenance-capture/` contains **8 files, 103,686 bytes**:

- `qualification-evidence.tar.gz`: 86 original essential text-evidence members,
  including failure and diagnostic findings, final/corrected SQL results/states,
  environment/options, restore verification and cleanup. Large synthetic dumps
  and redundant implementation copies are omitted from Git, not from private retention.
- `ORIGINAL-INVENTORIES.json`: every complete-original member's SHA-256/size and
  each private archive's identity/hash/size; all omitted payloads remain traceable.
- `PRIVATE-RETENTION-SHA256SUMS`: checksum provenance for the private retention root.
- `QUALIFIED-IMPLEMENTATION-SHA256SUMS`: unchanged final five-file snapshot manifest.
- `qualified-report.txt`: exact report bytes from qualification, before closure edits.
- `VERIFICATION.json`: integrity results and provenance limitations.
- `README.txt`: retention checks and reproduction boundaries.
- `SHA256SUMS`: repository-package checksums, excluding itself.

Original first-run manifest: all **66 entries** verified. Original implementation:
five files verified. Final manifest: all **100 entries** verified; all five final
implementation snapshot files verified. The four current functional/test files
remain byte-identical to that qualified snapshot; only this report changed for
closure. Loose diagnostics matched the copies protected by the final manifest.
The intermediate corrected run had no pre-existing manifest: its complete archive
inventory was generated and verified during retention, not claimed as historical
manifest verification. All private archives and selected repository copies verified.
Existing BE.1B.2 package checksums remain unchanged and valid.

Verification of checksums or syntax does not rerun qualification. Reproduction
requires fresh disposable identities and explicit authority; never execute into
retained paths. The original report hash intentionally matches `qualified-report.txt`
and the private final snapshot, not this owner-accepted closure document. No changes
were made to the four functional files, acceptance criteria or original manifests.

Remaining gates include actual SSH/transport, production systemd/supervision,
abrupt-death/SIGKILL, reboot behaviour, maintenance enforcement, production session
attribution/definers/accounts/client compatibility, actual-estate resource/custody
and matched application/recovery acceptance. These are not discharged by M1 closure.
The evidence records Codex execution and integrity checks; owner acceptance is based
on review, with no independent owner rerun or independent retention verification
reported here. No further implementation or experiment was executed during closure.

---

## Historical M1 report (not superseded into a pass)

# M1 — Disposable supervised capture and streaming: qualification stopped

7 December 2026 · **Incomplete implementation; not qualified or owner-accepted.**

Baseline: Infrastructure `fc61b938f13477f12029040151fcbd65815c02b9`, main,
clean before editing. Platform `0e7be52d0f4cc680f48f4b474f9e474ecb28ce50`, main,
clean when inspected; no Platform files changed. BE.1 remains the accepted enduring
architecture. This bounded slice does not implement BE.2 or production maintenance.

## Stop disposition

The first disposable run hit the commissioned stop condition: after an independent
FTWRL acquisition deadline, positive termination of the owned holder session could
not be confirmed. The core raised `owned holder session termination unconfirmed`.
No further functional implementation or qualification was performed after reviewing
this result. This report is a failure/partial-evidence record, not acceptance.

The unittest runner continued to subsequent cases before the results were inspected;
its missing fail-fast setting is itself a harness deficiency. Consequently the
following unresolved-work case was obstructed by the earlier acquisition/blocker
lifecycle and did not qualify unresolved-work release behaviour. Future authorised
work must correct bounded owned-holder cleanup and fail-fast test handling first.
Do not treat eventual disappearance of the sessions as proof that the operational
deadline or release contract passed.

A separate fixture defect prevented successful DB.4A restore: the synthetic fixture
created a routine under root@localhost; its native definition could not be restored
by the ordinary cycling account without SET USER (error 1227). No dump rewriting,
grant escalation or bootstrap was used to conceal that failure. The appropriate
next fixture correction is explicitly matching synthetic application definers,
then a new fresh-target run, subject to owner authorisation. Native envelope
planning passed; full restore compatibility remains unqualified.

## Changed-file inventory

Only the five commissioned files were added, uncommitted:

- `scripts/maintenance_capture.py`: disposable-only target validation, original
  holder protocol, fixed five-read execution, destination gzip streaming and
  separate durable capture/package/resolution/release dispositions.
- `scripts/maintenance_capture_source.sh`: fixed adapter actions for holder,
  dump, bounded synthetic metadata, observation and cancellation of positively
  identified owned local client processes. No production transport interface.
- `tests/test_maintenance_capture.py`: actual disposable process/database cases
  plus explicitly injected persistence/resolution faults.
- `tests/verify_maintenance_capture_disposable.sh`: fresh DB.2 provisioning,
  private evidence directory, integration runner, verification/scoped teardown.
- This qualification report.

These files are reviewable partial implementation, not a usable production tool.
No ordinary Admin backup attempt/run, retention or routine-success publication is
implemented. No general admission, nesting, replay service, maintenance reopening,
production credentials or Platform modification is included.

## Reproduction and retained evidence

Invocation used, with local Docker Desktop and synthetic credentials only:

```sh
bash tests/verify_maintenance_capture_disposable.sh \
  db2-m1first /private/tmp/m1-first-20261207
```

Evidence is retained outside Git at `/private/tmp/m1-first-20261207/`:
`environment.log`, `tests.log`, `results.json`, per-case `state.json`, streamed
synthetic gzip files, `restore-input/`, `restore.log`, `stop-inspection.txt` and
`teardown.log`. `EVIDENCE_SHA256SUMS` binds the retained files and
`implementation-SHA256SUMS` identifies the five implementation/report bytes.
The original failed outputs are not replaced. Do not repeat into those paths.
The test script deliberately leaves resources after failure for inspection;
scoped teardown was performed separately after preserving the stop evidence.

A later repeat requires owner disposition of this stop, a corrected implementation
and a new project/output path. No command here authorises that repeat. The runner
requires a `db2-m1...` project and rejects existing output, production project names,
wrong local Docker context, wrong pinned image, external networks and published ports.
DB.2 verification supplied labelled independent volumes and an internal network.

## Actual environment and options

- Server: `11.8.8-MariaDB-ubu2404`, aarch64, Linux ARM64.
- Image: `sha256:24e76fcec8c003a0362d0dd53f4806e7e79458d7fdeaf47437760e19496f5a9c`.
- Source client: `mariadb-dump from 11.8.8-MariaDB, client 10.19 for
  debian-linux-gnu (aarch64)`. This is not the earlier Mac 13.0.2 client.
- Dump flags: `--no-defaults --protocol=socket --user=cycling`
  `--single-transaction --quick --routines --triggers`, then one fixed database.
- Dedicated holder CLI: local socket/root, `--no-defaults --batch`
  `--skip-column-names --unbuffered --skip-reconnect`; errors are read in the
  ordered response stream. The adapter is internal to a verified disposable target.
- Client help: single-transaction/quick/routines/triggers TRUE;
  lock-all-tables/flush-logs/events/force FALSE; master-data/dump-slave 0.
  It reports lock-tables TRUE; runtime statement tracing was not performed.
- Source and restore have isolated volumes, no published database ports, event
  scheduler OFF, read_only 0. Credentials were DB.2-generated and used only inside
  disposable containers; no values were printed or retained.

The source-exclusivity check observes all cycling sessions in this dedicated fixture
and refuses pre-existing ones. This is a disposable-environment assumption, not
production session attribution. It must not be extrapolated to a shared application
account in production. No automatic retry/reconnect path is implemented by the core;
internal dump-client reconnect behaviour under every transport failure is not yet
independently qualified.

## Actual acceptance outcomes

The unittest run took **27.032 seconds**, six test methods, **one failure and two
errors**. Grouped tests contain multiple cases. These results do not constitute an
M1 pass.

| Case | Actual outcome / disposition |
| --- | --- |
| Real FTWRL and writers | Independent ordinary and root UPDATE attempts blocked with 1205 while a holder retained FTWRL. Original-session release succeeded in this case. |
| Five sequential streams | Completed with zero source/compressor results, protected synthetic metadata, same-holder end acknowledgement and durable ATTESTED state; byte-integrity sealing completed. Recovery acceptance still failed at restore. |
| Backpressure/buffering | Synthetic slow-destination path used pipe backpressure; observed Python pending-buffer maximum 65,536 bytes. This bounds the application transfer buffer, not total Docker/kernel buffering or process RSS. No full dump staged in source filesystem. |
| DB.4A restore | Failed error 1227 at root-defined routine; fresh restore target became partial. No pre-bootstrap invariant pass can be claimed. |
| Holder loss during third stream | Actual holder connection closed at data checkpoint; core returned INVALID/UNSEALED, source work resolved, release LOST. Remaining-zero-exit incoherence demonstration was not executed in M1; BE.1B.2 remains prior evidence only. |
| Source-worker failure | Owned native dump child terminated; missing/nonzero terminal outcome caused INVALID; later observation resolved source work and explicit release succeeded. |
| Transport-endpoint failure | Host Docker-exec endpoint killed; source failure detected, owned cancellation/resolution attempted; recorded INVALID/RESOLVED/RELEASED. This is not SSH qualification. |
| Destination-compressor failure | gzip killed; Broken pipe caused INVALID; source work resolved before explicit release. |
| Capture deadline | Injected stalled-destination deadline path returned INVALID; actual independent total-capture timeout under a naturally blocked source remains unqualified. |
| Attestation persistence | Injected pre-attestation failure returned INVALID and no package seal. Separate fsync fault raised OSError without an accepted package. This is not exhaustive crash-durability qualification. |
| Lost release acknowledgement | Actual unlock performed; injected loss reported UNKNOWN release, ATTESTED source, UNSEALED package. No successful package acceptance. |
| Post-attestation package failure | Historical source ATTESTED remained; package UNSEALED, source RESOLVED, release RELEASED. |
| Acquisition deadline | Outer deadline detected; owned-holder termination could not be confirmed. **STOP / unqualified cancellation and release lifecycle.** |
| Unresolved source-work refusal | Subsequent test errored while trying to acquire FTWRL; not qualified. Its intended resolution fault is injected, not proof of surviving real database work. |
| Restart/reacquisition | Existing output identity refused in completed interruption cases; stored bytes remained unchanged. No server/controller restart qualification. |
| No backup telemetry | Success case's Admin object count unchanged; only synthetic fixture/metadata objects existed. No backup attempt/run or retention implementation. This is not a full unrelated-data audit. |

Per-read times in the successful source interval: Admin 0.230624 s, Raw 0.137474 s,
Reference 2.738991 s, Silver 0.143462 s, Gold 0.141905 s. These total approximately
3.392456 s, with 24,726,735 uncompressed bytes across the five source streams.
The Reference fixture had 12,000 rows of repeated 2,048-byte text. These are synthetic
observations only; do not size the actual estate from them. Restore did not complete,
so no successful restore duration or invariant verification is reported.

## Cleanup and remaining gates

Before teardown, `stop-inspection.txt` showed only the inspecting root query and zero
InnoDB transactions. This later observation does not repair the earlier unconfirmed
holder termination result. The exact `db2-m1first` containers, network and two named
volumes were removed with the existing scoped DB.2 down command. No unscoped prune,
production operation or credential access was used. Evidence remains private.

Owner review is required before correcting/rerunning this slice. Outstanding:
owned-holder acquisition/cancellation resolution, fail-fast fixture cleanup, correct
synthetic definers and successful native restore/invariants, actual stalled capture
and cancellation deadline assurance, real unresolved-work refusal, zero-exit loss
regression, complete crash persistence and restart semantics. Then qualify SSH,
production systemd supervision, maintenance lockdown and reboot enforcement,
deployed compatibility, session attribution and representative performance under
separate commissions. Full BE.2, D.6.3 Stage 2 and actual production capture remain
unauthorised. No commit, push, deployment or Platform change occurred.

Final working-tree check: Infrastructure contains exactly the five new commissioned
files, unstaged/uncommitted. Concurrent Platform development appeared during this
exercise (archive/operator/assurance changes and two new operator fault/recovery
tests); it was left untouched. Platform's final working tree is therefore not
reported as clean, despite being clean at initial inspection.
