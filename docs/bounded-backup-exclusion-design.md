# BE.1 — Bounded backup exclusion design

6 December 2026 · **BE.1 owner-accepted and closed at architectural design level.**

BE.1C.1 and BE.1C.2 are accepted at architectural design level. BE.1C.3 is
accepted with the decisions recorded below. This consolidation is documentation,
not executable qualification or a production procedure. The owner accepted the
consolidated architecture and contracts and closed BE.1 on 6 December 2026.
Cross-repository agreement is complete against the Platform baseline below.
Architectural closure does not establish executable or production operational
acceptance. BE.2 is unauthorised;
D.6.3 production recovery-point acquisition requires separate authorisation.

Read with the reconciled [Platform interface contract](bounded-backup-platform-contract.md)
and [recovery-point contract](bounded-recovery-point-contract.md). Platform's
`docs/strava_historical_operational_readiness.md` supplies the OR.1 private-custody,
isolation and matched-recovery requirements. This baseline does not change that
repository or authorise its historical transition.

## Cross-repository reconciliation — 6 December 2026

Independent Platform review against baseline
`0e7be52d0f4cc680f48f4b474f9e474ecb28ce50` was received. Infrastructure accepts
all Platform dispositions/amendments: P-R01–05, P-C01–07 as amended and P-O01–04
are agreed at contract level. No material architectural disagreement remains.
The owner accepted this reconciliation and the consolidated architecture, Platform
interface and recovery-point contracts on 6 December 2026. BE.1 is closed within
that architectural scope; all implementation and operational gates below remain.

Reconciliation distinguishes successful source reads from positive workload
resolution; adds both success and resolved-failure finalisation paths; adopts the
minimum protected metadata/invariant catalogue; and preserves the Infrastructure,
Platform and joint responsibilities. Platform durable identity-binding and
replay-safe persistence are separately commissioned implementation dependencies,
not a prescribed migration or duplicate authority state in Admin. Exact queries,
keys, deployed-schema access plans and concrete source execution remain unqualified.

## Scope and decision status

The objective is one bounded, coherent five-database recovery capture while
preserving ordinary operation outside the window. Reuse existing wrappers,
Mac custody, database inventory, backup logic, DB.2 assurance and DB.4A restore.
There is no new monitoring stack, permanent coordination service, workload
scheduler, catch-up orchestration, general privilege redesign, or persistent D.7
maintenance/cutover/consumer-gating implementation.

| Category | Status |
| --- | --- |
| Atomic shared/exclusive host admission, durable registration, actual workload accounting and explicit nesting | Accepted architecture; implementation unqualified |
| Bounded production-local guardian/controller/holder responsibilities | Accepted logical architecture; executable/file count not prescribed |
| Transient systemd supervision; retained one-shot containers until evidence recorded | Implementation preferences requiring executable qualification |
| FTWRL on standalone MariaDB 11.8.8 ARM64 with tested client and fixture | Experimentally qualified within BE.1B.2 limits |
| Routine Mac backups keep direct TCP | Accepted direction; orderly completion still requires qualification |
| Exclusive capture has bounded attributable source reads | Required contract; concrete mechanism deliberately unselected |
| Mac-local recovery artefact creation and custody | Accepted; execution location of dump client remains a spike decision |
| Verified SSH, constrained authority, durable request replay/idempotency | Accepted design; authentication policy and implementation unqualified |
| No automatic source-read retries for initial coherent capture | Accepted default; no hidden reconnect or substitution of attempts |
| Conditional original-session database release after durable attestation | Permitted when owner authorises that condition at begin |
| Reopening host admission | Always explicit owner authorisation |
| Numerical deadlines and deployed compatibility | Unresolved gates, not assumed guarantees |

## Current baseline and BE.1A assessment

Inspection baseline: Infrastructure `4cb23e1c5ebab22341da642428b02cbff0c8dcf1`.
Repository contents do not establish deployed revisions, installed launchd runtime,
server version, production grants, schedules or active external clients.

Current directory `mkdir` operations atomically claim their own names; tests for
other lock directories are check-then-act observations, not a common gate.
Platform MariaDB named locks cover selected application paths only. `compose.sh`
constructs commands and host identity; it is not an admission controller. A shell
or Compose client ending does not prove the container or database work ended.

