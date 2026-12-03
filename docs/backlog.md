# Infrastructure assurance backlog

- Separate migration, runtime, backup and restore account responsibilities
  and adopt least-privilege grants. Verify definer, publication and recovery
  behaviour before changing production. DB.2 retains the current shared role.
- Manage the exact production MariaDB image version and resolved architecture
  digest. Require reviewed compatibility, recovery and rollback evidence for upgrades.
- Make deployment and daily execution atomically mutually exclusive in both
  launch orders. Verify failure and stale-lock handling. **Required before
  Q6.1 production cutover.**
- Establish cross-database backup consistency during concurrent writes.
  Per-database transactions do not establish a single cross-database point.
- Review obsolete legacy database grants and their dependencies before any
  withdrawal. Do not replicate the legacy grant in DB.2.
- Investigate the backup diagnostic client's disabled server certificate
  verification warning. Verify transport encryption and server identity
  separately; the warning alone proves neither an unencrypted connection
  nor a passwordless account.
