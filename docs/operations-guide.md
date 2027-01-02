# Operations Guide

## Connect

```bash
ssh tim@cycling-prod.local
```

The production repository is `/home/tim/cycling-infrastructure`, and Compose commands run from `/home/tim/cycling-infrastructure/compose`.

## Bootstrap a fresh host

Raspberry Pi OS imaging remains manual. Configure the `tim` user, hostname `cycling-prod`, SSH access, and network during imaging. Install the seed packages with `sudo apt-get update && sudo apt-get install -y ca-certificates git`, then clone this repository to its production path.

Run the idempotent host bootstrap as `tim`:

```bash
cd /home/tim/cycling-infrastructure
./scripts/bootstrap.sh
```

This is the only supported bootstrap entry point. It runs the numbered scripts under `bootstrap/` in deterministic order and stops on the first failure. A system-update reboot request exits with status `75`; reboot, reconnect and rerun the same command. Do not invoke individual stages during normal recovery.

Bootstrap verifies Debian/Raspberry Pi OS on ARM64, the expected user/home and hostname, installs required host utilities and cron, configures Docker Engine and the Compose plugin from Docker's official Debian repository when absent, enables Docker and cron, adds `tim` to the `docker` group, sets `Europe/London`, verifies `C.UTF-8`, and creates the production data, log, and platform credential paths. It creates an empty owner-only `runtime.Renviron` only when absent and never replaces existing credential contents.

After bootstrap, always log out and reconnect before continuing. Verify `id`
contains the `docker` group and `docker info` succeeds without `sudo`; the
original SSH session cannot acquire newly assigned supplementary groups.

Bootstrap deliberately does not install production cron. During disaster recovery, secrets and databases must be restored and validated before schedules resume.

## Configure

During disaster recovery, restore `compose/.env` using
[Static Compose Configuration Recovery](static-config-recovery.md). Do not
reconstruct production values from the example file or memory.

```bash
./scripts/preflight.sh
./scripts/compose.sh config --quiet
```

Populate `compose/.env` with deployment configuration: MariaDB credentials/port,
OAuth client IDs and client secrets, platform-owned `NTFY_TOPIC`, and
analytics-owned `CYCLING_ANALYTICS_NTFY_TOPIC`. Refresh tokens do not belong in
this file. Never commit it.

Bootstrap owns the filesystem contract for the mutable credential file:

```text
/srv/cycling/config/platform/runtime.Renviron
```

The file is owned by `tim` with mode `0600`. Its dedicated host directory is owned by `tim` with mode `0700` and is mounted read-write at `/run/cycling-platform`; both `R_ENVIRON_USER` and `CYCLING_PLATFORM_RENVIRON_PATH` continue to select `/run/cycling-platform/runtime.Renviron`. `cycling-platform` owns its contents and updates refresh-token keys through `update_renviron()`. Infrastructure supplies the numeric UID and GID of the host `tim` account through `scripts/compose.sh`, and Compose runs every ephemeral platform job with that identity. This is required because atomic rename retains the new sibling inode's ownership. Running the writer as container root would replace the host file as `root:root`.

Infrastructure must back up and restore the file without inspecting or logging its values. The directory must contain only `runtime.Renviron`, because every entry would be exposed to the container. A direct file bind mount is prohibited: the application writes a sibling temporary file and atomically renames it over the target, and Linux cannot rename over a file that is itself a bind-mount point. `scripts/preflight.sh` and `scripts/verify_runtime_credentials.sh` reject ownership drift rather than weakening this contract.

The platform image must remain compatible with this non-root execution contract. Its renv library is restored without root-cache symlinks and made runtime-readable during the image build; a runtime attempt to bootstrap packages into `/opt/cycling-platform/renv/library` indicates an invalid image and must fail deployment.

The scheduled routine records a private invocation receipt and only calls Analytics after verified Platform publication. Its wrapper sends a best-effort failure notice for maintenance exclusion, admission and withheld or uncertain publication. Inspect the receipt and durable status on failure. A scheduler that never starts cannot send this notice: check the Grafana routine health panel or `v_routine_health_latest` independently. No alert rule is installed. Backup health remains independent.

If drift is detected, first ensure no platform job is running. Record a SHA-256 digest without displaying the file, repair only ownership and mode with `sudo chown tim:tim` and `sudo chmod 0600`, then confirm the digest is unchanged and rerun preflight. The detailed incident-safe sequence is in [Runtime Credential Backup and Recovery](runtime-credential-recovery.md).

Before starting application jobs, restore the current runtime file from the approved encrypted off-host source. If no valid Strava refresh token is recoverable, run the interactive OAuth helper from the Compose directory:

```bash
cd /home/tim/cycling-infrastructure
./scripts/compose.sh run --rm cycling-platform \
  Rscript scripts/bootstrap_strava_oauth.R
```

Verify the mount without printing credentials:

```bash
./scripts/compose.sh run --rm cycling-platform Rscript -e '
path <- Sys.getenv("R_ENVIRON_USER")
cat("runtime file exists=", file.exists(path), "\n", sep = "")
cat("runtime file writable=", file.access(path, 2) == 0, "\n", sep = "")
cat("Strava refresh token=", if (nzchar(Sys.getenv("STRAVA_REFRESH_TOKEN"))) "set" else "MISSING", "\n", sep = "")
cat("Google refresh token=", if (nzchar(Sys.getenv("GOOGLE_HEALTH_REFRESH_TOKEN"))) "set" else "MISSING", "\n", sep = "")
'
```

