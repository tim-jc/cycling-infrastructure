# Matched recovery acquisition

Use this occasional, owner-supervised procedure for a fresh rollback point. It does not replace scheduled backup or authorise a capture. See [decisions and limits](local-recovery-acceptance.md). A terminal multiplexer survives disconnection; it does not prove drainage, holder continuity or crash safety.

## Before any production execution

Obtain explicit owner authority for this host, capture and maintenance interval.
Verify Pi OS/Python 3.9+, Docker/Compose, native MariaDB 11.8.8 ARM64, gzip, setsid,
GNU timeout, administrative session visibility/cancellation, filesystem sync and
exact container/image identities. The fixed catalogue must match the deployed
schema and its selected primary-key query plans must be reviewed/measured. Refuse
untested engines, any persistent event, missing catalogue sections or >1000 rows
in a catalogue/ledger section. Native definitions are in the dumps; this slice
refuses events rather than silently omitting them. A different server/client,
required event, schema or query plan needs review, not an override.

Recheck free space and inode headroom immediately
before use; estimate both database artifacts and uncompressed image exports,
retain a reserve (default 1 GiB, choose a larger owner-approved value), and allow
for verification and OS logs. The stream checks free space every half-second;
image export requires twice reported image size plus 1 GiB headroom. Concurrent
storage consumers/hardware faults can still exhaust space: failure rejects the
package. Source native process deadlines and the overall worker deadline are
finite, but kernel/filesystem stalls are not hard real-time guarantees.

For each future acquisition, establish the approved private Pi staging filesystem,
owner, permissions/ACLs, encryption-at-rest posture and exposure through backups,
sharing/sync. Mode 0700/0600 alone is not encryption. Record the owner's accepted
Pi custody decision before private data is written; no new encryption system is
prescribed. On the Mac apply encrypted-volume and no-unintended-sync checks
under the approved audits location. Never put artifacts in Git or rotating backups.
Credentials, OAuth state, unrestricted environment/Compose inspection, approval
keys and secret-derived hashes are excluded from acquisition records.

## Enter maintenance and positively drain

1. Save the exact existing Pi crontab and Mac backup launchd loaded/enabled state
   privately. Establish persistent maintenance exclusion and suspend the routine, Analytics,
   affected consumers, any legacy jobs and both Mac backup agents using their
   supported owner interfaces. Also
   inspect other applicable crontabs/timers and currently started jobs. Do not infer
   actual installed state from repository scheduling examples.
2. Explicitly prohibit concurrent manual deployment/build/config replacement,
   ingestion, repair/backfill, Reference publication, validation, analytics,
   restore, routine backup and direct database writes for the whole interval.
   Account for remote clients, other operators and autonomous activity. If the
   owner cannot control a writer/identity mutation path, do not acquire.
3. Confirm the scheduled/interactive wrappers, builders, ephemeral Platform,
   analytics and publisher containers and their children have finished. Review
   named locks and their owners; do not delete locks by age. Inspect database
   processlist AND open transactions/pending DDL. Idle processlist rows alone do
   not prove absence of an open transaction. Resolve ambiguity before continuing.
   Check event/replication/autonomous activity explicitly. The command additionally
   refuses active pre-existing sessions; it cannot establish all maintenance facts.
4. Record verified host, local Unix Docker context/endpoint, full MariaDB container
   ID, exact MariaDB and Platform image IDs, deployed Platform Git revision and
   configuration identity. Verify correspondence to deployment evidence, not HEAD
   or a mutable tag alone. Preserve those immutable image IDs through export.

Owner command examples below are for a separately authorised maintenance window,
not authority to start maintenance. On the Pi, save `crontab -l` privately, use `crontab -e`
to suspend the reviewed Cycling entries, then save/review the resulting crontab.
Do not use `crontab -r` or reinstall schedules as an exclusion mechanism.

