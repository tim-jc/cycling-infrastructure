# BE.1D — Cycling Platform participation contract

6 December 2026 · **Owner-accepted architectural contract; BE.1 closed.**

Architecture: [bounded backup exclusion](bounded-backup-exclusion-design.md).
Package/custody: [recovery-point contract](bounded-recovery-point-contract.md).
Platform review against `0e7be52d0f4cc680f48f4b474f9e474ecb28ce50` was received.
Infrastructure accepted its dispositions and all requested amendments. Agreement
covers P-R01–05, P-C01–07 as amended, and P-O01–04 at contract level; no material
architectural disagreement remains. This is not executable qualification and does
not modify Platform, its schema or implementation. The owner accepted the
consolidated contract on 6 December 2026 and closed BE.1 at architectural design
level. Executable qualification and production operational acceptance remain
outstanding. BE.2, D.6.3 Stage 2 and actual production recovery-point acquisition
remain unauthorised.


## Occasional owner-supervised local profile — L1/L2

On 7 December 2026 the owner accepted local production staging as the immediate
recovery-acquisition direction and suspended M2–M4. The L2 implementation is
synthetically qualified separately; production execution remains unauthorised.
Platform had accepted external-record-only acquisition under M0, reaffirmed by L2.
For this profile the prepared RUNNING Admin-attempt requirement is replaced by an
external acquisition identity and owner preparation/drainage record. Do not create
an Admin attempt, publish routine success, advance routine freshness or run routine
retention. Existing Admin contents are captured truthfully without acquisition writes.

Owner-controlled maintenance, schedule suspension and positive drainage replace
the enduring automated admission mechanism for this bounded procedure; they do not
claim that mechanism was implemented. Original-holder continuity, successful closed
source reads, durable attestation, sticky invalidation, positive resolution, separate
release/seal and explicit owner maintenance exit still apply. The owner must control
all writer/deployment/configuration entry points. Transition maintenance continues
through transition acceptance. See [local acquisition procedure](local-recovery-acquisition.md).
The enduring BE.1 architecture remains a design baseline, not the immediate L2
implementation commission.

## Shared contract vocabulary and ownership

Infrastructure owns production admission, durable operation/window state, host
supervision, holder authority, remote control and release. Platform owns database
inventory/semantics, dump logic, attempt/run observability and installed Mac runtime.
The Mac owns off-host file creation and custody through approved runtime behaviour.
Internal function/module layout is a Platform decision.

Proposed protocol version V1 binds every response to authenticated principal,
request ID, operation ID, expected generation and payload identity; exclusive work
also binds window/capture/read IDs. Names below describe contracts, not required
CLI names or signatures. Machine-readable results are separate from diagnostics.
Identical request replay returns the existing result; conflicting/stale replay
refuses. No transport acknowledgement is itself database-completion evidence.

## Routine backup contracts

| ID / interface owner | Inputs and outputs | Ordering, permitted effects and failure semantics |
| --- | --- | --- |
| P-R01 local overlap / Platform | Local runtime/config identity; exclusive Mac-local participation handle | Local nonmutating preparation and overlap protection precede production admission. Preserve supported wrapper invocation; cannot infer production authority from Mac lock. |
| P-R02 routine admission / Infrastructure, called by Platform | Approved routine class and request identity → durable shared-admission receipt and operation identity | Before any attempt start, schema ensure, dump, Admin failure telemetry or production effect. Denial produces classified nonzero local result and no DB mutation. Direct TCP alone is not a receipt. |
| P-R03 admitted routine / Platform | Receipt, exact runtime/inventory/options → declared phase/child outcomes | Retain current routine semantics where compatible: preparation, preflight, dump/retry, integrity, retention, success/failure finalisation. Whole workflow stays admitted; no background work after completion. |
| P-R04 routine completion / joint | Closed child set, orderly process/DB results, finalisation outcome → Infrastructure resolved/unresolved receipt | Qualify operation-specific orderly completion for current direct TCP. Mac success, username or dropped SSH alone is insufficient. Interruption remains unresolved until positively resolved; shared release only after resolution. Failed-but-fully-resolved differs from unresolved activity. |
| P-R05 installed launchd runtime / Platform | Supported protocol/version and manifested components → verification result | Include and hash required participation components; compatible installed runtime is required, not merely repository HEAD. Preserve launchd interfaces/schedules and existing runtime/config/data separation. Unsupported versions refuse before production effects. |

