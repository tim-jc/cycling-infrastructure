# L4 — Actual-estate recovery acceptance and closure

11 December 2026. **Owner-accepted and technically complete within rehearsal-only
scope.** Documentation reconciliation baseline:
`88a9f3243aaca8c0e08227424ae70c2279ff9b1d`. This records the owner's completed
exercise; it does not authorise another acquisition or a production transition.

L1–L4 establish the occasional, owner-supervised local recovery acquisition path.
L2/L3.1 synthetic qualification, the L3 compatibility assessment and this actual-estate
rehearsal are distinct evidence. The enduring [BE.1 design](bounded-backup-exclusion-design.md)
is preserved. M2–M4 remain suspended, not abandoned; their distributed supervision
and automated admission objectives are not qualified by L4.

## Recovery identity and retained material

| Item | Accepted identity |
| --- | --- |
| Recovery directory | `20261211T114308Z` |
| Capture UUID | `1dac44be929645c794311c8776ad2fdc` |
| Native dump prefix | `2026-12-11_114308` |
| Qualified acquisition tooling | `8fb2fed7c144f86426953cbe3277ce8e9b5f85c2` |
| Matched Platform revision | `7a877337924196558ceafaa89366300b12a5e9ab` |
| Isolated DB.2 project | `db2-l420261211121100` |
| DB.2 pinned MariaDB image index | `sha256:24e76fcec8c003a0362d0dd53f4806e7e79458d7fdeaf47437760e19496f5a9c` |

Private Mac root: `/Users/tim/Recovery/cycling/`:

- Sealed original: `20261211T114308Z/`.
- Separate restoration working copy: `working-20261211T114308Z/`.
- Operational/acceptance evidence: `l4-maintenance/`.
- Retained qualified tools: `tools-8fb2fed7c144f86426953cbe3277ce8e9b5f85c2/`.

The owner retains the production original at
`/home/tim/recovery/20261211T114308Z`. Production was not accessed during closure.
Do not move, modify, delete or rotate these materials. Retain the DB.2 estate for
Platform review; no teardown, bootstrap, migration, repair or application run is
commissioned. Sensitive material remains outside Git; no activity records, native
DDL bodies, credentials or OAuth state are reproduced here.

## Owner exercise and recorded outcomes

| Phase | Accepted observation |
| --- | --- |
| Maintenance entry checkpoint | `2026-12-11T11:36:13Z`, owner assertion |
| Command/candidate creation | `2026-12-11T11:43:08Z` |
| Recorded protected capture start | `2026-12-11T11:43:09Z` |
| Recorded capture end and database release | `2026-12-11T11:54:02Z` |
| Acquisition including packaging | **705.856 seconds**, owner-observed execution time |
| Maintenance exit confirmation | `2026-12-11T12:02:13Z`, owner assertion |
| Strict-host-key-checked SCP | Approximately **112 seconds**, owner-observed |
| Unmodified DB.4A restore | **1681.40 seconds** (28 minutes 1 second), owner-observed |

The command start and protected capture start are separate timestamps. The entry
checkpoint is not a precisely instrumented admission instant; the retained
`preparation-started-utc` is earlier, at 11:35:12 UTC, and is not maintenance entry.
Execution times are not total elapsed owner exercise time or a guaranteed recovery
SLA. The acquisition and restore logs retain successful completion markers but do
not independently record all quoted timing measurements.

Final state is `ATTESTED`, read registration `CLOSED`, resolution `RESOLVED`,
database release `RELEASED`, package `SEALED`, with a successful outer worker-exit
receipt and package verification. Exactly Admin, Raw, Reference, Silver and Gold
were captured; Stage was excluded. Both native image archives are included.
The external acquisition record explicitly states `NOT_CREATED_EXTERNAL_RECORD`,
`NOT_ADVANCED` and `NOT_RUN` for the routine Admin attempt, freshness and retention.
It substitutes for an ordinary backup-attempt record for **this acquisition only**.
Genuine restored Admin records remain the captured records; no attempt, success,
freshness advance or history was manufactured to describe the rehearsal.

The owner's separate maintenance-exit receipt records restored/verified Pi crontab,
healthy MariaDB/Grafana and both Mac backup-related launchd jobs enabled and loaded.
This corroborates the owner's assertion; closure did not independently observe
production state. It does not establish every mkdir-based lock was checked or
qualify automated general-purpose admission. Explicit launchd enabled overrides
may differ from the previous absence of overrides despite operational restoration.
The sealed record correctly does not itself authorise maintenance reopening.

## Fidelity and image recovery evidence

Fresh DB.2 provisioning/verification and the restore log record MariaDB 11.8.8 ARM64,
the pinned recovery image, six canonical schemas, restricted application grants
and event scheduler OFF. The owner independently verified an internal network,
no published host ports and no production/provider credentials. No fresh Docker
inspection was performed during closure.

