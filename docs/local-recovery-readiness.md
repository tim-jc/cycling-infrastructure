# L3 readiness report — historical plan; L4 rehearsal accepted

Historical assessment dated 7 December 2026; reconciled 11 December 2026.
Original L3 production evidence and report are preserved unchanged. L3.1 is accepted
and [L4 is accepted and technically complete within rehearsal-only scope](local-recovery-acceptance.md).
The owner independently completed acquisition, transfer, isolated restoration and
pre-bootstrap fidelity checks; closure inspection used existing local evidence only.
See the [Infrastructure–Platform handover](local-recovery-platform-handover.md).
No new production access, acquisition or transition is authorised.

## Historical planning disposition and procedure

The remainder preserves the pre-execution L3 assessment and conditional procedure,
not current instructions to execute or a continuing hold on the completed rehearsal.
Its pre-L4 acceptance/authority and temporary custody gates were resolved for that
specific owner exercise as recorded in L4. Earlier predicted sizes/timings are
estimates; use L4 for actual timings. Longer-term custody, future acquisitions and
Platform transition/rollback acceptance still require explicit decisions/authority.

The fixed-root implementation blocker is resolved in the accepted commit and targeted
synthetic qualification: `/opt/cycling-platform` replaces the `/app` source path.
Strict exact-revision/file/tree/image matching remains unchanged; no fallback or
filesystem discovery was introduced. The fixture now reflects the deployed root.
Two targeted methods passed in 19.622 seconds, covering exact match, changed-content,
missing-entrypoint and legacy-root refusals, sealed acquisition/native image loads,
package verification and unchanged DB.4A pre-bootstrap restoration. See
[qualification results](local-recovery-qualification.md#l31--deployed-application-root-correction).
L3.1 is owner-accepted at `8fb2fed7c144f86426953cbe3277ce8e9b5f85c2`.
The remaining operational decisions and separate L4 execution authority
are outstanding. No production deployment is implied by acceptance.

The following complete L3 findings/procedure retain the original observations;
verified production facts are dated 7 December at 20:41:23 UTC, not refreshed by L3.1.

## Evidence and provenance
Infrastructure baseline: 8c05a0a22c54dfae0c90fb27a8ff381d0616df89.
Owner executed the read-only collector from working Mac Terminal, not an experiment
or production acquisition. Codex reviewed the resulting evidence. No independent
owner experimental rerun or production operational acceptance is inferred.
Evidence: /private/tmp/l3-readiness-20261207/owner-inspection-20261207-204117-49718/
production-inspection.json, ssh-stderr.txt, command-outcome.json.
Collection time 2026-12-07T20:41:23Z; SSH exit 0; completion marker reported by owner.
Collector: /private/tmp/l3-readiness-20261207/inspect-production.py.
Codex command-runner SSH remained unavailable; this is not evidence of Pi outage.
The owner supplied hostname -I: 192.168.1.247, 172.17.0.1, 172.18.0.1.
Private values from representative rows were not retained; counts only. No
credentials, OAuth state, full environment, query text, dumps or exports collected.
These are time-specific observations; repeat final identity/drainage reads in L4.

## Verified runtime and identity
Host cycling-prod; Debian 13 trixie, reported Debian full version 13.7; aarch64;
Python 3.13.5. python3, tmux, gzip, setsid, timeout, docker, git, sha256sum present.
getfacl unavailable (ACL assurance outstanding, not a successful empty ACL result).
Docker client/server 29.8.0, Linux ARM64, context default, endpoint
unix:///var/run/docker.sock: matches L2 local endpoint requirements.
MariaDB container healthy, running since 2 October; restart unless-stopped:
1424458d747d6e25dd95e552279a13a1ea959c712b63b21994d47c2495d0e89f
MariaDB immutable image:
sha256:efb4959ef2c835cd735dbc388eb9ad6aab0c78dd64febcd51bc17481111890c4
Local tag mariadb:11; matching repository digest; size 491589848 bytes, ARM64.
Server 11.8.8-MariaDB-ubu2404; native mariadb client 15.2 from 11.8.8 and
mariadb-dump client 10.19 from 11.8.8; container timeout and setsid present.
Existing protected socket route authenticated root@localhost, no active role.
Privilege catalogue includes RELOAD, PROCESS, CONNECTION ADMIN, SELECT, SHOW VIEW,
SHOW CREATE ROUTINE, TRIGGER and the existing broader administrative privileges.
No grant redesign needed. FTWRL and cancellation were NOT exercised. Credentials
remained inside the existing container route, not arguments or retained outputs.
Database volume /srv/cycling/data/mariadb; database port 3306 published IPv4/IPv6.
Thus Mac/remote database consumers remain relevant to owner drainage.

Pi Infrastructure HEAD c54764f6593d66ad8f2b4bda5639b5bff502d4d1, tracked tree clean.
Pi Platform HEAD 7a877337924196558ceafaa89366300b12a5e9ab, tracked tree clean.
Latest successful deployment record (27 Nov 2026) binds that same Platform revision
and Infrastructure revision to cycling-platform:dev and immutable image:
sha256:a3cca83922aadd208a29de6c2bf50c555ce39f80e18e76222f364107d449e1ba
That exact image is present locally. No cycling-platform:latest exists; collector's
latest inspection failed and must not be represented as dev inspection success.
Platform image size/architecture/WorkingDir still require a small final allowlisted
inspection of this exact ID before L4; L3.1 did not authorise additional access. Dockerfile confirms
/opt/cycling-platform layout; Rscript run_daily_platform.R scheduled default.
Never start that default command to inspect an image.
Native save availability is supported by installed Docker and local images, but
actual exports, their speed, image bytes and matching are untested on this Pi.

Nonsecret deployed configuration fingerprints:
compose/docker-compose.yml:
252ccd8e0c8bd36589bbec68c5eeb340e7f4b9982ee8694228ee5981e8c22645
compose/mariadb/guarded-entrypoint.sh:
094c6877ca29b531ecdca51473f59885d921a62b6ea691f69413a4e87780cde1
These identify these two files only, not all runtime configuration. L4 must freeze
and record the reviewed nonsecret runtime configuration under owner control;
never hash secret environment/OAuth material to manufacture configuration identity.
L2 is newer than Pi Infrastructure; accepted tools must be deployed separately,
without pulling/deploying Platform or replacing production Compose configuration.

## Verified protected catalogue compatibility
Fixed SQL executed successfully in 0.126 s including Docker/client overhead;
EXPLAIN batch 0.109 s. No barrier, mutation, deep validation or whole-table counts.
Section sizes: settings 1, schemas 5, objects 69, routines 0, triggers 4, events 0,
ledger 20; six bounded representative sections each returned one row. All below
1000; empty routine/event sections are legitimate. Every observed base table is
InnoDB; views have no engine. Four Silver identity/map immutability triggers,
definer cycling@%. No persistent events server-wide; event_scheduler OFF.
All 20 ledger filenames/checksums match immutable migration bytes at verified
Platform HEAD, also matched to the deployment record. No migration/schema change
is indicated. All queried columns and probes exist and succeeded.
Settings: utf8mb4 server charset, utf8mb4_uca1400_ai_ci server collation, schema
collations utf8mb4_general_ci, lower_case_table_names=0, global/session timezone
SYSTEM with system timezone UTC. Retain actual settings; do not normalise source.
Plans use primary indexes; the mapping probe materialises a LIMIT 1 derived row
with an eq_ref identity lookup. Its 3976-row estimate is an optimiser estimate,
not evidence of a full executed scan or breach of the one-row output bound.
Metadata's existing 5 s statement/10 s native budgets appear proportionate to this
observation; do not expand protected queries. Production-load timing unqualified.
Processlist had no other sessions; INNODB_TRX empty at this instant. This does NOT
prove future drainage, no manual writers, or absence of replication. Replication,
plugin/background writer configuration was not conclusively inspected: final
read-only review is required; do not infer its absence from empty events/sessions.

## Resources: measurements versus estimates
Pi root ext4 on mmcblk0p2: 117 GiB total, 86 GiB free; 7117354 free inodes.
Memory 16218 MiB total, 14493 MiB available; reported swap unused.
Information-schema data+index estimates across five schemas total 9879977984 bytes
(9.20 GiB): Admin 51593216, Gold 17170432, Raw 3466805248, Reference 81920,
Silver 6344327168. These are engine estimates, not logical dump sizes.
Existing 7 Dec Mac routine backup: 842925793 bytes compressed, 6040244369 bytes
uncompressed; 05:00:03–05:14:45 UTC, 14m42s. This is sizing/time evidence only,
NOT continuous-barrier/coherent-recovery evidence. Pi-local speed may differ.
Owner's previous Platform image estimate 1.92 GB remains an assertion; actual
MariaDB image measured ~0.492 GB. Native export size differs from reported usage.
Planning estimate: reserve 10 GiB for complete source package/staging growth and
retain at least 20 GiB free at admission; do not treat 10 GiB as a guaranteed cap.
Choose --reserve-bytes 10737418240 (10 GiB) for stream monitoring. Image export
uses its own 2*image.Size+1 GiB guard, not the selected stream reserve; manually
recheck at phase boundaries and prevent competing disk consumers.
Recommended initial acquire/capture/cancel seconds: 60 / 3600 / 30. Native lifetime
3695 seconds; existing outer bound 4590 seconds. These are conservative owner
choices, not measured Pi capture deadlines. Each image save has fixed 300-second
limit; if that proves insufficient acquisition fails honestly, no bypass/resume.
Allow a 90-minute source maintenance appointment including manual checks and
verification, with contingency for failure resolution; not a hard completion SLA.
Expect sustained SD-card I/O, compression CPU and cache pressure. No production
performance experiment was performed. Kernel/IO stalls are not hard real-time.
Mac measured ~81 GiB free; FileVault On on APFS Data volume. Plan >=40 GiB available
before transfer/restore: originals plus working copy, DB.4A ~6 GB uncompressed
planning space, ~10 GB engine data/index estimate plus restoration/index overhead
and image loads. Re-evaluate from actual package sizes before restore; if headroom
is insufficient, stop rather than prune unrelated data. Restore duration unmeasured.

## Maintenance estate and custody
Pi tim crontab: daily 02:00,20:00; analytics 02:30,20:30; validation 03:30
(local displayed GMT, presently UTC), exact script paths under
/home/tim/cycling-infrastructure/scripts/run_{daily_platform,analytics_refresh,
platform_validation}.sh. Root has no crontab. Listed system cron files are standard
OS maintenance files; their full behaviour was not inspected. Running containers
only cycling-mariadb and cycling-grafana at observation, no Platform job container.
System timers include apt-daily/upgrade, logrotate, dpkg backup, tmpfiles, fstrim,
e2scrub, zram writeback. Review near-window OS-update/reboot/storage contention;
do not indiscriminately stop Docker, networking, SSH or MariaDB.
Known mutation paths: these wrappers, manual compose/docker runs, Platform R jobs,
Mac routine backup and health telemetry, deployment/image build/tag/config changes,
Reference publication/validation, repair/backfill/restore and direct DB clients.
This inspection is not a proof that every operator or scheduled path is controlled.

Mac labels com.tim-jc.cycling-platform-backup (daily 05:00) and
com.tim-jc.cycling-platform-backup-health (3600 s, RunAtLoad) were loaded, idle,
last exit zero, with no explicit disabled override. Recheck before maintenance;
health is also a potential Admin writer. Prior state must be saved and restored.
Grafana is running; temporarily stopping it during L4 simplifies new-session
refusal, but requires owner authority and exact prior-state restoration. Park
Mac MCP/DBeaver/other reconnecting clients; do not broadly kill database users.

Proposed Pi parent /home/tim/recovery (not yet present), under tim-owned 0700 home;
create 0700 only in authorised L4. Root ext4 block topology shows no encryption
mapping: treat staging as unencrypted unless owner supplies contrary evidence.
ACL tool absent, inherited ACLs and sharing/backup exposure not fully established.
Owner must accept temporary unencrypted Pi custody or resolve it before writing.
Proposed Mac parent /Users/tim/Documents/Cycling/audits/l4-recovery-YYYYMMDDTHHMMSSZ,
new 0700; existing Cycling parent 0700, audits 0755 behind private ancestor.
FileVault verified; path components not symlinks. Time Machine reports audits
INCLUDED. iCloud/third-party sync exclusion not established. Owner must explicitly
resolve/accept authorised backup custody and establish no unintended sync/share;
do not assume local-looking Documents paths or permissions prove either.
No staging, encryption, exclusion, transfer or service changes performed in L3.

## Conditional L4 owner procedure — DO NOT EXECUTE UNDER L3
This is a sequential plan, not current authority. The layout correction is now
implemented, synthetically qualified and L3.1 owner-accepted. Replace TOOLS_REV
only with the separately accepted corrected commit, then bind/review exact hashes.
All host/service/maintenance/credential-bearing operations are owner actions.
Codex may prepare nonsecret commands/review evidence only within separately
expressly authorised L4 assistance; current permission ends at this report.

```text
1. Before scheduling L4, use the owner-accepted L3.1 baseline; inspect exact dev
   image ID with docker image inspect --format selecting only Id, Size,
   Architecture, Os, WorkingDir; confirm /opt/cycling-platform and ARM64. Resolve
   ACL, replication/background-activity, configuration and custody questions above.
   Record accepted 60/3600/30 budgets, storage decisions and rehearsal-only scope.

2. Deploy only accepted tools, not an Infrastructure/Platform production update.
   From Mac, archive these five files from TOOLS_REV
   8fb2fed7c144f86426953cbe3277ce8e9b5f85c2:
   scripts/local_recovery_capture.py, scripts/local_recovery_source.sh,
   scripts/local_recovery_metadata.sql, scripts/maintenance_capture.py, and
   scripts/maintenance_capture_source.sh (required when the M1 core is imported).
   Use a private new tools directory /home/tim/recovery-tools/TOOLS_REV; verified
   SSH/SCP, verify SHA256 for all five files at both ends. Before maintenance
   entry, run python3 -B scripts/local_recovery_capture.py --help from the
   exact staged bundle and require exit 0. Keep the checksum and help results
   in the tools transfer receipt. Syntax-check Python/Bash; no git pull,
   Compose change, image rebuild or default Platform entrypoint. Keep original
   accepted L2 snapshot/evidence unchanged. Resolve TOOLS_REV before authorisation.

3. Allow active jobs to finish. Privately save crontab -l, Mac launchctl loaded/
   disabled/running state, Grafana state, and applicable timers/locks/process IDs.
   On Pi use crontab -e to suspend exactly the three reviewed Cycling lines;
   compare resulting crontab, never crontab -r. On Mac, after confirming idle:
   launchctl disable gui/$(id -u)/com.tim-jc.cycling-platform-backup
   launchctl bootout gui/$(id -u)/com.tim-jc.cycling-platform-backup
   launchctl disable gui/$(id -u)/com.tim-jc.cycling-platform-backup-health
   launchctl bootout gui/$(id -u)/com.tim-jc.cycling-platform-backup-health
   Stop only cycling-grafana if still running and owner approves; park reconnecting
   clients. Establish explicit no-manual-writes/deploy/build/config moratorium.

4. Positively drain wrapper/child/build/container work and inspect lock owners,
   not merely absence of job names. Inspect /tmp/cycling-platform-{deployment,
   daily,validation,database-restore}.lock and cycling-analytics-{deployment,
   render}.lock where applicable; actual deployed wrappers remain authoritative.
   Do not remove stale-looking locks without ownership resolution. Through existing
   protected administrative client read PROCESSLIST (no INFO), INNODB_TRX, events,
   pending DDL/metadata locks and replication/autonomous state. Any ambiguous or
   unowned work: stop. Reconfirm no writer can enter, identities unchanged and
   no unexpected sessions. This owner boundary is essential, not automated admission.

5. Under umask 077 create approved physical nonsymlink /home/tim/recovery parent
   mode 0700, confirm owner/modes/ACLs and df/inodes. In tmux new -s recovery-acquisition,
   choose CAPTURE_ID=$(date -u +%Y%m%dT%H%M%SZ), PREFIX=$(date -u +%Y-%m-%d_%H%M%S),
   OUT=/home/tim/recovery/$CAPTURE_ID (must not yet exist). Create separate private
   preparation.json with exactly owner, authority, maintenance_entered_utc,
   schedules_suspended:true, drainage_verified:true, custody_acknowledged:true,
   nonsecret_configuration {configuration_revision, runtime_architecture,
   runtime_versions}. Use actual owner/authority/entry time and reviewed config
   fingerprints, linux/arm64, Debian13/Python3.13.5/Docker29.8.0/MariaDB11.8.8.
   Assertions are owner evidence, not automated proofs. No fictitious Admin attempt.

6. After final unchanged-identity check, intended invocation from corrected tools:
   python3 scripts/local_recovery_capture.py capture "$OUT" \
     --context default --endpoint unix:///var/run/docker.sock --host cycling-prod \
     --container 1424458d747d6e25dd95e552279a13a1ea959c712b63b21994d47c2495d0e89f \
     --database-image sha256:efb4959ef2c835cd735dbc388eb9ad6aab0c78dd64febcd51bc17481111890c4 \
     --platform-image sha256:a3cca83922aadd208a29de6c2bf50c555ce39f80e18e76222f364107d449e1ba \
     --platform-repo /home/tim/cycling-platform \
     --revision 7a877337924196558ceafaa89366300b12a5e9ab \
     --prefix "$PREFIX" --preparation /home/tim/recovery/preparation.json \
     --acquire-seconds 60 --capture-seconds 3600 --cancel-seconds 30 \
     --reserve-bytes 10737418240
   No --synthetic; no automatic retry. These observed identities must be rechecked,
   never silently replaced by current mutable tags. Retain exit status privately.

7. Observe source attestation, positive workload resolution, barrier release and
   sealing as separate outcomes. Require exit 0 and L2_ACQUISITION_COMPLETE, then:
   python3 scripts/local_recovery_capture.py verify "$OUT"
   Require L2_PACKAGE_VERIFIED, complete execution.json, package inventory/receipt
   binding and no unresolved work. Do not promote partial artifacts or infer
   coherence from five successful client exits. No replacement dumps/relock/resume.

8. Any failure: keep maintenance closed, retain private state/logs/partial bytes.
   Establish controller/worker termination before explicit cleanup. Use corrected
   tools cleanup "$OUT" with the SAME --context/--endpoint/--host/--container/
   --database-image values above only after owner review. Require
   L2_OWNER_CLEANUP_VERIFIED; refusal/unknown sessions/process epoch/unlaunched work
   means continued hold, no broad KILL or auto retry. Inspect any labelled stopped
   l2-image-check-UUID container left by controller death before removing that exact
   owned inert container. Holder death releases DB lock but does not prove drainage.

9. Rehearsal only: after verified sealed package and resolved work, owner explicitly
   restores saved Pi crontab and exact prior service/timer states, restarts Grafana
   only if previously running, and restores each Mac label's prior enabled/loaded
   state. For these observed loaded/enabled labels: launchctl enable gui/UID/LABEL,
   launchctl bootstrap gui/UID "$HOME/Library/LaunchAgents/LABEL.plist".
   Recheck actual restored state; do not launch jobs manually to compensate. Record
   maintenance exit as separate linked receipt outside sealed package. For eventual
   transition maintain maintenance through transition acceptance; not authorised here.

10. On Mac, use approved new 0700 destination MAC_PARENT and actual CAPTURE_ID:
    scp -r -p -o StrictHostKeyChecking=yes \
      "tim@cycling-prod:/home/tim/recovery/$CAPTURE_ID" "$MAC_PARENT/"
    From reviewed Infrastructure tools checkout:
    python3 scripts/local_recovery_capture.py verify "$MAC_PARENT/$CAPTURE_ID"
    Compare source and destination SHA256 of execution.json, package.json,
    PACKAGE-SHA256SUMS, state.json via strict verified SSH, retain outputs and transfer
    exit outside package. No acceptance if mismatch, missing receipt or extra files.
    Preserve Pi original and Mac original; use private working copy for restoration.
    No production credentials/OAuth files transferred. No pruning during L4.

11. On Mac provision NEW isolated DB.2 (example unused name db2-l4-YYYYMMDDhhmmss):
    bash scripts/db-assurance.sh up "$DB2_PROJECT"
    bash scripts/db-assurance.sh verify "$DB2_PROJECT"
    Check internal network, no published ports, no production/provider configuration.
    From working copy use unchanged DB.4A:
    bash scripts/restore_platform_database.sh --confirm-empty-target \
      --db2-project "$DB2_PROJECT" --manifest "$WORKING/SHA256SUMS" \
      "$WORKING/$PREFIX"
    Pin local desktop-linux Docker context; never point restore at Pi. Plan private
    TMPDIR capacity (~one uncompressed set) and >=Python3.10 for DB.4A. No bootstrap
    or default image entrypoint. Read the fixed metadata SQL through target protected
    admin route, compare ledger/invariants/native objects against protected source
    evidence, review permitted runtime-setting differences explicitly. Load both
    image archives natively on Mac, verify recorded selected/config/layer identities,
    do not start application. Any actual format/64MiB-line/restore failure is a
    failed rehearsal, not permission to change dump bytes or skip verification.
    Keep isolated estate/evidence for review; teardown only by exact scoped command
    after separate owner agreement. Broader Platform transition/rollback acceptance,
    provider continuity and OAuth recovery remain separate D.6.3 gates.
```

## Outstanding owner decisions and readiness gates
- Verify exact dev image metadata, accepted corrected tools SHA and nonsecret config.
- Resolve final ACL/replication/background activity and all writer/drainage paths.
- Accept Pi unencrypted staging, intended backup custody/retention, and establish
  Mac no-unintended-sync/share plus authorised Time Machine treatment.
- Approve maintenance date, budgets, exact prior-state restoration and L4 rehearsal.
- Accept actual Pi image-export/FTWRL/IO, transfer and actual-data isolated restore
  remain first-use operational qualification, not already passed L3 tests.
L3 performed read-only inspection. L3.1 subsequently changed only the fixed image
root, targeted tests and related documentation, and executed the authorised synthetic
checks. No additional production access, production mutation/acquisition/deployment,
Platform modification, or push occurred during qualification. The owner subsequently
accepted the L3.1 commit noted above. M2–M4 remain suspended.
At the time of this planning assessment, L4 and D.6.3 required separate authority.
The subsequently completed L4 rehearsal is accepted as linked above; this retained
plan authorises neither another acquisition nor D.6.3 execution.