Local overlap protection is released last. No production authority waits for the
Mac lock. The production-local representative survives requesting SSH where possible;
Mac sleep/restart or representative loss never resolves work by assumption. Numeric
defer exit status and notification wording need agreement. Do not fabricate a
pipeline/backup failure record for denied admission or introduce catch-up scheduling.

## Exclusive coherent capture contracts

| ID / interface owner | Inputs and outputs | Ordering, effects and failure semantics |
| --- | --- | --- |
| P-C01 preparation / Platform | Window/capture identity, idempotency request → honest attempt ID and preparation receipt | Under exclusive host authority, before FTWRL; permitted declared Admin setup/writes only. Repeated identical preparation must not create a second attempt. Captured attempt is RUNNING, never manufactured SUCCESS. |
| P-C02 read plan / Platform semantics, Infrastructure admission | Exact inventory and required metadata descriptors → immutable plan binding | One dump each for Admin/Raw/Reference/Silver/Gold; no Stage. Every required source read, including preflight if within protected interval, has a descriptor. Read IDs bind kind/scope/client/options/deadline policy. Required metadata catalogue agreed jointly. |
| P-C03 physical capture / Platform | Valid protected permit and read plan → per-read output/process/connection result | Mutation-free source phase: no Admin progress/failure/finaliser writes, retention, routine-success artefact publication or unrelated tasks. Initial implementation: no automatic source-read retries, hidden reconnect or background reads. Failure cannot silently replace a read/capture. |
| P-C04 source completion / joint | Registered read results and closed registration → separate success and workload-resolution evidence | Successful attestation requires every required read successful AND positively resolved, with no new read possible under the completed identity. Operational progression after success or failure requires positive termination/resolution. A failed-but-resolved read cannot attest success; a successful client with unresolved source work cannot attest success. Invalidity is irreversible. Concrete A/B mechanism awaits the separately authorised spike; no custom relay assumed. |
| P-C05 capture attestation / Infrastructure | Complete successful and positively resolved read set and original holder acknowledgement → durable capture-end receipt | Same no-reconnect holder and host authority through ordered completion. Loss/uncertainty before attestation invalidates capture irreversibly. Reacquisition cannot repair it. Platform must reject invalid/mismatched permit or receipt. |
| P-C06 post-capture finalisation / Platform | Either valid attestation plus verified complete manifest, OR durable failed/invalid disposition plus available partial evidence → separate attempt/run/reconciliation outcomes | Both paths require positive source-work resolution, established DB-barrier release and explicit Infrastructure post-barrier permission. Host admission stays closed. No manufactured manifest, attempt or successful recovery point; invalidity remains irreversible. Retention excludes immutable package. |
| P-C07 package seal / joint, Mac custody | Exact hashes/sizes, metadata/image pairing, authority receipts → local package disposition | Local integrity/sealing may continue after DB release; no extra production read. Do not reuse routine physical marker/latest_success.json as proof of coherent capture. No accepted seal on invalid/incomplete set. |

No P-C phase requests ordinary shared admission inside the exclusive window.
Preparation/finalisation receive window-owned phase permissions. Failures inside
protected capture cannot call routine failure-telemetry helpers until source reads
are positively resolved, database-barrier release is established and an explicitly
permitted post-barrier phase exists.

## P-C06 success and failure dispositions

| Disposition | Permitted finalisation |
| --- | --- |
| Successful capture | Valid attestation and verified complete manifest permit truthful successful attempt/run outcomes, with reconciliation, package and observability outcomes separately reported. Success in one dimension does not imply all others succeeded. |
| Resolved capture failure | Durable failed/invalid disposition and available partial evidence permit FAILED finalisation of the existing attempt only after source-work resolution, established DB release and Infrastructure permission. No successful recovery point or routine-success publication. |
| Unresolved source work or DB release | No Platform finalisation writes. Infrastructure retains failure evidence and closed admission; the attempt remains unfinished until safe resolution. |
| Uncertain finalisation transaction outcome | Inspect durable outcome under the original bound identity before retry. Do not assume rollback, insert another attempt or overwrite a conflicting terminal disposition. |
| Failure before attempt creation | Do not manufacture a completed historical attempt. Infrastructure's window record remains evidence; any later reconciliation rule needs separate agreement. |

