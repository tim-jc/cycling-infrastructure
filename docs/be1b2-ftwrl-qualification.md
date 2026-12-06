# BE.1B.2 — Disposable FTWRL qualification closure

6 December 2026 · **Owner-accepted and closed within the qualified experimental scope.**

The owner reviewed and accepted the closure record and evidence inventory on
6 December 2026, and independently verified both checksum inventories on the Mac.
BE.1B.2 is accepted only for the explicitly qualified experimental scope below.
Codex executed the experiments; the owner independently verified evidence integrity,
not experimental behaviour. No independent owner experimental rerun occurred.
Production holder design, production compatibility and operational acceptance
remain outstanding. Overall BE.1 remains open. BE.1C and BE.2 remain unauthorised.

## Evidence and provenance

Following the separation used in [DB.2](db-assurance.md) and
[DB.4A](db4a-restore.md), this document records the qualification and its limits;
[the retained evidence](../tests/evidence/be1b2-ftwrl/) contains synthetic inputs,
commands and observations. The nested evidence directory is a new scoped location,
not a claim that a pre-existing review-directory convention existed.

The experimental Infrastructure revision was
`39ce8d18485c71f173ecf7f3db649e3ae6f9e3d1`. Platform was inspected initially at
`9edf0cd2606805ab44dce10e96c26b05a93e2d19` and concurrently advanced to
`f532e96924a02da19bda2726dba5187098492ec5`. Platform development was not modified
by the experiment. These are repository observations, not deployed revisions.

Retention verification read the existing `/private/tmp/be1b2-evidence/` tree:
all 50 manifest-listed files matched; none were missing or extra; no symlinks
were present. All five gzip files passed decompression and matched their retained
uncompressed originals. The nested capture checksum manifest also verified.
The SHA-256 of the original `EVIDENCE_SHA256SUMS` is
`587a148d36c75a9ed9b38456a9c6f7d747537e40bbec6b5df6be9cd274d63bb1`.
No experiment was rerun to prepare retention.

## Accepted permanent inventory

All paths below are under `tests/evidence/be1b2-ftwrl/`.

| File | Purpose |
| --- | --- |
| `REPORT.txt` | Unmodified experimental report, including scope and failed-attempt history |
| `qualify.py` | Unmodified final synthetic qualification harness |
| `supplement.py` | Unmodified supplementary checks, including corrected queued-DDL capture |
| `results.json` | Detailed SQL outcomes, roles, states, errors and timings; historical duplicate supplemental records preserved |
| `restore.log` | Actual DB.4A capture restore evidence before Platform bootstrap |
| `effective-options.txt` | Client-reported options with the explicit test flags |
| `acceptance.json` | Recorded ten behavioural dispositions; read together with this record's qualifications |
| `environment.log`, `final-environment.log` | DB.2 provisioning and final isolation/settings/account verification |
| `cleanup-check.txt`, `teardown.log` | Final mode/transaction/session checks and scoped resource removal |
| `original-evidence.tar.gz` | All 50 original files plus their original manifest, including successful/interrupted synthetic dumps and failed-attempt logs/helpers |
| `EVIDENCE_SHA256SUMS` | Original-tree manifest, unchanged; verify against extracted archive, not the curated directory |
| `RETENTION-VERIFICATION.json` | Codex retention integrity observations |
| `REPRODUCTION.txt` | Verification and reproduction prerequisites, hazards and explicit path-substitution rules |
| `SHA256SUMS` | Checksums for the permanent package files, excluding itself |

Exact copies and archive members were compared with the source bytes. Archive
filesystem owner/timestamps and gzip filename metadata were normalized to avoid
unnecessary machine metadata; file contents and harness criteria were not changed.
The source evidence remains untouched. Raw synthetic dumps are compressed in the
archive rather than duplicated as large uncompressed repository files.

## Sensitive-information review

Review covered the original inventory, scripts, reports, SQL/results and logs,
including decompressed capture content. No credential values, private keys,
production configuration values, private activity data or production database
exports were identified. Credential-related matches were environment-variable
references and explanations of generated disposable credentials. The SQL payloads
are synthetic counters, repeated text, fixture definitions and a fabricated ledger.

Historical absolute user/checkout paths and local tool/socket paths remain inside
unchanged archival scripts and provenance. They are portability limitations, not
configuration to reuse against production. They were not silently rewritten.
No unrestricted environment or container inspection output was retained.
Reproduction notes describe reviewed working-copy substitutions; the archival
harness is not a portable, supported operational command. Archive metadata carries
no original filesystem user/group identity. No credential access was performed
for this retention review.

## Qualified configuration

- Standalone `11.8.8-MariaDB-ubu2404`, Linux ARM64/aarch64, pinned image digest
  `sha256:24e76fcec8c003a0362d0dd53f4806e7e79458d7fdeaf47437760e19496f5a9c`.
- Actual local `mariadb-dump` 13.0.2, client 10.20 for osx10.23 ARM64.
  The `mysqldump` alias reported that version but was not separately exercised.
- Synthetic Admin, Raw, Reference, Silver and Gold; Stage was not captured.
  Source and fresh restore volumes were separate; internal network, no published
  database ports and no production connectivity or credentials.
- Tested flags: `--no-defaults --protocol=SOCKET --socket=<private-relay>`
  `--user=cycling --default-character-set=utf8mb4 --single-transaction --quick`
  `--routines --triggers`. The relay entered only the disposable source loopback.
