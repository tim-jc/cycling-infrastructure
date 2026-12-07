# BE.1D — Bounded recovery-point contract

6 December 2026 · **Owner-accepted recovery-point design contract; BE.1 closed.**

This defines the artefact accepted from the [bounded exclusion design](bounded-backup-exclusion-design.md),
not a command to acquire it. Platform review baseline was
`0e7be52d0f4cc680f48f4b474f9e474ecb28ce50`; Infrastructure accepted the minimum
catalogue and finalisation amendments below. No material architectural disagreement
remains. The owner accepted the consolidated contract on 6 December 2026 and
closed BE.1 at architectural design level; executable qualification and production
operational acceptance remain outstanding. BE.2, D.6.3 Stage 2 and actual production
recovery-point acquisition remain unauthorised. See the [Platform contract](bounded-backup-platform-contract.md)
for phase ownership. D.6.3 acquisition, production compatibility and operational
acceptance remain outstanding. Do not confuse existing routine backup success with
acceptance of this recovery-point contract.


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

## Identity and inventory

Bind one unique recovery identity to its window, capture, attempt, read-plan and
request identities. A timestamp-compatible filename prefix may remain for existing
restore interfaces; it is not the unique authority identity. Exactly five matched,
nonempty logical dump members are required:

- `cycling_platform_admin`
- `cycling_platform_raw`
- `cycling_platform_reference`
- `cycling_platform_silver`
- `cycling_platform_gold`

Exclude Stage. DB.4A can still restore supported historical four-file sets, but such
a set does not satisfy this commission. Reject mixed prefixes, extra members,
symlinks, failed required reads, invalid gzip, checksum mismatch or invalid capture.

For each file retain exact basename, database, SHA-256, compressed byte count and
streamed uncompressed byte count, read identity/result and qualified client/options.
Do not rely on gzip's size listing for large-file uncompressed sizes. Verify gzip
integrity and checksum exact membership. Include a package evidence inventory and
checksums for metadata and recoverable image material. Preserve originals; no
checksum manifest may be regenerated to disguise a mismatch.

## Matching application and database evidence

| Evidence | Required binding and responsibility |
| --- | --- |
| Deployed application | Exact actual deployed Git revision and verified correspondence to selected image; Infrastructure. Repository HEAD alone insufficient. |
| Recoverable image | Immutable image identity/digest plus verified retained image material or demonstrated immutable retrieval; hash archive/material. Local image ID or mutable tag alone insufficient. Record architecture/runtime versions. |
| Database | Actual MariaDB version/build, server and schema charset/collation, SQL mode, time zones and other agreed restore-relevant settings; verified catalogue, definitions/definers/triggers and engine inventory. |
| Migration | Admin migration ledger and checksums bound to exact application migration material; Platform owns semantics. Do not bootstrap to manufacture compatibility. |
| Data verification | Agreed pre-bootstrap counts/signatures and representative canonical/control/data invariants sufficient for matching restore verification; Platform specifies meaning. |
| Configuration | Allowlisted nonsecret effective configuration and configuration revision/identity; no unrestricted environment, credentials, tokens, approval keys or secret-derived digests. |
| Authority | Acquisition, closed/resolved source-read set, continuity/end attestation, DB-release and owner host-release receipts; exact identity/generation links. |

## Minimum protected metadata and invariant catalogue

The agreed minimum is a versioned read plan, not deep validation under FTWRL.

| Protected evidence | Minimum content and bounded approach |
| --- | --- |
| Database/dump-session settings | Actual server version/build; relevant global and dump-session SQL mode, charset/collation and time zones; five schema defaults and relevant name-handling/restore settings. Allowlisted scalar/catalogue reads. |
| Five-schema object and engine inventory | Object names/types, base-table engines/collations, views, triggers, routines and persistent event inventory. Metadata estimates must not be presented as exact row counts. If required events exist, explicitly review dump coverage: current flags do not include `--events`. |
| Migration ledger | Ordered version, filename, checksum and applied timestamp; bind to exact deployed migration material. |
| Prepared attempt | Primary-key lookup of the exact prepared attempt and honest RUNNING state, bound to capture identity. |
| Representative recovery invariants | Small, explicitly selected indexed lookups spanning nonsecret source/account association, activity source-map/identity relationships, selected Raw/Silver/Gold and control/revision facts; bounded small Reference/control counts or signatures where justified. Select keys against the actual deployed schema. Known crop identity is an observed baseline, not a forced target value. |
| Native definitions | Complete required DDL, definers, security characteristics, trigger/routine definitions. Reuse qualified dump contents where sufficient rather than duplicate all SHOW CREATE reads. |

Exact queries, representative keys, deployed-schema compatibility, metadata
coverage and access-plan qualification remain implementation dependencies. Small
result size does not establish low query cost: unqualified MAX, aggregates and joins
are not automatically bounded. Any necessary expensive protected query needs explicit
justification and measurement before approval.

Default exclusions from the protected interval: whole-estate exact counts,
full-table checksums, deep validation, historical coverage scans and canonical/Gold
recomputation. Do not replace a required exact result with an estimate. Complete
dumps/checksums preserve bytes, not independent proof of logical completeness;
qualified dump behaviour, successful restore and meaningful comparisons remain
required. Do not add an unqualified SQL parser to manufacture dump-derived counts.