On the Mac, the installed labels are `com.tim-jc.cycling-platform-backup` and
`com.tim-jc.cycling-platform-backup-health`. Record `launchctl print-disabled
"gui/$(id -u)"` and each label's loaded/running state before changing anything.
For each reviewed label, the standard suspension commands are:

```sh
launchctl disable "gui/$(id -u)/com.tim-jc.cycling-platform-backup"
launchctl bootout "gui/$(id -u)/com.tim-jc.cycling-platform-backup"
launchctl disable "gui/$(id -u)/com.tim-jc.cycling-platform-backup-health"
launchctl bootout "gui/$(id -u)/com.tim-jc.cycling-platform-backup-health"
```

Do not treat every command error as successful absence. Bootout can interrupt an
active job; drain it before unloading and positively resolve its processes and
DB sessions before capture. Do not run the installer's uninstall command or remove credentials.
On separately authorised maintenance exit restore only approved schedules and the prior
launchd enabled/loaded states. For a previously enabled and loaded label this
means `launchctl enable gui/UID/LABEL`, then `launchctl bootstrap gui/UID
"$HOME/Library/LaunchAgents/LABEL.plist"`. Do not enable a previously disabled job.
These manual steps are deliberately not an automated admission system.

Useful fixed drainage reads through the existing protected administrative client:

```sql
SELECT ID,USER,HOST,DB,COMMAND,TIME,STATE
FROM information_schema.PROCESSLIST WHERE ID<>CONNECTION_ID();
SELECT trx_mysql_thread_id,trx_state,trx_started FROM information_schema.INNODB_TRX;
SELECT EVENT_SCHEMA,EVENT_NAME,STATUS FROM information_schema.EVENTS;
```

Avoid unrestricted query text/environment dumps in evidence. Review replication
and unexpected background activity separately; do not alter it to make checks pass.

Do not stop MariaDB to capture. Grafana/MCP read-only consumers can remain only if
the owner has verified their grants and their queries do not obstruct bounded
acquisition. The code never kills by shared username. Unknown new DB sessions or
changed baseline sessions cause unresolved refusal, even if believed benign.

## Prepare and invoke locally under tmux

Create a new private, physical nonsymlink staging parent. Use `umask 077`, directory
0700 and owner-controlled 0600 files; check all parents, ownership and ACLs.
Prepare a nonsecret JSON file with exactly these fields:

```json
{
  "owner": "owner identity",
  "authority": "approved acquisition reference",
  "maintenance_entered_utc": "2026-12-07T00:00:00Z",
  "schedules_suspended": true,
  "drainage_verified": true,
  "custody_acknowledged": true,
  "nonsecret_configuration": {
    "configuration_revision": "verified revision",
    "runtime_architecture": "linux/arm64",
    "runtime_versions": "verified nonsecret runtime summary"
  }
}
```

These are owner assertions, not automated proofs. Do not insert secret values.
Use the existing protected container administrative authority: the source adapter
uses the container's root credential internally, never a password command argument,
host credential file or new grant. Actual deployed account compatibility must be
qualified before production authority. Do not run under shell tracing.

The following is an invocation template, **not current authority to execute**:

```sh
umask 077
tmux new -s recovery-acquisition
python3 scripts/local_recovery_capture.py capture /APPROVED/PRIVATE/NEW_CAPTURE \
  --context default --endpoint unix:///var/run/docker.sock \
  --host EXPECTED_SHORT_HOST --container FULL_CONTAINER_ID \
  --database-image sha256:EXACT_DATABASE_IMAGE_ID \
  --platform-image sha256:EXACT_PLATFORM_IMAGE_ID \
  --platform-repo /home/tim/cycling-platform --revision FULL_DEPLOYED_GIT_REVISION \
  --prefix YYYY-MM-DD_HHMMSS --preparation /APPROVED/PRIVATE/preparation.json \
  --acquire-seconds APPROVED_SECONDS --capture-seconds APPROVED_SECONDS \
  --cancel-seconds APPROVED_SECONDS --reserve-bytes APPROVED_RESERVE
```