All production mutation/work routes below require shared ordinary admission
relative to coherent backup, while retaining their existing conflicts. Shared
admission does not repair existing daily/deployment mutual-exclusion races; that
backlog item requires its own reviewed correction and qualification.

| Supported route | Existing protection / effects | Proposed top-level owner and lifetime |
| --- | --- | --- |
| `scripts/run_daily_platform.sh` | Deployment check, daily directory, Platform named locks; data/Admin/token writes | Daily supervisor through pipeline container, children, final telemetry and wrapper completion |
| `scripts/run_platform_validation.sh` | Deployment check, validation directory; Admin check/run writes | Validation supervisor through container and finalisation |
| `scripts/run_analytics_refresh.sh` | Render directory, analytics-deployment/restore checks; reads, output and publication | Refresh parent through render, output verification, publisher and notification |
| `scripts/publish_analytics.sh` | Render protection; `--from-refresh` currently trusts parent lock existence | Refresh child or standalone publication supervisor through publisher terminal result |
| `scripts/deploy_platform.sh` | Deployment directory and conflict checks; checkout/build/bootstrap/Reference/validation | Deployment parent through native/build/container work and deployment evidence |
| `scripts/deploy_analytics.sh` | Analytics deployment/render/restore checks; checkout/build/image/config | Deployment parent through actual builder work and evidence |
| `scripts/restore_platform_database.sh` | Restore directory and deployment checks; database imports | Restore supervisor through imports/sessions and validation; partial restore is not success |
| Reference publication, bootstrap, migrations | Deployment protects nested route; direct R can bypass | Deployment child or approved manual parent through SQL completion |
| Manual ingestion, repair/backfill, transforms, notifications, condition evaluation, reconciliation | Mixed named/domain locks; data/Admin writes | Fixed maintenance parent through all owned child/database work |
| `start_mariadb.sh`, approved stop/restart, grant reconciliation, Grafana deployment | Service/config/grant mutation; no common gate | Lifecycle/reconciliation parent through transition and readiness checks |
| Runtime/static configuration restore and effective app/config changes | Guarded replacement procedures; no common gate | Production-target mutation supervisor through replacement and verification |
| Routine Mac backups | Mac directory lock; attempt telemetry can precede it | Production-local representative admitted before any Admin writes, through success/failure finalisation |
| Direct supported Compose/R/manual interfaces | No common gate today | Classified standalone admission or validated child; unknown mutation commands refuse |

The Mac health-only path may be exempt only after confirming it performs no
production effects. DB.2 isolated work remains separate. Verified read-only
Grafana/MCP consumers may continue: neither owns health/admission decisions.
Unrestricted Docker, SQL, R, file edits and other hosts remain bypasses unless
covered or procedurally excluded. Installed schedules and manual practices must
be inventoried before deployment; schedule pausing alone is insufficient.

## BE.1B.2 evidence and constraints

[Accepted qualification](be1b2-ftwrl-qualification.md), committed at
`4cb23e1c5ebab22341da642428b02cbff0c8dcf1`, preserves E01–E10 and original harnesses.
Codex executed the experiments. The owner independently verified both evidence
checksum inventories and accepted their qualified scope; no owner experimental
rerun occurred.

Tested: standalone `11.8.8-MariaDB-ubu2404` ARM64, local MariaDB dump 13.0.2,
synthetic five-database fixture, InnoDB/Aria, representative native definitions
and one scheduled event. E04 is limited to tested DDL and includes a definition
wait exceeding the session timeout. E06 covers one queued ALTER shape, not every
metadata-lock queue. No production performance, server restart, replication,
Galera, untested engine or production networking qualification follows.

Mandatory findings:

1. Individual dump exit zero does not establish coherence after barrier loss.
2. Session-level lock timeout is insufficient as the sole operational deadline.

## Atomic common admission

Provision stable, protected admission-mutex and work-lock files on a supported
local filesystem. Never unlink/replace their inodes or perform age-based cleanup.
Use short mutex sections; no workload or unbounded lock wait inside the mutex.

Ordinary start:

1. Create an inert supervised operation; no payload starts yet.
2. Under the admission mutex, validate explicit durable OPEN state and generation.
3. Obtain the work lock shared/nonblocking. Failure under OPEN is an inconsistency.
4. Persist and sync the operation record; acknowledge registration only afterward.
5. Release the mutex, then launch the approved payload as its existing identity.

