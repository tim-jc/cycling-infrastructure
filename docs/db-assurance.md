# Disposable MariaDB assurance (DB.2)

DB.2 is a local infrastructure dependency for Platform integration and recovery
tests. It is not a production Compose profile or a production recovery tool.
Platform owns migrations, objects, data fixtures and behavioural assertions.

## Contract and limits

- Docker Desktop on the Mac, local `desktop-linux` socket. Both services
  select `mariadb:11.8.8` at the recorded digest for Linux ARM64. Verification checks the actual
  server version/build architecture and prints image IDs and repository digests.
  Record those identities with the run; a patch tag is not itself an immutable digest.
- Independent source and restore data volumes, one project-scoped internal
  network and no published ports. No production mounts, environment files,
  credentials, service wrappers or backup data. The only host mounts are
  the two read-only repository init files.
- The shared MariaDB init script supplies the authoritative six database
  defaults and grants. DB.2 removes its transient MCP reader during init;
  the local operational account is `cycling@%`, shared by migration,
  runtime, backup and restore, with schema-level ALL and no grant option.
  The legacy schema/grant is not included. No production password is needed.
  Disposable passwords are generated for each project and stored in its
  container environment. Do not dump container environments into evidence.
- System timezone UTC, global timezone SYSTEM, utf8mb4 server charset and
  utf8mb4_uca1400_ai_ci server collation, deployed global SQL mode, and event
  scheduler OFF. SQL probes use the CLI session model; Platform sets session
  UTC with its normal connection helper. The inventory client’s IGNORE_SPACE
  observation is not a global requirement.
- No Platform objects or fixtures are seeded by DB.2. The owner reported
  four Silver immutability triggers and 19 Admin definer views, all defined
  by `cycling@%`, with no routines or events. Those are not DB.2 init
  objects. Production role membership, default roles and routine-specific
  privileges could not be independently inspected with the operational
  account. No active role was observed in the production probes.

## Owner acceptance on the Mac

Run from the Infrastructure checkout with Docker Desktop running. Choose a
new project name for the first run. Keep the complete non-secret verification
output, including image identities, for review.

```sh
cd /Users/tim/Documents/Cycling/cycling-infrastructure
bash scripts/db-assurance.sh up db2-owner01 &&
bash scripts/db-assurance.sh verify db2-owner01 &&
bash scripts/db-assurance.sh down db2-owner01 &&
bash scripts/db-assurance.sh up db2-owner01 &&
bash scripts/db-assurance.sh down db2-owner01
```

`up` waits for both services and runs the same checks as `verify`. Expect
both image records, twelve database-default rows and account checks.
`down` permanently removes this project's two disposable volumes.
A failed `up` intentionally does not clean up automatically. Use `verify`
for checks or `down` after investigating. Never use an unscoped prune or
volume removal. The wrapper refuses wrong contexts, invalid project names,
foreign resources and cross-attached volumes. Do not concurrently manipulate
the same project outside the wrapper.

For an independent foreign-resource refusal check, use a **fresh** probe name.
The explicitly created probe volume is empty and is not a DB.2 volume.

```sh
test -z "$(docker --context desktop-linux volume ls -q --filter name=^db2-ownerprobe_source-data$)" &&
docker --context desktop-linux volume create db2-ownerprobe_source-data &&
if bash scripts/db-assurance.sh down db2-ownerprobe; then
  printf '%s\n' 'FAIL: foreign volume was not refused.' >&2
else
  docker --context desktop-linux volume inspect \
    --format '{{.Name}}' db2-ownerprobe_source-data &&
  docker --context desktop-linux volume rm db2-ownerprobe_source-data
fi
```

## Platform runner interface

Use an existing local Linux ARM64 Platform image with its R dependencies.
Run a one-shot client on `<project>_isolated`, select hostname `source`
or `restore`, port 3306, and user `cycling`. Pass the disposable password
from the corresponding database service over stdin, not by printing it or
putting it in command arguments. For example, this only opens and checks
the source connection; use `restore` in both positions for the other target.
The last argument names the existing D.2A baseline image; substitute another
known-compatible local image if needed. An arbitrary `cycling-platform:dev`
tag may be stale or lack the locked R libraries.

```sh
/bin/bash -o pipefail -c '
  docker --context desktop-linux exec db2-owner01-source-1 printenv MARIADB_PASSWORD |
  docker --context desktop-linux run --rm -i --pull=never --platform linux/arm64 \
    --network db2-owner01_isolated \
    -e MARIADB_HOST=source -e MARIADB_PORT=3306 -e MARIADB_USER=cycling \
    --entrypoint sh "$1" -ec '\''
      IFS= read -r MARIADB_PASSWORD
      test -n "$MARIADB_PASSWORD"
      export MARIADB_PASSWORD
      exec Rscript --vanilla -e "source(\"R/database/get_connection.R\"); con <- get_connection(\"cycling_platform_admin\"); print(DBI::dbGetQuery(con, \"SELECT CURRENT_USER() AS account, @@session.time_zone AS timezone\")); DBI::dbDisconnect(con)"
    '\''
' db2-runner q61-d2a-baseline:20261203T140637Z-1888
```

Run this while the project is up, with no concurrent lifecycle operation.
The runner must exit before teardown. It does not mount a production
runtime file. Do not call the usual image entrypoint. DB.3/DB.4 own the
Platform and backup/restore acceptance runs.

## Codex implementation verification — 3 December 2026

On local Mac Docker Desktop, two clean provisionings of the same test
project passed, with teardown between them. Both targets matched the
11.8.8 Ubuntu build, ARM64 image, engine settings and six schema defaults.
The shared operational account matched six schema grants with no grant
option or global administrative privilege; SELECT from the unrelated
`mysql.user` account catalogue returned an access error. No account
mutation was attempted. Separate volumes, the internal network and no
host port bindings were verified. A separately created empty foreign
volume was refused and confirmed intact before its explicit removal.

The read-only R probe passed over the internal network on source and
restore with the existing D.2A baseline image, returning `cycling@%`
and session timezone `+00:00`. Test containers, networks and database
volumes were removed; the downloaded pinned image remains cached.

## Independent owner verification and acceptance

The owner independently verified clean provisioning, environment checks,
teardown, and repeat provisioning and teardown on Mac Docker Desktop.
The foreign-volume test produced the explicit safety refusal, left the
foreign volume intact, and was followed by successful manual cleanup.
DB.2 is functionally owner-accepted. The successful Codex R probe above
remains part of the DB.2 record; independent owner verification of Platform
R connectivity will be incorporated into DB.3.