- Client help reported `lock-tables TRUE` alongside `single-transaction TRUE`;
  runtime statement tracing was not performed. Qualification concerns the tested
  invocation, not an inferred source-side command sequence. No `--events`,
  `--master-data`, `--flush-logs`, `--lock-all-tables` or dump `--force` was used.
- InnoDB and bounded Aria coverage; cross-schema view, stored procedure, trigger,
  fabricated migration ledger and a disposable scheduled event.
- Generally two-second session lock waits, with selected thirty-second queued
  cases; independent observers, SQL completion markers and bounded cancellation.

## Ten dispositions

| Experiment | Disposition and exact qualification |
| --- | --- |
| E01 — Existing transaction | **Pass, scoped.** FTWRL acquired with an open uncommitted cross-schema transaction. Further DML and commit blocked. Independent reads saw committed values. A separately queued commit resumed after release. This does not prove transaction drain. |
| E02 — Ordinary writer | **Pass.** INSERT/UPDATE/DELETE blocked with error 1205; Aria and ledger UPDATE also blocked; protected values remained unchanged. |
| E03 — Privileged writer | **Pass.** Disposable root UPDATE blocked with 1205; no ordinary administrative DML bypass observed. This does not prevent an administrator killing the holder. |
| E04 — DDL and definitions | **Pass for tested statements, with deadline qualification.** CREATE/ALTER/DROP/RENAME/TRUNCATE TABLE, CREATE OR REPLACE VIEW, DROP PROCEDURE and DROP TRIGGER blocked and protected objects survived. DROP PROCEDURE exceeded its configured two-second session wait; the harness issued independent KILL QUERY after a six-second completion deadline and received 1205. This is not proof of every DDL form or a reliable session-only deadline. |
| E05 — Capture/restore | **Pass.** Five sequential independent dumps completed with the same holder. DB.4A restored the checksummed five-file set into a fresh target before bootstrap; cross-schema values, view, callable routine, trigger definition/function, Aria, ledger, payload count and settings verified. The subsequent trigger-function probe was a synthetic-only write after read-only restore checks. |
| E06 — Readers/queued DDL | **Pass for the tested queued ALTER shape only.** Nonlocking SELECT, SHOW CREATE, ledger reads and an actual Raw dump completed while ALTER waited for the backup lock. Queued ALTER was explicitly cancelled with 1317. No general guarantee that arbitrary metadata-lock queues cannot obstruct capture reads. |
| E07 — Holder loss | **Pass.** Holder killed during third dump; writes resumed and all dump clients still exited zero. Raw retained 10 while Gold captured 77. Test-only sticky validity check refused promotion; reacquisition did not reset it. No production continuity protocol was implemented. |
| E08 — Explicit release | **Pass.** Original-session UNLOCK TABLES permitted ordinary writes; queued commit resumption also demonstrated. Final checks and scoped teardown removed experimental resources. |
| E09 — Autonomous event | **Pass for the tested event.** Event worker waited for backup lock; value stayed stable during FTWRL and advanced after release. Event removed and scheduler returned OFF. No replication inference. |
| E10 — Comparisons | **Pass.** BACKUP STAGE through BLOCK_COMMIT permitted uncommitted UPDATE but blocked commit; Boolean read_only rejected the ordinary writer with 1290 and permitted root UPDATE. Modes were reset. |

Earlier observer-connection harness failure, definition-wait interruption and an
unsupported optional client flag are retained, not counted as successful tests.
For duplicate E06 supplemental records, the last corrected successful invocation
supersedes the earlier client-side exit-7 failure. No record was deleted to make
the result appear successful.

## Material design findings

1. **Successful individual dump exits do not establish cross-database coherence
   following barrier loss.** The interrupted capture had mismatched Raw/Gold
   values despite zero dump exits. Reacquisition cannot validate that capture.
2. **Session-level lock timeout is insufficient as the sole operational deadline.**
   The observed definition wait required an independent bound and cancellation.

A subsequent holder design must address both: dedicated production-local
non-reconnecting ownership, acknowledged acquisition, continuous same-session and
server-instance evidence, host admission/drain, bookkeeping outside capture,
independent deadlines, failure invalidation, explicit database release and
separate owner-controlled host reopening. These are design requirements, not
implemented guarantees in this package.

## Boundaries and verification status

Five dump durations summed to 0.723 seconds; DB.4A restore took 5.377 seconds.
These are synthetic measurements only. No production-scale performance, server
restart, replication, Galera, untested engine, every definition form, production
transport or real-estate correctness qualification is claimed.

**Codex evidence:** executed synthetic experiments; inspected SQL and restore
outcomes; recorded cleanup; verified retained hashes/inventory and reviewed
contents. Retention does not independently repeat or corroborate the experiment.

**Independent owner integrity verification — 6 December 2026:** the owner
reported successful completion of both exercises on the Mac:

- Permanent package verification against `SHA256SUMS`.
- Original archived evidence verification against `EVIDENCE_SHA256SUMS`, after
  extraction into a fresh private temporary directory.

Both passed. The owner reviewed and accepted this closure record and evidence
inventory. This independent integrity verification is distinct from Codex's
experimental execution and retention checks. No independent owner experimental
rerun occurred; owner acceptance does not broaden the experimental coverage.

**Final closure:** BE.1B.2 is owner-accepted and closed within its explicitly
qualified experimental scope. Experimental evidence, qualifications and original
harnesses remain unchanged. Overall BE.1 remains open. Production holder design,
production compatibility and operational acceptance remain outstanding.
BE.1C and BE.2 remain unauthorised. No push, deployment, production access or
production implementation is authorised by this closure.