Do not use `--synthetic` on the Pi. That flag accepts only DB.2-labelled isolated
containers on an explicitly checked local endpoint. Production mode requires Linux
and the local `/var/run/docker.sock`. No target or credential discovery is performed.
The source is pinned to the supplied container ID and database process epoch.

The application root is fixed at `/opt/cycling-platform`, matching the deployed
Platform layout. No discovery, `/app` fallback or WorkingDir override is used;
missing or different material refuses.

The command compares tracked R/application entry-point code, renv.lock and database
inventory (where tracked) inside an inert image container against the exact Git
revision. It retains migration SQL from that revision and compares every captured
ledger checksum. This does not claim byte-for-byte equivalence of every build
input or dependency to Git: exact native image material is the recoverable runtime.
Missing expected source material or incompatible deployed image layout refuses.
The inert comparison container is labelled org.cycling.local-recovery with the capture UUID and named l2-image-check-UUID. It is never started and is removed after inspection. If the controller dies during image comparison, retain the labelled stopped container as cleanup debt; inspect its identity/state and remove only that container explicitly before maintenance exit.

Exactly five native dumps, no Stage, no source-read retries or reconnection-based
repair. A dedicated original holder acknowledges FTWRL and the ordered end of the
closed successful read set. Metadata receives a native 10-second lifetime and
five-second statement budget. Dumps/holder receive acquisition+capture+cancel+5
seconds native lifetime, with TERM/KILL escalation inside the container. Native dumps also set the supported max-statement-time to that budget; server connection teardown is separately observed rather than inferred from process exit. These are
last-resort lifetimes, not permission to accept a late result. Successful source
attestation is fsynced before conditional release. Holder loss invalidates the
interval; individual successful dump exits cannot repair it.

## Success, failure and owner cleanup

Success requires exit zero, `L2_ACQUISITION_COMPLETE`, and:

```sh
python3 scripts/local_recovery_capture.py verify /APPROVED/PRIVATE/NEW_CAPTURE
```

Expected `L2_PACKAGE_VERIFIED`. The outer command records the worker's zero exit
and binds package/state hashes in execution.json; a worker that seals files but
never returns successfully cannot itself publish that receipt. Capture validity,
package seal, resolution and release remain separate. Image export or sealing
failure can leave an honestly attested source interval but no accepted package.

Any error, interruption, missing receipt or indeterminate result rejects acquisition.
No retry into the same directory, replacement dump, resume, relock or promotion of
partial files. Keep maintenance closed. Record the failed command/exit and retain
private originals. The supervisor can itself be killed; no receipt then exists.
On actual controller death, native timeouts remain in the container, but persisted
state is not live ownership or proof of cleanup. Inspect the recorded owned work
and bounded lifetime. An abrupt holder death necessarily releases its database
lock; it does not prove source-work resolution or permit maintenance exit.

After the acquisition controller/worker are positively dead, explicit owner cleanup
uses the SAME identity arguments (host, context, endpoint, container, database
image; `--synthetic` only for DB.2):

```sh
python3 scripts/local_recovery_capture.py cleanup /APPROVED/PRIVATE/FAILED_CAPTURE \
  --context default --endpoint unix:///var/run/docker.sock \
  --host EXPECTED_SHORT_HOST --container FULL_CONTAINER_ID \
  --database-image sha256:EXACT_DATABASE_IMAGE_ID
```

It refuses accepted packages, changed sources/epochs, unsafe process incarnations,
unknown sessions or unfinished native receipts. It signals only recorded owned
native process groups and, where required, the recorded original holder connection.
Expected `L2_OWNER_CLEANUP_VERIFIED` establishes invalid/resolved disposition and
session termination—not successful capture. If it refuses, retain maintenance and
seek owner review; do not kill unrelated sessions or remove source records to pass.
There is no automatic cleanup retry, maintenance reopening or reboot recovery.