## Deploy and inspect

```bash
cd /home/tim/cycling-infrastructure
./scripts/start_mariadb.sh
./scripts/compose.sh ps
./scripts/compose.sh logs mariadb
./scripts/deploy_platform.sh
```

For an ordinary release use the [deployment procedure](#ordinary-platform-deployment). Do not run the legacy daily or standalone Validation scripts as routine substitutes.

### Deploy cycling-analytics

Normal analytics deployment fetches and deploys the latest `origin/main`:

```bash
cd /home/tim/cycling-infrastructure
./scripts/deploy_analytics.sh
```

Use `--ref BRANCH_TAG_OR_COMMIT` only for an intentional specific revision,
rollback or recovery. The script refuses dirty or unexpected repositories,
checks the owner-only analytics runtime env file and writable output directory,
checks out the resolved analytics commit detached, verifies the selected
Dockerfile contains the mandatory offline smoke test, builds only
`cycling-analytics`, captures the image ID, and validates Compose quietly.

It holds `/tmp/cycling-analytics-deployment.lock` and refuses an analytics
render lock or the shared database-restore lock. Platform daily, validation and
deployment locks do not block this non-rendering build. Evidence is appended to
`logs/analytics_deployment.log` without resolved configuration values.

A successful deployment prepares a known image for later execution; it does
not connect the application to MariaDB, render or replace `index.html`, contact
CARTO, publish, notify, or alter scheduling.

The deployed analytics image and infrastructure publisher form a producer/
consumer contract: the image must produce the complete `output/` site with both
`index.html` and non-empty `index_files/`. Deploy an intended analytics revision
before accepting a publisher/runtime change that requires that contract.

### Refresh cycling-analytics manually

Use the production runtime wrapper for a trusted manual refresh:

```bash
cd /home/tim/cycling-infrastructure
./scripts/run_analytics_refresh.sh
```

Manual refresh takes the daily lock and checks the latest durable cycling
publication, not the last successful run. A withheld or open invocation,
outstanding reconciliation, maintenance or a conflicting writer blocks it.
The daily wrapper instead verifies its exact new invocation and retains
the same lock through rendering and publication. Analytics reads multiple
queries; releasing exclusion earlier could mix revisions. Manual writers
must remain excluded. The render lock also excludes overlapping publication.

Execution uses `scripts/compose.sh run --rm --no-deps cycling-analytics`.
MariaDB must already be available; refresh does not start dependencies. The wrapper
adds one private temporary bind mount for the application-produced notification
context, captures container output in `logs/analytics_refresh.log`, and removes
the context and render lock on exit. After validating fresh, complete output it
invokes `scripts/publish_analytics.sh`, which uploads that output through the
pinned, ephemeral Cloudflare publisher container. It preserves the exact
render or publication status even if failure notification also fails. Success
notification is best effort, uses only `CYCLING_ANALYTICS_NTFY_TOPIC`, and
reports `Dashboard published` with the physical execution host plus the
application's rendered time, YTD and latest-ride context. Both normal and
fallback success messages state “Updates follow successful Platform cycling publication.”
The scheduled Platform routine invokes Analytics only after verified cycling
publication, including the recognised degraded Google Health outcome when
cycling data is ready. The
notification click target is the public Cloudflare Pages dashboard.

`NTFY_TOPIC` remains exclusively owned by cycling-platform. If
`CYCLING_ANALYTICS_NTFY_TOPIC` is missing or empty, analytics notification is
skipped and logged without falling back to the platform topic. Notification is
operationally best-effort and does not replace the render/container status.

After a zero container status, the wrapper requires a fresh, non-empty
`/srv/cycling/data/analytics/output/index.html` and a non-empty `index_files/`
directory before publication. A render failure never attempts publication. A
publication failure retains the local artefact, reports the failed stage and
returns non-zero; the previous Cloudflare deployment remains available.

Inspect the result with:

```bash
tail -n 100 logs/analytics_refresh.log
stat -c '%U:%G %s %y %n' /srv/cycling/data/analytics/output/index.html
```

Dashboard publication never uses Git. Cloudflare credentials and recovery are described in
[cloudflare-pages-publication.md](cloudflare-pages-publication.md); the
analytics application and its runtime credential file do not receive the
Cloudflare token.

### Test infrastructure changes

Run the canonical aggregate suite from the repository root:

```bash
./tests/run_all.sh
```

The runner and each child test use strict fail-fast shell handling. Tests use
standard shell utilities rather than requiring ripgrep. With Docker available,
the suite builds the pinned publisher and runs the real Wrangler CLI against a
read-only fixture with networking disabled; a skip is not equivalent to that
runtime validation passing.

The MariaDB script under `compose/mariadb/init` runs only for a new, empty MariaDB data directory. It must not be used to recreate existing production data.

## Ordinary Platform deployment

Use the clean Git checkouts on cycling-prod as tim. Confirm the intended revision and active release, no maintenance or unresolved work, and the current production Compose project. The owner must review the diff for compatibility: no database, Reference, product-semantic or invalidation changes. A path check cannot establish semantic compatibility. Keep the previous image and exact protected authority/baseline bytes in private custody before activation.

```bash
(
  set -euo pipefail
  umask 077
  cd /home/tim/cycling-infrastructure
  test "$(hostname -s)" = cycling-prod
  test "$(id -un)" = tim
  for tool in git docker jq sha256sum sudo; do command -v "$tool" >/dev/null; done
  export COMPOSE_PROJECT_NAME="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' cycling-mariadb)"
  [[ "$COMPOSE_PROJECT_NAME" =~ ^[a-z0-9][a-z0-9_-]*$ ]]
  out="$(mktemp -d "$HOME/routine-release.XXXXXXXX")"
  cp /srv/cycling/config/d7/routine/{authority,baseline}.json "$out/"
  sha256sum "$out/"*.json
  printf 'Previous release evidence: %s\n' "$out"
  ./scripts/deploy_platform.sh --evidence-file "$out/deployment.txt"
  sha256sum /srv/cycling/config/d7/routine/{authority,baseline}.json
  cmp "$out/baseline.json" /srv/cycling/config/d7/routine/baseline.json
)
```

The default ref is freshly fetched `origin/main`; use `--ref FULL_COMMIT` for a reviewed explicit revision. Check the printed candidate revision, immutable image, entry/config/material hashes and unchanged baseline. Type `ACTIVATE` only after reviewing and approving that complete candidate release; do not transcribe a Git revision or authority digest into the confirmation prompt. The script still verifies the full authority, image, revision and baseline bindings automatically. Require `ROUTINE_RELEASE_ACTIVATED`. The script does not run ingestion, rewrite cron or replace the baseline.

Before building, deployment retains the exact active ARM64 runtime under `cycling-platform:retained-<active-authority-sha256>` and verifies that both the immutable ID and retention tag resolve to it. A conflicting tag or retention failure stops before the build. Retention is rechecked after building, before activation, on failure and before successful completion. Cancelling activation leaves both the installed authority and its executable runtime intact, even if the checkout and shared `:dev` image changed. Retention tags are not automatically removed; do not prune them while the corresponding release is needed. This protects against deployment tag replacement, not separately authorised image deletion or daemon/storage loss; independent image custody is still required. After an activation error, inspect the installed digest before doing anything else. Do not blindly retry or retag an image. Rollback requires a compatible ledger, runtime, product versions and durable state; an old image alone is insufficient. Confirm the first new routine receipt and matching durable SUCCESS, then the dependent Analytics publication.

Without `--evidence-file`, deployment automatically creates an owner-only
`logs/deployment.XXXXXXXX/` directory and a 0600 `deployment.txt`, printing its
path before deployment work. Ordinary invocations therefore retain both success
and failure evidence without additional arguments. `--evidence-file FILE` still
selects an explicit destination. Failures retain a separate private
`FILE.failed.XXXXXXXX/` beside the successful evidence file. `failure.txt` records the precise
stage, deployment exit, last admission command/validation statuses and available
release/recovery pins. Reviewed old, candidate and activated admission stdout,
stderr and validation diagnostics are retained when present, before temporary
cleanup, together with the reviewed migration plan when available.
Files are 0600 in a 0700 directory; no environment, credential files or
population baselines are copied. The successful evidence format is unchanged.
An omitted destination selects the private default; it is not reported as a
retention failure. An actual write failure reports the destination and retains
the temporary candidate. Errors before destination initialisation explicitly
report that state instead. In each fallback the candidate path is reported. Preserve that evidence and resolve the failed
stage under maintenance; never discard unexpected stdout to manufacture a receipt.

For ordinary runs, the wrapper accepts a fresh verified cycling marker with
matching durable SUCCESS, or exit 2 with terminal FAILED and
`google_health_failed_cycling_ready`. It runs Analytics in both cases and
preserves the Health failure. A render failure does not change Platform's row.
For initial release acceptance still require full SUCCESS before restoring schedules.

### Database deployment

**29–31 December: initial combined release.** Use Bash; stop on any refusal or unexpected output. Keep private evidence and independently retain the input and output pins. The old pinned cron entry must be suspended **before** switching Infrastructure; do not run the separate code-only conversion below.

1. On the Mac review both full diffs against Platform `8c1a21fb89ca1c041668f6792f615ca0d3d207c5` and Infrastructure `fd085784811f0a6ce1351648321624368a424a17`. Include the new 036 file, check staged inventories and `git diff --cached --check`. Confirm achievement delivery remains disabled (`achievement_delivery_from: null`). Before accepting retirement, run the read-only SQL in Platform `docs/strava_history_operator.md` and `docs/strava_historical_operational_readiness.md` on the Pi and check private grants and outcomes as directed. Stop if any obligation remains. Do not infer closure from a later SUCCESS alone.

2. Commit the reviewed Platform runtime, 036, tests and docs together, then the matching Infrastructure changes separately. Check each clean checkout, intended GitHub origin, fresh remote main and exact outgoing range. Publish Platform first and Infrastructure second by normal fast-forward push. Verify both remote heads. Do not deploy between pushes.

3. **Pi, read only.** Reconcile the checkout, active image, authority and baseline against independent evidence. Check actual schedules, services, storage, locks and ledger. Review privately; never print environment variables or credentials.

```bash
(
  set -euo pipefail
  cd /home/tim/cycling-infrastructure
  test "$(hostname -s)" = cycling-prod
  test "$(id -un)" = tim
  for repo in . ../cycling-platform; do
    git -C "$repo" status -sb
    git -C "$repo" rev-parse HEAD
    test -z "$(git -C "$repo" status --porcelain)"
  done
  crontab -l
  docker ps -a --format '{{.Names}} {{.Image}} {{.Status}}'
  docker inspect -f '{{.Id}} {{.Image}} {{.State.Health.Status}}' cycling-mariadb
  df -h /home/tim /srv/cycling
  df -i /home/tim /srv/cycling
  free -h
  sha256sum /srv/cycling/config/d7/routine/{authority,baseline}.json
  docker exec -i cycling-mariadb sh -ec '
    export MYSQL_PWD="${MARIADB_PASSWORD:?}"
    exec mariadb --no-defaults --protocol=socket --user="${MARIADB_USER:?}" --batch
  ' <<'SQL'
START TRANSACTION READ ONLY;
SELECT migration_version,migration_filename,migration_checksum
FROM cycling_platform_admin.schema_migration ORDER BY migration_version;
SELECT pipeline_run_id,pipeline_name,run_status,completed_at
FROM cycling_platform_admin.pipeline_run ORDER BY pipeline_run_id DESC LIMIT 5;
ROLLBACK;
SQL
)
```

Expect the exact 001–035 prefix. Use the same protected client for the retirement, drainage and Health queries. Confirm the old checkout and immutable image correspond to the admitted release, not simply the latest Git head. Record the observed IDs and approved pins. Check other timers, manual writers and readers. Reserve space for both image exports, dumps and verification.

4. **Pi, owner-approved maintenance.** Use the existing helper before changing the checkout. Save and remove only the exact old line. Preserve the previous records and suspended schedule; retain the printed directory for all subsequent steps.

```bash
(
  set -euo pipefail
  umask 077
  cd /home/tim/cycling-infrastructure
  test "$(hostname -s)" = cycling-prod
  test "$(id -un)" = tim
  project="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' cycling-mariadb)"
  [[ "$project" =~ ^[a-z0-9][a-z0-9_-]*$ ]]
  read -r -p 'Old admitted image ID: ' image
  read -r -p 'Independent old authority SHA-256: ' pin
  [[ "$image" =~ ^sha256:[a-f0-9]{64}$ && "$pin" =~ ^[a-f0-9]{64}$ ]]
  out="$(mktemp -d "$HOME/database-release.XXXXXXXX")"
  printf 'Retain evidence directory: %s\n' "$out"
  cp /srv/cycling/config/d7/routine/{authority,baseline}.json "$out/"
  printf '%s  %s\n' "$pin" "$out/authority.json" | sha256sum -c -
  crontab -l >"$out/crontab.before"
  old="0 2,20 * * * COMPOSE_PROJECT_NAME=$project COMPOSE_WRAPPER=/srv/cycling/config/d7/analytics-compose-no-deps.sh $PWD/scripts/run_d7_routine.sh $pin $image >> /srv/cycling/logs/platform/d7-scheduled.log 2>&1"
  test "$(grep -Fxc "$old" "$out/crontab.before")" = 1
  awk -v line="$old" '$0!=line' "$out/crontab.before" >"$out/crontab.suspended"
  sudo bash ./scripts/d7_maintenance.sh enter OWNER_AUTHORISE_D7_HOLD
  crontab -l | cmp - "$out/crontab.before"
  crontab "$out/crontab.suspended"
  crontab -l | cmp - "$out/crontab.suspended"
)
```

Require `D7_HOLD_INSTALLED_DRAIN_AND_VERIFY`. Suspend other relevant jobs, Mac backup agents and readers according to [matched acquisition](local-recovery-acquisition.md). Verify drainage including transactions, DDL and lock owners. Recheck retirement conditions under exclusion. Preserve Stage and [credential custody](runtime-credential-recovery.md) separately.

**Pi, still held.** Fast-forward only Infrastructure. Keep Platform at the admitted release for capture. Prepare the private owner assertions file described in matched acquisition, with the actual maintenance timestamp and approved configuration. Run inside tmux. Use the previously verified host and database identities, not a mutable image tag.

```bash
(
  set -euo pipefail
  umask 077
  cd /home/tim/cycling-infrastructure
  test "$(hostname -s)" = cycling-prod
  test -d /srv/cycling/maintenance/hold
  test -z "$(git status --porcelain)"
  read -r -p 'Approved Infrastructure commit: ' infra
  read -r -p 'Previous admitted Platform revision: ' rev
  read -r -p 'Previous immutable Platform image: ' image
  read -r -p 'Approved database container ID and image ID (space separated): ' db dbimage
  read -r -p 'Private release evidence directory: ' out
  [[ "$infra" =~ ^[0-9a-f]{40}$ && "$out" == /home/tim/database-release.* ]]
  test -f "$out/preparation.json"
  test "$(git -C ../cycling-platform rev-parse HEAD)" = "$rev"
  test "$(docker inspect -f '{{.Id}} {{.Image}}' cycling-mariadb)" = "$db $dbimage"
  git fetch origin main
  test "$(git rev-parse origin/main)" = "$infra"
  git merge --ff-only "$infra"
  test "$(git rev-parse HEAD)" = "$infra"
  python3 -EBs scripts/local_recovery_capture.py capture "$out/matched" \
    --context default --endpoint unix:///var/run/docker.sock --host cycling-prod \
    --container "$db" --database-image "$dbimage" --platform-image "$image" \
    --platform-repo /home/tim/cycling-platform --revision "$rev" \
    --prefix "$(date -u +%Y-%m-%d_%H%M%S)" --preparation "$out/preparation.json" \
    --acquire-seconds 10 --capture-seconds 300 --cancel-seconds 10 --reserve-bytes 1073741824
  cd "$out/matched"
  sha256sum package.json execution.json PACKAGE-SHA256SUMS
)
```

Require `L2_ACQUISITION_COMPLETE`. Use these bounds only if approved for the observed estate. Independently retain all three digests. **Mac:** use the reviewed Infrastructure checkout and a new private destination on the approved encrypted volume.

```bash
(
  set -euo pipefail
  umask 077
  read -r -p 'Reviewed Mac Infrastructure checkout: ' repo
  read -r -p 'Approved private Mac custody parent: ' parent
  read -r -p 'Exact Pi release evidence directory: ' out
  [[ "$out" =~ ^/home/tim/database-release\.[a-zA-Z0-9]+$ ]]
  dest="$(mktemp -d "$parent/production.XXXXXXXX")"
  scp -rp -o StrictHostKeyChecking=yes "tim@cycling-prod:$out/matched" "$dest/"
  python3 -EBs "$repo/scripts/local_recovery_capture.py" verify "$dest/matched"
  cd "$dest/matched"
  printf 'Retain %s\n' "$PWD"
  shasum -a 256 package.json execution.json PACKAGE-SHA256SUMS
)
```

Require `L2_PACKAGE_VERIFIED` and identical independent pins. Preserve both originals. Use the Pi path ending in `/matched` and the verified package digest below. No separate code-only deployment, cron replacement or bootstrap.

Use this on cycling-prod with an admitted routine and a reviewed Git revision. The release must be forward compatible with the existing data, application driver, account and routine policy. Review migrations, Reference changes and product effects first. No bootstrap, historical assessment, provider calls or automatic rollback occur during deployment.

1. Save the schedule and service state. As tim, enter maintenance with `sudo ./scripts/platform_maintenance.sh enter OWNER_AUTHORISE_D7_HOLD`. Follow [matched acquisition](local-recovery-acquisition.md) for suspension, drainage and capture under this same hold. Exclude manual writers, consumers and Mac backups. Retain the previous authority, baseline, image and configuration. Keep Stage and credential custody separately. Verify the independent copy, execution receipt and package digest. Do not end maintenance after capture. A prior verified restore of this recovery process suffices for ordinary compatible changes; repeat isolated restore if recoverability is uncertain or the migration changes the recovery assumptions.
2. Use the **Pi** package path and the independently retained SHA-256 of its `package.json`, not a digest freshly trusted from the same directory. Keep the evidence directory private. For changed product semantics, versions or global dependencies add `--reconcile-products` to the deployment command. Otherwise use the default: only affected Silver work and pending Gold tokens are processed. Both paths independently verify coverage; this can read the population without replacing it. A changed formula must have a corresponding version or invalidation change.

```bash
(
  set -euo pipefail
  umask 077
  cd /home/tim/cycling-infrastructure
  export COMPOSE_PROJECT_NAME="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' cycling-mariadb)"
  [[ "$COMPOSE_PROJECT_NAME" =~ ^[a-z0-9][a-z0-9_-]*$ ]]
  read -r -p 'Reviewed full Platform Git SHA: ' revision
  read -r -p 'Absolute verified Pi capture directory: ' capture
  read -r -p 'Independently retained package.json SHA-256: ' package
  [[ "$revision" =~ ^[0-9a-f]{40}$ && "$package" =~ ^[0-9a-f]{64}$ ]]
  out="$(mktemp -d "$HOME/database-release.XXXXXXXX")"
  cp /srv/cycling/config/d7/routine/{authority,baseline}.json "$out/"
  printf 'Evidence: %s\n' "$out"
  read -r -p 'Type INITIAL for the pinned conversion, or STANDARD for a later deployment: ' mode
  opts=()
  case "$mode" in
    INITIAL)
      read -r -p 'Previous admitted Git revision: ' oldrev
      read -r -p 'Previous immutable image ID: ' oldimage
      read -r -p 'Independent previous authority digest: ' oldpin
      opts=(--from-pinned "$oldrev" "$oldimage" "$oldpin" --reconcile-products)
      ;;
    STANDARD)
      read -r -p 'Type RECONCILE or TARGETED for the reviewed product scope: ' scope
      case "$scope" in
        RECONCILE) opts=(--reconcile-products) ;;
        TARGETED) ;;
        *) exit 1 ;;
      esac
      ;;
    *) exit 1 ;;
  esac
  ./scripts/deploy_platform.sh --database-deployment "${opts[@]}" --ref "$revision" \
    --recovery "$capture" "$package" --evidence-file "$out/deployment.txt"
  sha256sum /srv/cycling/config/d7/routine/{authority,baseline}.json
)
```

Select **INITIAL** for the combined release. The original image predates `admit-only`; deployment verifies its `scripts/operations/run_strava_routine.R` hash inside that image, not in the new checkout. The candidate binds `run_daily_platform.R`. Verify the matched package before mutation.

Review the exact pending migration suffix (036 only for this release) and the independently supplied recovery pin, then type `APPLY` to authorise writes. Review the resulting ledger, cohort, baseline and complete candidate release, then type `ACTIVATE` to authorise installation. Recovery and authority hashes remain fully verified; neither confirmation requires transcribing a SHA. Independent custody pins supplied as command inputs remain required. Require `DATABASE_RELEASE_ACTIVATED_HOLD_RETAINED` and matching installed pins. The baseline is installed first if changed; the protected authority is the final atomic rename. The hold protects the interval between them.

3. **Separate owner decision.** On failure preserve the hold, package, deployment log and both release records. Inspect the ledger, schema, Reference and product receipts and installed hashes before any retry. DDL can commit partially. Never downgrade automatically or assume the previous image works on a new ledger. If forward repair is unsafe, recover the matched point with the corresponding Stage, configuration and credentials and verify admission against the actual target.

4. Before release, check all six Google Health feeds using Platform `docs/strava_f2_incremental_work.md`, “Daily sources and coverage gaps”. Recover only reviewed uncovered intervals using the admitted runtime under the hold. Check the outbox without enabling delivery. Only after acceptance, with schedules still suspended, use the exact authority digest from the successful deployment evidence:

```bash
(
  set -euo pipefail
  cd /home/tim/cycling-infrastructure
  export COMPOSE_PROJECT_NAME="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' cycling-mariadb)"
  [[ "$COMPOSE_PROJECT_NAME" =~ ^[a-z0-9][a-z0-9_-]*$ ]]
  export COMPOSE_WRAPPER=/srv/cycling/config/d7/analytics-compose-no-deps.sh
  test -x "$COMPOSE_WRAPPER"
  read -r -p 'Accepted installed authority SHA-256: ' pin
  [[ "$pin" =~ ^[0-9a-f]{64}$ ]]
  export D7_PLATFORM_IMAGE="$(jq -er .image_id /srv/cycling/config/d7/routine/authority.json)"
  ./scripts/compose.sh -f /srv/cycling/config/d7/routine.compose.yml run \
    --rm --no-deps --pull never -T --entrypoint Rscript cycling-platform --vanilla \
    run_daily_platform.R "$pin" admit-only </dev/null
  read -r -p 'Type RELEASE_AND_RUN after checking custody, admission and suspension: ' choice
  test "$choice" = RELEASE_AND_RUN
  sudo ./scripts/platform_maintenance.sh release-deployment "$pin" OWNER_AUTHORISE_DEPLOYMENT_RELEASE
  ./scripts/run_daily_platform.sh
)
```

Require `ROUTINE_RELEASE_ADMITTED`, `D7_FENCE_RELEASED_SCHEDULES_NOT_CHANGED`, the exact routine publication marker and matching durable SUCCESS, plus verified Analytics output. On a hold or failed publication keep schedules and consumers suspended. After acceptance restore only the reviewed managed schedule, approved consumers and backup workflow. Do not resume legacy daily or standalone Validation.

5. Check the new receipt path printed by the wrapper, its exact invocation ID in Admin and the **new** `Cloudflare publication succeeded.` in `logs/analytics_refresh.log`. Verify the published site and Platform `docs/operational_observability.md` queries. If Analytics alone failed, retain the successful Platform receipt and investigate publication; do not replay ingestion to repair a render. Refresh encrypted credential custody after token changes. On the Mac, with no overlapping writers, run the installed backup and verify the fresh five-file set, `latest_success.json` and health before restoring the previously enabled agents:

```bash
(
  set -euo pipefail
  cd "$HOME/Documents/Cycling/cycling-platform"
  runtime="$HOME/Library/Application Support/cycling-platform/backup/runtime"
  "$runtime/scripts/run_backup_workflow.sh" backup
  "$runtime/scripts/run_backup_workflow.sh" health
  ./scripts/install_backup_launchd.sh status
)
```

6. **Pi, after explicit acceptance.** Restore approved readers only. For the initial combined release the old line is already absent. Install the managed block normally, not with `--replace-pinned`. Check the reviewed suspended crontab before and the exact dry run after installation.

```bash
(
  set -euo pipefail
  umask 077
  cd /home/tim/cycling-infrastructure
  export COMPOSE_PROJECT_NAME="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' cycling-mariadb)"
  read -r -p 'Original private evidence directory: ' out
  crontab -l | cmp - "$out/crontab.suspended"
  ./scripts/install_cron.sh --dry-run >"$out/crontab.preview"
  test "$(head -n1 "$out/crontab.preview")" = '[install-cron] Crontab would be updated to:'
  tail -n +2 "$out/crontab.preview" >"$out/crontab.proposed"
  cat "$out/crontab.proposed"
  read -r -p 'Type INSTALL_ROUTINE_CRON after reviewing the single 02:00/20:00 job: ' choice
  test "$choice" = INSTALL_ROUTINE_CRON
  ./scripts/install_cron.sh
  crontab -l | cmp - "$out/crontab.proposed"
  echo ROUTINE_CRON_CONVERSION_VERIFIED
)
```

7. Verify subsequent unattended receipts, matching Admin outcomes, dependent Analytics, monitoring and the next scheduled Mac backup and hourly health result. Confirm full success and recovery of any failed Health feeds before housekeeping. Only then consider the separately approved Mac/Pi inventories. Recheck each exact asset, dependencies, custody and retention before disposal. Preserve the matched originals, rollback images, active configuration, historical receipts and unresolved evidence. No blanket pruning or deletion by age.

Never run unqualified `docker compose config` into shared output because rendered environment values may contain secrets; use `./scripts/compose.sh config --quiet`.

All supported Compose invocations enter through the contract implemented by `scripts/compose_contract.sh`. Normal operator commands use `scripts/compose.sh`; the database restore helper sources the same contract while retaining its testable command array. The contract dynamically supplies the physical short hostname and the host `tim` UID/GID. This is required even for MariaDB-only operations because Compose interpolates the entire project file before selecting a service. Do not call project `docker compose` directly or manually export these values.

MariaDB initialization rejects empty and known-placeholder passwords. For an existing data directory, changing `.env` does not rotate database users. Follow [MariaDB credential rotation](mariadb-credential-rotation.md) for an explicit coordinated rotation.

### Guarded-entrypoint command contract

The official `mariadb:11` image defines `docker-entrypoint.sh` plus the default command `mariadbd`. When Compose replaces an image `ENTRYPOINT`, the resulting container must not rely on the image command being retained implicitly: an override can render with a null/empty command. Invoking the official entrypoint without `mariadbd` exits successfully and, with `restart: unless-stopped`, creates a `Restarting (0)` loop rather than a database process.

The infrastructure therefore enforces the command twice:

- Compose explicitly renders `command: [mariadbd]` alongside the guarded entrypoint.
- `guarded-entrypoint.sh` defaults an empty argument list to `mariadbd`, while preserving explicitly supplied arguments unchanged.

After deploying a change to this contract, verify without removing or altering the persistent data directory:

```bash
cd /home/tim/cycling-infrastructure
git status --short
./scripts/preflight.sh
./scripts/compose.sh config --quiet
./scripts/compose.sh up -d --no-deps mariadb
./scripts/compose.sh ps mariadb
docker inspect cycling-mariadb \
  --format 'entrypoint={{json .Config.Entrypoint}} command={{json .Config.Cmd}} health={{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}'
./scripts/compose.sh logs --tail=100 mariadb
```

The rendered/runtime command must contain `mariadbd`, the service must become healthy, and the existing-data warning may appear once at container startup. Repeated warning-only logs or `Restarting (0)` indicate that no long-running MariaDB command was launched; stop and inspect the rendered entrypoint/command contract.

## Production cron and initial conversion

The conversion below is **code-only**. For the initial combined release use [Database deployment](#database-deployment) instead.

The managed block has one 02:00/20:00 Platform invocation. Analytics follows the exact verified Platform publication. Its displayed next window is conditional, not an independent refresh time. The wrapper reads the root-controlled canonical authority under the daily lock, resolves the immutable image and hashes the exact bytes. The mounted baseline is separate and unchanged. Keep the reviewed no-dependency Analytics hook and Compose project.

For the one-time code-only conversion, work between scheduled runs. First verify the existing pinned line, current image and Git revision, independent authority digest, project, approved hook and previous release custody. Use the new Infrastructure checkout and the reviewed Platform revision. Coordinate the checkout switch and conversion in one attended window; the new wrapper refuses the old argument form. Do not run under a maintenance hold. This assumes the previous line is the exact unmanaged pinned entry from the cutover. If the line differs, stop and review it; do not add a duplicate.

```bash
(
  set -euo pipefail
  umask 077
  cd /home/tim/cycling-infrastructure
  test "$(hostname -s)" = cycling-prod
  test "$(id -un)" = tim
  export COMPOSE_PROJECT_NAME="$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' cycling-mariadb)"
  [[ "$COMPOSE_PROJECT_NAME" =~ ^[a-z0-9][a-z0-9_-]*$ ]]
  read -r -p 'Previously admitted Git revision: ' rev </dev/tty
  read -r -p 'Previously admitted sha256: image ID: ' image </dev/tty
  read -r -p 'Independently retained previous authority SHA-256: ' pin </dev/tty
  [[ "$rev" =~ ^[a-f0-9]{40}$ && "$image" =~ ^sha256:[a-f0-9]{64}$ && "$pin" =~ ^[a-f0-9]{64}$ ]]
  out="$(mktemp -d "$HOME/routine-conversion.XXXXXXXX")"
  crontab -l >"$out/crontab.before"
  cp /srv/cycling/config/d7/routine/{authority,baseline}.json "$out/"
  printf '%s  %s\n' "$pin" "$out/authority.json" | sha256sum -c -
  old="0 2,20 * * * COMPOSE_PROJECT_NAME=$COMPOSE_PROJECT_NAME COMPOSE_WRAPPER=/srv/cycling/config/d7/analytics-compose-no-deps.sh $PWD/scripts/run_d7_routine.sh $pin $image >> /srv/cycling/logs/platform/d7-scheduled.log 2>&1"
  test "$(grep -Fxc "$old" "$out/crontab.before")" = 1
  ./scripts/install_cron.sh --show
  printf 'Retain conversion evidence: %s\n' "$out"
  ./scripts/deploy_platform.sh --from-pinned "$rev" "$image" "$pin" --evidence-file "$out/deployment.txt"
  cmp "$out/baseline.json" /srv/cycling/config/d7/routine/baseline.json
  read -r -p 'Type INSTALL_ROUTINE_CRON after verifying activation: ' choice </dev/tty
  test "$choice" = INSTALL_ROUTINE_CRON
  ./scripts/install_cron.sh --replace-pinned "$pin" "$image"
  crontab -l >"$out/crontab.after"
  ./scripts/install_cron.sh --show | grep -F 'run_daily_platform.sh' | grep -Fxf - "$out/crontab.after"
  test "$(grep -c 'run_daily_platform.sh' "$out/crontab.after")" = 1
  sha256sum /srv/cycling/config/d7/routine/{authority,baseline}.json
  echo ROUTINE_CRON_CONVERSION_VERIFIED
)
```

If activation succeeded but cron replacement failed, **do not rebuild or activate again**. Preserve the evidence, inspect the installed authority and exact previous line, and resolve only the schedule. For later installations use `COMPOSE_PROJECT_NAME=REVIEWED_PROJECT ./scripts/install_cron.sh --show` and then the same command without `--show`. The installer preserves unrelated jobs and refuses unmanaged conflicts. Never use the old schedule to restore non-Strava ingestion or standalone Validation.

Review `/srv/cycling/logs/platform/d7-scheduled.log`, the individual routine receipt it names, and `logs/analytics_refresh.log`. Do not infer publication from a previous successful run.

## Backups

MariaDB backups deliberately run on the Mac at 05:00 through
`cycling-platform/scripts/run_backup_workflow.sh backup`. The underlying
`backup_mariadb.sh` still creates the proven timestamped per-database dumps.
The platform checkout installs user LaunchAgents rather than relying on classic
Mac cron: the calendar job runs at 05:00 and is coalesced after ordinary sleep,
while an hourly health job alerts when the Mac-side recovery point becomes
stale.

Infrastructure owns operational backup policy and recovery expectations. The platform repository currently implements Mac-side dump creation and backup observability; this repository owns restore execution and recovery rehearsal.

For recovery selection and transfer, use `scripts/prepare_recovery_backup.sh`;
it validates one exact timestamped set and reports the restore prefix. Long
restores must run in `tmux`, which bootstrap installs, following
[the bootstrap and recovery runbook](bootstrap-runbook.md). Do not infer an
active restore from `tmux ls` alone—also verify the restore process.

Durable backup expectation:

- `cycling_platform_admin`
- `cycling_platform_raw`
- `cycling_platform_reference` (new five-file sets)
- `cycling_platform_silver`
- `cycling_platform_gold`

`cycling_platform_stage` is deliberately excluded because it is disposable.
Current sets require all five files; retained historical four-file sets remain
valid recovery inputs. Retention operates on exact-prefix sets and always
preserves the newest valid complete set. Periodically test both restore formats
in an isolated MariaDB instance.

The verified Mac inventory and `latest_success.json` are authoritative for the
newest available physical recovery point. Admin backup tables are useful
platform observability but necessarily lag the set containing their own dump,
because Admin is dumped before that run records success. After restore, a stale
Pi notification can therefore describe restored metadata rather than the
newest Mac recovery asset. Inspect the Mac artefact/files before declaring the
physical backup stale; do not couple the Pi to the Mac filesystem.

Install, inspect or disable the Mac schedule from the platform checkout:

```bash
scripts/install_backup_launchd.sh install
scripts/install_backup_launchd.sh status
scripts/install_backup_launchd.sh uninstall
```

Installation removes only superseded Mac backup cron entries and preserves
unrelated cron. No plist contains credentials; ntfy and MariaDB settings remain
in the platform `.Renviron`.

## Reference database reconciliation

Fresh volumes receive Reference from MariaDB first initialization. Existing volumes do not rerun init scripts. After MariaDB is healthy, use:

```bash
./scripts/reconcile_reference_database.sh
./scripts/reconcile_reference_database.sh --check-only
```

The first command idempotently creates Reference if absent, corrects its database defaults and reconciles the configured application user's database-scoped grant. It does not alter table collations or create tables. Check-only changes nothing and fails if Reference is missing, incorrectly configured, inaccessible, missing the intended grant, or accompanied by an unintended global application-user privilege. `start_mariadb.sh` performs reconciliation; normal platform deployment requires the check-only gate.

Database dumps do not contain `/srv/cycling/config/platform/runtime.Renviron`. Use `scripts/backup_runtime_credentials.sh`, `scripts/verify_runtime_credentials.sh`, and `scripts/restore_runtime_credentials.sh` as described in [Runtime Credential Backup and Recovery](runtime-credential-recovery.md). Refresh and verify the encrypted copy after OAuth rotation/bootstrap. The approved Mac destination, age identity custody and responsible operator remain manual decisions; never copy plaintext into Git or ordinary logs.

## cycling-mcp read-only account

The ignored `compose/.env` supplies a dedicated cycling-mcp account, distinct
from the platform application account. Infrastructure enforces exactly one
database privilege: `SELECT` on `cycling_platform_silver.*`. It has no write,
global, Admin, Raw, Stage, Gold or Reference privileges.

`scripts/start_mariadb.sh` performs reconciliation after MariaDB is healthy.
Verify without mutation with:

```bash
./scripts/reconcile_mcp_reader.sh --check-only
```

Running the helper without `--check-only` creates the account if absent, aligns
its configured password, removes privilege drift and reapplies only the Silver
read grant. It never changes the main platform user. Changing `compose/.env`
alone does not affect the account until reconciliation runs.

## Consumers

Mac-hosted tools use `cycling-prod.local` as the MariaDB host. The Compose-managed
`cycling-analytics` job runs on `cycling-prod` and connects through Docker
service discovery at `mariadb:3306`; the routine wrapper invokes it after verified publication.

## Recovery evidence

Use [the bootstrap and recovery runbook](bootstrap-runbook.md) for the exact 13-phase sequence and maintain [the rehearsal record](recovery-rehearsal-template.md) during—not after—the exercise. Formal sign-off remains withheld until the second clean-SD-card rehearsal passes without undocumented corrective intervention.