Failure to persist means no launch. Ambiguous registration remains unresolved.
A durably admitted operation whose launch follows closure belongs to the drain.

Window start: under the same mutex durably close admission as DRAINING; release
the mutex before waiting for exclusive work ownership. New ordinary starts refuse.
After exclusive acquisition, reconcile operation records: a lost shared descriptor
cannot hide surviving work. Waiting exclusive flock fairness is not assumed.

Completion: establish actual work ended; under the mutex persist terminal outcome
and resolution, then release shared ownership. Deregistration is allowed while
closed; it cannot create new operations. Persistence failure retains uncertainty.

Ordering: common admission before operation-specific locks, then application/DB
locks. Completion briefly takes the mutex while retaining shared ownership;
there is no deadlock because the window never waits for work ownership while
holding that mutex. Do not upgrade an ordinary operation into a window.

## Logical authority and supervision

| Responsibility | Resource ownership and loss semantics |
| --- | --- |
| Guardian | Exclusive work-lock descriptor, window state and independent deadlines; death loses live host ownership but leaves durable closure |
| Controller | Coordinates fixed phases and registered work; death cannot resolve its children or reopen admission |
| Holder | One dedicated non-reconnecting production-local MariaDB session; session termination releases FTWRL |
| Launcher/transport | Starts/observes work; launcher, SSH or Docker-client exit alone proves neither workload nor session termination |

Prefer bounded transient systemd supervision independent of initiating SSH.
These are logical responsibilities, not a mandated process/file count. Blocking
DB calls must not disable deadline handling. Filesystem/kernel stalls cannot be
given a hard userspace termination guarantee: no acceptance or reopening follows.

Ordinary operations retain shared ownership in their trusted supervisor, not the
requesting shell. Native descendants are accounted through the qualified unit.
Docker workloads need registered identities because they do not inherit shell
lifetime. Register intended container identity before create/start, then actual ID.
Prefer retaining one-shot containers until terminal evidence is durable. Failed
removal of a proven stopped container is cleanup debt, not unresolved activity.
Auto-removal, missing evidence, builder/exec uncertainty and surviving database
work need explicit resolution. Preserve wrapper exit statuses; do not infer success.
Use operation-specific orderly DB completion, with additional resolution only for
interruption; do not invent comprehensive application-session instrumentation.

Parents register permitted child phases before launch and retain admission until
all resolve. Protected IPC capability plus validated local context establishes
parent authority; an environment flag alone does not. Valid pre-admitted workflows
may finish legitimate nested work after closure without fresh shared admission.
Reject forged, stale, unrelated, terminated or registration-closed contexts.

## State, permissions and reboot

Keep admission state, live ownership and capture validity separate. Persisted
ownership is an observation, not a lock. INVALID is irreversible per capture ID;
a new holder/window cannot rehabilitate it.

Minimal durable records: format/generation, window/capture/operation IDs, actor and
authorisation reference, host boot, phase, owned workload identities, outcomes,
resolution/invalidation reasons, acquisition/end/release evidence, deadline policy
and package/finalisation/host-release dispositions. No credentials or approval keys.

Protect state outside Git and /tmp, for example under a provisioned
`/var/lib/cycling/backup-windows/`. Use restrictive permissions, no symlinks,
validated formats and atomic temp-write/file-sync/rename/directory-sync updates.
Malformed/missing expected state refuses progress; never silently initialise OPEN.

Privileged provisioning owns paths/policy. Narrow trusted registration authority
opens lock files and records operations; it launches only fixed classes with
constrained arguments and existing runtime identities. Ordinary workloads cannot
reopen admission or alter capture validity. Guardian authority and owner commands
are distinct from DB administration. No general privileged executor or new global
application privilege is implied. Unrestricted root/Docker/SQL remains outside
the cooperative boundary and requires explicitly bounded owner controls.

Qualified clean-OPEN reboot: previous OPEN was durable, no unresolved operation or
window/release transition exists, supervised/actual work reconciliation succeeds,
and provisioning/inodes are valid. Publish a new boot generation before admission.
A reboot while closed or unresolved requires owner resolution; do not auto-resume
capture or clear records by PID/age.