## Seal, explicit maintenance exit, transfer and restore

The package contains five prefixed dumps, dump-only SHA256SUMS/manifest.json,
protected-metadata.json, source-attestation.json, application migration material,
native Platform/MariaDB image archives, acquisition.json, final state.json,
package.json, complete PACKAGE-SHA256SUMS and the separate execution.json receipt.
Image records distinguish selected/index identity, configuration identity and
verified layer diff IDs. Native exports are load-tested synthetically. Do not
infer accepted image material from a local image ID or mutable tag alone.

The matched acquisition uses an external record only:
no fictitious RUNNING Admin attempt, ordinary-success publication, freshness advance
or routine retention. The captured Admin bytes remain untouched. Maintenance
entry, source attestation, sealing and maintenance exit are different facts.

For a rehearsal acquisition only, after complete verification and positive resolution
of all work, the owner explicitly restores the saved schedules/service states and
records maintenance exit as a separate linked receipt. Do not rewrite sealed files.
For a production change, maintenance remains in force through transition
acceptance; acquisition success does NOT authorise reopening.

From the Mac, create a new approved private destination and use standard SCP
with the independently verified host key and explicit host/path. Example template:

```sh
scp -r -p -o StrictHostKeyChecking=yes \
  tim@VERIFIED_HOST:/APPROVED/PRIVATE/SEALED_CAPTURE /APPROVED/MAC/NEW_PARENT/
python3 scripts/local_recovery_capture.py verify /APPROVED/MAC/NEW_PARENT/SEALED_CAPTURE
```

Use the reviewed Infrastructure checkout containing this verifier and its sibling
modules/SQL. Independently verify execution.json against the trusted source copy
and the complete inventory hash through the verified SSH channel; retain both
verification results. Checksums detect corruption, not a malicious replacement of
all artifacts and receipts. The December rehearsal used a strict-host-key-checked transfer.
Preserve the Pi originals and owner-controlled immutable Mac originals; operate
on a working copy. No automated pruning/deletion is provided.

Provision a fresh [DB.2 target](db-assurance.md) and verify its identity, network, empty schemas, image and packet capacity. Use the [DB.4A restore](db4a-restore.md) on the working copy:

```sh
bash scripts/restore_platform_database.sh --confirm-empty-target \
  --db2-project db2-NEW_RUN --manifest /WORKING/CAPTURE/SHA256SUMS \
  /WORKING/CAPTURE/YYYY-MM-DD_HHMMSS
```

Before any application bootstrap compare the fixed catalogue/ledger and representative
invariants, native views/definers/triggers/routines, settings and image material
against source evidence. Run only the reviewed fixed SQL through the target's
protected local administrative client; do not expose credentials in arguments.
Explain/approve any permitted target-runtime setting differences rather than
altering evidence. Load image archives natively and check identities/rootfs against
acquisition.json; do not start the default daily image entrypoint. Isolated restore
must have no production/provider credentials, routing, timers or consumers. OAuth
recovery remains separate. A partial import requires a fresh target, not replay.

### Stage and credential custody

The five native dumps omit Stage. If recovery depends on Stage, preserve it separately under the same uninterrupted writer exclusion. Retain a verified Stage export or the exact archive and checkpoint pairing required by Platform. Check listing identities, original bytes, receipts and the settled watermark against the restored state. Do not claim a complete recovery from five dumps alone when Stage is required.

Use the separate [runtime credential](runtime-credential-recovery.md) and [static configuration](static-config-recovery.md) procedures. Keep encrypted copies and the recovery identity separately protected, verify recoverability and keep secrets out of the package and isolated database. Infrastructure verifies the restored estate; Platform must separately accept the application, ledger, evidence lineage, controls and readiness. Neither restoration nor a successful capture reopens maintenance.