Resolution does not rehabilitate invalid capture. A complete manifest or valid
attestation is not required to report resolved failure, and must not be fabricated
to invoke an existing success-only finaliser. The captured RUNNING row remains an
honest historical fact even when the live attempt is later finalised.

## Other Platform participation

| ID / owner | Contract |
| --- | --- |
| P-O01 direct/manual entry points / Platform with Infrastructure admission | Production-target ingestion, validation, repair/backfill, transforms, bootstrap, Reference, notification delivery, condition evaluation and reconciliation join approved ordinary classes before effects. Preserve supported user-facing commands and applicable named locks. Unclassified direct calls are not silently covered. |
| P-O02 nested work / joint | A live admitted parent registers constrained child phases and retains lifetime. Validate protected parent capability and context; environment variable alone is insufficient. Legitimate pre-admitted work may finish after closure without reacquiring shared admission. Reject forged/stale/unrelated/terminated contexts and closed child registration. |
| P-O03 orderly DB completion / Platform | For each operation, identify the smallest reliable command/transaction/connection completion contract. Do not require universal session instrumentation. Interrupted processes, surviving sessions or missing evidence remain unresolved; do not infer termination from shell/Compose client exit. |
| P-O04 interruption resolution / Infrastructure with Platform evidence | Preserve owned identities/outcomes, resolve only positively attributed work and retain evidence. Never kill by shared application username alone or automatically clear by age/PID. Resolved failure differs from unfinished work. |

## Existing interfaces requiring separately commissioned changes

- `scripts/run_backup_workflow.sh`: admission before invoking any production-effect
  path, full success/failure lifetime and special capture mode separation.
- `scripts/backup_mariadb.sh`: separate preparation/physical/finalisation effects;
  reuse inventory, dump and validation logic; no capture retry/reconnect/retention.
- `scripts/manage_backup_attempt.R`: identity-bound, replay-safe attempt preparation
  and truthful terminal handling outside protected capture.
- `scripts/finalize_backup_observability.R`: separately invoked post-capture phase;
  distinct local artefact, Admin success and reconciliation outcomes.
- `scripts/install_backup_launchd.sh` and manifested runtime: versioned integration
  and compatibility verification without schedule changes.
- Supported Platform manual/direct/child entry points and completion helpers:
  approved admission/nesting and operation-specific resolution evidence.

These are affected interfaces, not instructions to implement particular internal
functions or change schemas. Any necessary identity persistence/schema work needs
its own reviewed Platform design; do not assume an existing table provides it.
The current host/prefix uniqueness and RUNNING-only terminal updates do not alone
establish request replay semantics. Platform must persist durable identity bindings
and distinguish identical replay from conflicting payload/terminal state. The exact
mechanism is a separately commissioned dependency: no schema migration is prescribed
and Infrastructure authority/window state must not be duplicated in Platform Admin.

## Agreement, compatibility and assurance gates

Contract-level responsibilities, identity/replay requirements, phase ordering,
pre-telemetry admission, no-mutation/no-retry capture, completion/failure obligations
and mixed-version refusal are agreed through this reconciliation. Implementation
must preserve them. Exact protocol encoding and supported-command coverage still
require reviewed specifications and qualification. Final BE.1 owner acceptance
was recorded on 6 December 2026; architectural closure is not permission to implement.

Incrementally qualify later: concrete session attribution/execution backend,
client/holder implementation, transport, installed-runtime integration, orderly
routine completion, exact queries/keys and access plans for the agreed minimum
[protected catalogue](bounded-recovery-point-contract.md#minimum-protected-metadata-and-invariant-catalogue),
error/notification mapping and numeric
deadlines. Incremental qualification cannot relax the agreed contract. Integrated
acceptance waits for all required dependencies and a matching DB.4A restore.

Test both ordinary and exclusive paths with synthetic data, actual interruption,
request replay/lost replies, holder loss, surviving work, finalisation failure and
owner release. Preserve both zero-dump-exit incoherence and independent deadline
findings from BE.1B.2. Cross-repository deployment is a compatibility unit; older
participants must refuse, not bypass admission. No production acquisition, privilege
change, implementation commission or Platform modification is authorised here.
