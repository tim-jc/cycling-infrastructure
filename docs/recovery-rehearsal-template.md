# Recovery Rehearsal Record

Maintain this record during the exercise. Do not reconstruct it only at the end and do not include secrets.

## Identity

- Rehearsal date:
- Operator:
- Target hostname:
- OS release/architecture:
- Infrastructure commit SHA:
- Platform commit SHA:
- Compose image IDs/digests:
- Restore backup prefix and timestamp:
- Backup format: historical four-file / current five-file
- Six-database inventory, Reference charset/collation and application-grant result:
- Historical restore Reference-empty result (if applicable):
- Runtime credential ciphertext identifier/digest/date:
- Runtime credential backup verification result:
- Runtime credential restore/remote metadata verification result:
- Static configuration ciphertext identifier/digest/date and verification result:
- Database restore completion time:

## Live timeline

| Time | Runbook phase/step | Command or action | Result/evidence reference | Intervention or deviation ID |
|---|---|---|---|---|

## Findings and interventions

| ID | Type: defect/deviation/discovery/manual intervention | What happened | Immediate action | Proposed code/doc change | Owner/status |
|---|---|---|---|---|---|

## Migration and validation evidence

- Platform bootstrap exit status/log:
- Migration ledger query result reference:
- Migration checksum verification result:
- Publication validation exit status/log:
- Deployment-ready evidence result:
- Scope: isolated restore / live service:
- Isolated verification evidence (no provider or publication):
- Live only: admitted image, authority digest, routine receipt and matching durable SUCCESS:
- Notification result and reported host:
- Backup-health status, restored-backup age and scheduling state:

## Stop conditions encountered

- Condition:
- Resolution:
- Was proceeding explicitly approved, and by whom?

## Sign-off

- [ ] Revised runbook followed from start to finish.
- [ ] No undocumented corrective intervention occurred.
- [ ] Database, static configuration and runtime credentials restored and verified.
- [ ] Intended repository commits and image identities recorded.
- [ ] Isolated: matched verification passed, schedules disabled, live service not tested.
- [ ] Live only: candidate admission, verified routine publication and dependent Analytics passed.
- [ ] Backup-health status was reviewed, not suppressed.
- [ ] Schedules stayed disabled on an isolated target; live scheduling followed acceptance.
- [ ] Every finding has an owner and disposition.
- [ ] Final operational checks passed: MariaDB healthy, no application containers or managed locks, protected metadata correct, hostname correct.
- [ ] Acceptance record reports the correct scope and result.

Result: PASS / FAIL

Rehearsal 4 established DR sign-off for the current architecture. A future
exercise passes only when every applicable criterion above is met; a genuine
correctness defect must be fixed and may warrant another rehearsal.