## FTWRL lifecycle and continuity

Lifecycle: OPEN → DRAINING → HOST_EXCLUSIVE → PREPARING → ACQUIRING_DB →
PROTECTED/CAPTURING → ATTESTING → CAPTURE_ATTESTED → RELEASING_DB → FINALISING →
AWAITING_OWNER_RELEASE → OPEN. Failure/interruption may enter unresolved closure
from any phase. Database mutations are permitted only in declared preparation and
post-barrier finalisation; protected capture is mutation-free.

The holder authenticates through an owner-verified production-local administrative
interface; RELOAD is not assumed on application/backup accounts. Disable transparent
reconnection/pooling/reset. Acknowledge full FTWRL completion before permitting reads.
The fixed holder protocol cannot accept arbitrary SQL or an unnoticed unlock.

Necessary continuity: same non-reconnecting session; positive acquisition; controlled
command history; complete closed source-read set; ordered original-session end
acknowledgement; guardian authority and no unresolved failure/deadline veto; durable
attestation before release. Periodic liveness, final ping, connection ID, unchanged
metadata, dump exits and reacquisition are not individually sufficient. Host boot,
container/image and server/runtime metadata corroborate identity/restart detection;
do not require elaborate identity machinery as a substitute for session continuity.

For successful attestation, every required source read must be registered,
successful AND positively resolved; registration must then permanently close.
Operational progression after success or failure requires positive termination/
resolution independently of result. Failed-but-resolved reads cannot attest success;
successful client results with unresolved source work cannot attest success. The concrete method is deferred to the
spike below. No attestation may bypass that dependency. Loss before durable end
attestation conservatively invalidates capture. Loss after valid durable attestation
does not retroactively invalidate the proven interval; later dispositions may fail.

At begin the owner may conditionally authorise original-session UNLOCK TABLES after
valid durable attestation and resolved source work. Record condition satisfaction
and release outcome. Lost release response means unknown disposition, not success.

Independent monotonic deadlines cover drain, acquisition, capture and resolution.
Detection, cancellation request and confirmed termination are separate. On failure:
invalidate capture irreversibly, stop/resolve positively owned reads, release the
owned barrier where safe, retain host closure. Never automatically kill unrelated
blockers. Failure to persist evidence prevents progression/acceptance. An abort
is not reopening. Explicit owner host release follows resolved work and disposition;
serialize the handoff under the mutex, retaining CLOSED on incomplete publication.

## Reconciled finalisation and protected catalogue

