# Infrastructure assurance backlog

- Separate migration, runtime, backup and restore account responsibilities
  and adopt least-privilege grants. Verify definer, publication and recovery
  behaviour before changing production. DB.2 retains the current shared role.
- Manage the exact production MariaDB image version and resolved architecture
  digest. Require reviewed compatibility, recovery and rollback evidence for upgrades.
- Verify initial release activation and managed cron conversion on the actual host.
  Do not infer activation from a successful base build.
- Routine per-database transactions do not establish a cross-database point
  during concurrent writes. Use [owner-supervised matched recovery](local-recovery-acquisition.md)
  for a protected rollback point. The [accepted design and limits](local-recovery-acceptance.md)
  do not establish automated admission or authorise a new acquisition.
- Review obsolete legacy database grants and their dependencies before any
  withdrawal. Do not replicate the legacy grant in DB.2.
- Investigate the backup diagnostic client's disabled server certificate
  verification warning. Verify transport encryption and server identity
  separately; the warning alone proves neither an unencrypted connection
  nor a passwordless account.
