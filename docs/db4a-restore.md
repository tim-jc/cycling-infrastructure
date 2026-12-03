# DB.4A — Dependency-aware logical restore

3 December 2026 · Infrastructure baseline `f2511ee98eb9a0feaa514762edb9d0ee3bc40115`.
DB.4A was formally owner-accepted and closed on 3 December 2026.

The retained synthetic DB.4 Admin dump installed its native temporary
views successfully. Its final operational-debt view failed with error 1146
because the Admin-first import had not yet loaded Raw. The accepted DB.3
fresh-bootstrap correction is separate. August bare-metal rehearsal
acceptance remains valid for its historical schema.

## Layout and phases

The existing four- and five-file backup naming and import order are
unchanged: Admin, Raw, optional Reference, Silver, Gold. Stage is provisioned
but not imported. The four-file layout leaves Reference provisioned and
empty. No production backup generation change is included.

The restore command checks membership, nonempty regular files, gzip
integrity, the target safeguards and an optional SHA-256 manifest (mandatory
for DB.2). It prepares the complete plan before sending SQL to MariaDB.
The planner recognises the native line-oriented MariaDB dump envelope
exercised here: database and session headers, temporary view markers,
a contiguous final-view suffix, paired placeholder/final names, and
native session resets and completion footer. It is not a general SQL
parser or a sandbox for untrusted SQL. Unknown envelopes and ambiguous
view sections are refused; only trusted backup sets are in scope.

1. Load foundations in the original order. This keeps base DDL, rows,
   native placeholders and triggers in their original relative positions.
2. Install the deferred final views in dump order after all foundations.
   Preserve original view bytes, database context, definers,
   executable comments and session setup/reset. No `--force`, definer
   rewriting or checkout SQL replacement is used.
3. Run the existing read-only restore checks. Application acceptance
   still requires catalogue, data and behaviour checks before bootstrap.

Check-only now plans the full set without importing it. Python 3.10+
and enough private temporary storage are required on the restore host.
The staging directory under `TMPDIR` (or `/tmp`) contains roughly one
uncompressed copy of the set plus a small duplicated session envelope.
Plan disk capacity using uncompressed sizes, not gzip sizes. Input
is streamed with a 64 MiB physical line limit; unsupported larger lines
are refused. Temporary files are cleaned on normal exit, errors, INT and
TERM. An uncatchable termination can leave a private staging directory
and a stale lock; inspect both under the recovery runbook before cleanup.
No phase failure emits `Restore complete.` A partial import is not
resumable: preserve logs and use an explicitly verified fresh target.

The historical verification is a **synthetic four-file layout generated
from the tested 11.8.8 dump family**, not a claim about every historical
dump client or retained production set. Older or alternative native
formats need their own test before acceptance.
Actual production backup compatibility and recovery resource requirements
remain unverified and must be addressed before historical production
migration. DB.4B (native multi-database backup feasibility) is a priority
backlog item, not a blocker to resuming Q6.1 development. It is not started.

## Codex verification

On Mac Docker Desktop, the current and synthetic historical sets restored
on new MariaDB 11.8.8 ARM64 targets under `cycling@%`. Before bootstrap,
19 Admin views retained `SQL SECURITY DEFINER` and `cycling@%`, representative
cross-schema view queries succeeded, sampled foreign-key relationships
reconciled, and each of the four Silver triggers rejected its intended
mutation. Reference and Stage held the expected content for each layout.
The original five-file backup hashes verified before and after the exercise.

Unsafe target, mismatched manifest, invalid gzip, unsupported layout and
nonempty targets were refused. A deliberately failing Gold import emitted
no success marker and its partially populated target refused a second
restore. A mid-stream process kill was not exercised. The mocked restore
compatibility and recovery workflow tests passed. No production backup
or Platform bootstrap was used.

## Independent owner verification — 3 December 2026

The owner independently ran the Mac Docker Desktop verification and
reported successful completion with `DB4A_DISPOSABLE_VERIFIED`.
The owner formally accepted DB.4A on that evidence. This is separate
from the Codex verification above and does not extend its compatibility
or mid-import termination coverage.

## Repeatable Mac verification procedure

Use only the already generated synthetic DB.4 backup directory (unprefixed
`cycling_platform_*.sql.gz` files and their `SHA256SUMS`). The test copies
those artifacts, verifies their original hashes, and provisions fresh
disposable projects. The base name below must be unused; the script appends
`c`, `h` and `b` for current, historical and failed-import cases.

```sh
cd /Users/tim/Documents/Cycling/cycling-infrastructure &&
bash tests/verify_db4a_disposable.sh \
  /private/tmp/db34-correction.yERZiKc1/fresh/backup \
  "$HOME/Documents/Cycling/audits/db4a-owner-run-1" db2-owner4a
```

Expect `DB4A_DISPOSABLE_VERIFIED` after both successful restores and the
refusal checks. Evidence is in the new output directory. If a test stops,
do not rerun into the same project or evidence path. Preserve logs and
clean up the specifically named failed project using the accepted
`bash scripts/db-assurance.sh down db2-RUN` command after inspection.

## Shared Platform integration interface

Platform DB.4 should stage copies of its synthetic dumps under a single
timestamp prefix (for example
`2026-12-03_120000_cycling_platform_admin.sql.gz`). Generate a SHA-256
manifest over those staged basenames; do not change the originals. After
provisioning the two fresh DB.2 targets, replace the runner's manual
per-schema import with this same Infrastructure restore command:

```sh
bash /Users/tim/Documents/Cycling/cycling-infrastructure/scripts/restore_platform_database.sh \
  --confirm-empty-target --db2-project db2-owner342 \
  --manifest /private/tmp/db4a-stage/SHA256SUMS \
  /private/tmp/db4a-stage/2026-12-03_120000
```

The caller supplies the staged input and keeps its original evidence.
The DB.2 flag selects only the verified disposable restore service on
local Docker Desktop; it is not an override of the production hostname
or Compose checks. Keep Platform's pre/post-restore comparisons and
trigger, view, identity and write checks. Run them before attempting
bootstrap. Platform repository integration is a subsequent commission.