P-C06 accepts either valid attestation plus a verified complete manifest, or a
durable failed/invalid capture disposition plus available partial evidence. Both
require positive source-work resolution, established DB-barrier release and explicit
Infrastructure permission for the post-barrier phase; host admission stays closed.
Success may have separate observability/reconciliation failures. Resolved failure
may finalise the existing attempt as FAILED, never create a successful recovery
point. Unresolved source work/release prohibits Platform finalisation writes.
Uncertain finalisation transactions require durable inspection under the original
identity before retry. Failure before attempt creation must not manufacture a
completed historical attempt. See the [five P-C06 dispositions](bounded-backup-platform-contract.md#p-c06-success-and-failure-dispositions).

Adopt the [minimum protected catalogue](bounded-recovery-point-contract.md#minimum-protected-metadata-and-invariant-catalogue):
actual DB/dump-session settings; five-schema object/engine and persistent event
inventory; migration ledger; exact prepared RUNNING attempt; bounded representative
invariants; native definitions reusing dump contents where sufficient. Required
events trigger explicit dump-coverage review. Exact queries, representative keys,
deployed-schema compatibility and access-plan qualification remain dependencies.
No default whole-estate counts, full-table checksums, deep validation, historical
coverage scans or canonical/Gold recomputation under FTWRL. Necessary expensive
queries require explicit justification and measurement. Meaningful pre-bootstrap
restore verification and broader D.6.3 isolated-estate acceptance remain required.

## Mac participation and ordinary availability

Routine: Mac-local nonmutating checks/overlap lock → verified SSH ordinary request →
production shared admission and durable receipt → Admin attempt → full workflow →
success/failure finalisation → qualified orderly completion → shared release →
Mac lock release. Direct TCP is retained subject to qualification. Denial occurs
before any Admin telemetry, including failure telemetry. Ambiguous interruption
remains unresolved and prevents false drain acceptance.

Exclusive: owner window → Mac private custody/overlap → host drain → preparation →
read descriptors → FTWRL → protected permit → five dumps/metadata → close reads →
positive resolution → durable continuity attestation → conditional DB release →
local verification/seal and post-capture bookkeeping → explicit owner host release.
No ordinary shared admission is acquired inside the exclusive window. Initial
coherent capture has no automatic source-read retries or hidden reconnects.

Verified SSH requests use fixed verbs, authenticated principal, unique request ID,
operation/window/capture IDs, expected generation and payload binding. Identical
replay retrieves the original durable result; altered/stale requests refuse.
Lost responses require status/replay, not duplicate work. No arbitrary SQL, command
or destination; no permanent public endpoint or mandatory cryptographic receipt
signing. Database administration stays local. Details remain qualification work.

Existing wrappers stay user-facing. Denied/deferred window starts return explicit
nonzero classified status (numeric choice not yet agreed), no payload success or
fabricated pipeline failure. Preserve existing workload exit statuses and existing
operation-specific skips/conflicts; distinguish window refusal in logs/notification
context. No schedule changes, automatic catch-up or new notification system.

## Failure dispositions

| Event | Required disposition |
| --- | --- |
| Registration/persistence failure | No unregistered launch or accepted capture; retain unresolved ambiguity |
| Killed wrapper/Compose client, surviving container/session | Keep accounting; do not resolve from client exit |
| Ordinary supervisor loss | Shared lock may vanish; record blocks false drain; qualified resolution required |
| Mac/SSH/direct-TCP interruption | Not equivalent to remote termination; routine unresolved or unfinished capture invalid |
| Holder/session loss or DB restart before attestation | Barrier lost/uncertain; invalidate; no reconnect-based repair |
| Guardian death or closed-window reboot | Live lock may be lost; durable closure persists; inspect/resolve only |
| Deadline/abort | Invalidate and cancel; confirm termination separately; no auto-reopen |
| Missing completion or lost acknowledgement | Status/exact replay; no guessed completion/new capture |
| Release/finalisation/seal failure | Keep separate dispositions; attested interval may survive but package/operation remains incomplete |
| Cleanup failure after resolved terminal container | Report cleanup debt; no false claim of running activity |

## Superseded proposals

- Host-only exclusion is supplemented by qualified FTWRL, not declared sufficient.
- Waiting exclusive flock is not the admission fence: durable closure under mutex is.
- Separate Mac/local locks are not a common atomic boundary.
- Controller/guardian/holder separation does not mandate three executables.
- A fresh owner command for every DB release is unnecessary when its precise
  condition was authorised at begin; host reopening still always requires the owner.
- A custom relay is not selected. General SSH tunnelling/EOF and Mac success are
  not accepted source-completion proof. Local file custody does not mandate client location.
- Initial capture does not inherit routine automatic dump retries.
- Uniform reboot rejection is replaced only by qualified clean-OPEN startup.
- PID/age cleanup, automatic window expiry/reopening and cryptographic signing
  requirements are not introduced.

## Separately authorised source-execution spike

After BE.1 closure and a new commission, compare:

| Candidate | Question to resolve |
| --- | --- |
| A: Mac dump client through bounded attributable connection route | Can all connections be registered, attributed, closed and barred from reopening with small maintainable machinery? No custom relay preselected. |
| B: production-local supervised dump client streamed to Mac | Can native process/DB completion be established while Mac creates/compresses/custodies files, with acceptable client format and source resource cost? |

Use synthetic DB.2 data and DB.4A restore only. Test actual client/options and
native definitions; exact connection attribution; orderly/ambiguous termination;
SSH/stream/client/holder loss; registration closure; no retries; backpressure and
bounded memory/disk/CPU observations. Compare implementation/dependency complexity
and resource use without extrapolating to production scale. Retain command/results,
qualified versions and rejected alternatives.

Select only a candidate proving every registered read ended and cannot restart,
with continuous holder attestation and matching five-file restore. Prefer lower
complexity compatible with OR.1 and existing Platform logic; owner approves selection.
Stop on unowned sessions, unbounded buffering, credential leakage, unsupported dump
format, unverifiable closure, hidden reconnect/retry or lost-proof promotion. If
neither meets the contract, return for owner review without weakening it. Do not
implement a production controller or run the spike under BE.1D.

## Proposed BE.2 onward roadmap — not authorisation

| Increment | Deliverable / acceptance gate |
| --- | --- |
| BE.2 planning and local foundations | Implement against the reconciled contract only after owner authorisation; versioned state, permissions, stable inodes, fault injection; no production activation |
| Atomic admission/lifetime | Actual concurrent Linux flock/systemd tests, both launch orders, persistence failures, nested contexts, surviving Docker work, descriptor inheritance and clean-OPEN reboot |
| Holder/deadlines | Dedicated no-reconnect session, actual termination and blocked-operation deadlines, persistence/attestation races, conditional release; no automatic host reopening |
| Source-execution spike | Separately authorised comparison above; prerequisite to remote implementation |
| Ordinary wrapper integration | Fixed routes, unchanged user-facing interfaces/schedules, classified defer statuses, supervised container/build/exec completion |
| Platform dependency delivery | Separate Platform commission; phase separation, pre-telemetry admission, installed-runtime compatibility and no capture retries; coordinated interface tests |
| Integrated synthetic acceptance | Mac modes, actual transport loss, durable replay, holder loss during dump three, invalidation, checksum/seal failures, DB.4A restore before bootstrap and owner release |
| Controlled production compatibility | Separate read-only authority: actual revisions, accounts, server/client/runtime, filesystem/systemd and supported operational estate; representative measurements for numerical deadlines |
| Controlled deployment/rollback | Owner-approved matched host/Mac/Platform versions; drain old work during installation; independent owner verification; operational acceptance |

Following final owner acceptance and separate implementation authorisation, common
authority foundations may be implemented against the agreed phase/identity/completion
contracts without preselecting a concrete relay. No integrated capture acceptance
before source mechanism qualification. A mixed-version participant must refuse;
never silently fall back to an unadmitted workflow. Rollback preserves durable
closure/unresolved records and evidence; do not remove the fence while active.
Resolve the window before reverting to nonparticipating wrappers. No migration,
privilege, schedule or production rollback operation is authorised here.
D.6.3 acquisition is a separate final gate, not a consequence of deployment.

## Design acceptance and outstanding implementation gates

| Gate | Status / owner evidence required |
| --- | --- |
| G01 consolidated design | Cross-repository contract agreement achieved against Platform `0e7be52d0f4cc680f48f4b474f9e474ecb28ce50`; owner accepted the consolidated architecture/contracts on 6 December 2026; G01 and BE.1 are closed at architectural design level |
| G02 deployed inventory | Owner verifies exact Infrastructure/Platform revisions, actual images/server, installed Mac runtime/client/options and schedules; repository inspection insufficient |
| G03 administrative authority | Owner-approved production-local interface and deployed privileges; no assumed RELOAD or application grant expansion |
| G04 supervision/permissions | Qualified transient systemd lifecycle, identities, constrained helper and protected paths; no permanent service assumed |
| G05 holder implementation | No reconnect/reset, acknowledged FTWRL, end/release ordering, independent deadlines and failure proof |
| G06 source mechanism | Owner-selected qualified A/B spike; concrete session attribution/completion and closure remain unresolved |
| G07 production deadlines | Representative measurements and explicit owner acceptance of drain/acquisition/capture/resolution limits |
| G08 estate/bypasses | Supported commands, remote writers, autonomous DB activity and residual privileged/procedural controls accounted for |
| G09 compatibility and Platform persistence | Versioned contract, durable identity-binding/replay semantics, installed-runtime verification and safe refusal across mixed versions; separately commissioned Platform design, no prescribed schema migration or duplicate Infrastructure authority state |
| G10 deployment/rollback | Synthetic gates, controlled rollout, preserved unresolved state, independent owner verification and operational acceptance |
| G11 actual recovery capture | Separate production authorisation, private custody/resources and matched image/restore compatibility; D.6.3 remains unauthorised |

G01 records architectural acceptance only. G02–G11 remain outstanding; none is
closed by BE.1 acceptance or permission to commence BE.2. D.6.3 Stage 2 and actual
production recovery-point acquisition remain unauthorised. Persistent
D.7 maintenance/cutover remains outside this roadmap's bounded implementation.