DB.4A restored 50 base tables: Admin 28, Raw 12, Reference 2, Silver 6 and Gold 2.
Stage exists and was not restored. No ETL, bootstrap, migration, repair or production
scheduling was executed. The owner reported `L4_PROTECTED_METADATA_EQUAL` with no
normalisation, exclusions or corrective intervention. Closure independently compared
the two retained JSON documents and confirmed exact equality in all 13 sections:

| Section | Source and restored rows |
| --- | ---: |
| events | 0 |
| gold | 1 |
| identity | 1 |
| ledger | 20 |
| mapping | 1 |
| objects | 69 |
| raw | 1 |
| reference | 1 |
| routines | 0 |
| schemas | 5 |
| settings | 1 |
| source | 1 |
| triggers | 4 |

The owner's `L4_RESTORED_DDL_COLLECTED` and `L4_NATIVE_DEFINITIONS_EQUAL` results
cover five native restored schema-only dumps and a one-off strict textual
extraction/comparison. Closure compared the five retained source/restored extracted
pairs byte for byte: all equal, containing **50 table, 19 final view and 4 trigger
definitions (73 total)**. This includes the extracted security clauses/definers.
No SQL normalisation or differences were ignored. Extraction is specific to the
observed native dump representation; surrounding object-creation session settings
were not independently compared. Saved extraction pairs were reviewed, not regenerated.
Definition equality is not exhaustive functional object testing. Representative
data invariants are not exhaustive row-by-row data equivalence.

| Image | Selected image identifier | Recorded configuration digest |
| --- | --- | --- |
| Platform | `sha256:a3cca83922aadd208a29de6c2bf50c555ce39f80e18e76222f364107d449e1ba` | `sha256:ea9f47e5de79cc4d32d8ee84597d9a6293034c51734c53d559c2a388058a033b` |
| MariaDB | `sha256:efb4959ef2c835cd735dbc388eb9ad6aab0c78dd64febcd51bc17481111890c4` | `sha256:39093ee431f9e8c7f0417504680467ad18b3da2c0c89789a758cea7554c76070` |

Both native load logs report these selected IDs. Retained
`image-recovery-verification.json` records Linux/ARM64, selected ID resolvability
and rootfs-layer equality for both; its expected configuration digests agree with
the acquisition record. Its inspected IDs are selected IDs, not independently
reported post-load configuration digests. Do not infer an additional post-load
configuration-digest assay from those fields. Recovery used the existing local
Docker image store, not a proven empty store. Neither recovered image was started.

## Closure inspection and limitations

Codex performed local evidence inspection only, after the independent owner exercise:

- Rehashed all **34** `PACKAGE-SHA256SUMS` entries and five dump-manifest entries in
  each of the sealed original and working copy. No recovery execution was repeated.
- Checked zero worker exit, UUID agreement and package/state hash binding in each
  `execution.json`; final state dispositions matched acceptance.
- Confirmed the four retained source/destination receipt hashes are identical and
  match both local copies. The production source was not recontacted.
- Confirmed acquisition-record tool hashes and the retained tools manifest match
  the qualified Git tooling revision; metadata and extracted definition pairs agree.
- Reconciled native load logs and image-verification flags with the acquisition record.
- Observed mode 0700 on the Mac root, both copies, maintenance evidence and tools.

No contradictory integrity result was found. Retained completion/timing assertions
are not silently upgraded into a new operational test. No production access,
database queries, image loads, additional recovery tests or resource teardown occurred.
The local inspection summary is at
`/private/tmp/l4-closure-20261211/evidence-review.json`; the authoritative original
materials remain at the private locations above. No new manifest was written into
or substituted for existing recovery evidence.

Custody is accepted by the owner for this temporary exercise: Mac location outside
iCloud-synchronised Documents, FileVault enabled, private permissions, Time Machine
disk disconnected, and temporary unencrypted Pi staging explicitly accepted.
Permissions were corroborated locally; encryption, backup disconnection and the
owner's custody decisions are not a newly conducted closure audit. Disconnection
is not a durable backup exclusion. Before reconnecting backup/sync destinations or
retaining the materials longer term, the owner must decide approved retention,
backup coverage/access, Pi copy lifetime and any migration to longer-term custody.
No deletion, relocation, encryption change or backup-policy change is authorised.

## Reconciliation and authority

See the standalone [Infrastructure–Platform handover](local-recovery-platform-handover.md).
The verified isolated estate and matched application material are available for
Platform's separately commissioned D.6.3 Stage 2 checks. Platform owns actual-estate
transition validation, rollback rehearsal and overall D.6.3 acceptance. Additional
Platform baseline/dependency checks must be explicit; Infrastructure fidelity evidence
does not imply provider/OAuth continuity, migration or transition acceptance.

**D.7 needs a fresh rollback acquisition under its own continuous maintenance
boundary.** This rehearsal point, followed by maintenance exit, is not that rollback
point. No production transition/deployment, D.6.3 or D.7 execution is authorised by
this closure. L4 is accepted; documentation awaits owner review and explicit commit
authority. No commit or push is commissioned here.