The catalogue establishes matching recovery evidence. Broader isolated-estate
D.6.3 acceptance separately requires population/completeness accounting, transition
assessments and approved worksets, crop/sample checks, canonical/Gold comparisons,
interruption/continuation/matched rollback and workload resource measurements.
Synthetic OR.5 alone does not discharge actual-estate prerequisites, including
secure secret delivery/native Keychain qualification or an accepted alternative,
supported operating mode, authorised provider adapter, provider account continuity,
actual custody/recovery verification, exclusion and capacity qualification.

Credential recovery is separate from database rollback; do not export or restore
OAuth state through this package as a substitute for its approved procedure.

## Protected reads versus later local work

Under exclusive host exclusion **and FTWRL**: all five dump reads; source ledger,
catalogue/definition/data-signature and required database settings reads. Record
those descriptors before execution. Complete and close them before end attestation.
No later metadata lookup may silently extend an already attested source interval.

Under host exclusion, identity evidence for the exact deployed revision/image,
nonsecret configuration and runtime can be established without requiring FTWRL for
local non-database operations. Capture the binding while deployment/config mutation
is excluded. Export/copy the already identified immutable image material before
host reopening, or demonstrate verified immutable retrieval; do not later resolve
a mutable tag and call it matching material.

After every required read is successful AND positively resolved, source-read
registration is closed and end attestation is durable, FTWRL may be released under
the recorded owner condition. A failed-but-resolved read or successful client with
unresolved source work cannot attest success. Invalidity is irreversible. Local SHA-256, streamed decompression, inventory/gzip
checks, material verification and sealing may continue. Host admission remains
closed until explicit owner release. Post-capture Admin finalisation is separately
permitted only after positive source-work resolution, established DB-barrier
release and explicit Infrastructure post-barrier permission. Failed/invalid capture
may instead follow the bounded failure-resolution path, without fabricated success
attestation or a complete manifest; host admission stays closed in either case.

## Four separate dispositions

| Disposition | Meaning |
| --- | --- |
| Capture validity | Authority proved the complete protected source interval; INVALID is irreversible for that capture ID. |
| Package seal | Exact local files, identities and required evidence passed integrity checks. Guardian receipt does not claim independent inspection of the Mac filesystem. |
| Admin finalisation | Live attempt/run/reconciliation telemetry completed or failed; cannot create coherence or rewrite the captured RUNNING attempt as success. |
| Host release | Explicit owner authorisation and completed reopening handoff; neither database unlock nor package success implies it. |

A successful capture attestation binds source-read identities/results; a subsequent
seal binds that receipt to exact local file hashes/material. Keep release receipts
as linked immutable records rather than rewriting sealed capture originals.
Lost responses are retrieved by durable identity/replay, not replacement work.
Finalisation/seal failure after attestation does not by itself refute the earlier
interval, but no incomplete package may be promoted as accepted recovery material.

See [P-C06 dispositions](bounded-backup-platform-contract.md#p-c06-success-and-failure-dispositions)
for successful capture with separate observability outcomes, resolved failure,
unresolved activity/release, uncertain finalisation transactions and failure before
attempt creation. No manifest, historical attempt or successful recovery point may
be manufactured to finalise failure.

## Private custody and failed evidence

Apply accepted OR.1 custody before private material exists: new private directory
outside Git under the approved audits location, umask 077, resolved nonsymlink
paths, checked ownership/modes/ACLs, actual encrypted-volume protection and verified
absence of unintended cloud sync/sharing/export. Mode bits alone do not prove this.
Use verified host keys and explicit inventory/checksums across host boundaries.
Mac-local files need not travel through production merely to reuse a transfer tool.

Keep immutable owner-controlled originals outside rotating backup storage; operate
on separate working copies. Pair database checkpoints with needed application and
Stage evidence without including disposable Stage in the database dump inventory.
Keep logs/derived outputs and later checkpoints separate. Retain incomplete or
interrupted captures with invalid disposition for investigation; never repair them
by mixing later dumps or reacquiring FTWRL. Owner disposal follows OR.1 retention
and provenance requirements; no new archive service is introduced.

## Restore acceptance boundary

Reuse shared dependency-aware DB.4A restore into a fresh verified isolated DB.2
target, using the exact checksum inventory and qualified native dump family.
Before application bootstrap, verify ledger, database/catalogue settings,
definers/views/triggers, required invariants and matching application material.
Unknown format, mismatched image/configuration, unexpected data or insufficient
resources stops acceptance. Do not migrate or repair to obscure a restore defect.

Use immutable originals for a new rollback target, not overwrite the only working
copy. Matching historical application checks must use a verified non-writing path
and appropriate isolated read-only authority; the default daily image entrypoint
is not a rollback check. Provider connectivity, production credentials and live
acquisition are excluded from the rehearsal. Actual estate resource headroom and
application/image compatibility require separate owner-approved evidence. Synthetic
BE.1B.2 capture/restore timings do not size this recovery exercise.
