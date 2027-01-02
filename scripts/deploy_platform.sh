#!/usr/bin/env bash
set -euo pipefail

# Persistent operational exclusion; /tmp job locks alone do not survive reboot.
if [[ ${1:-} != --database-deployment ]] && [[ -e /srv/cycling/maintenance/hold || -L /srv/cycling/maintenance/hold ||
      -e /srv/cycling/maintenance/active.json || -L /srv/cycling/maintenance/active.json ]]; then
  printf '%s\\n' D7_MAINTENANCE_EXCLUDED >&2
  exit 75
fi

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export LANG="C.UTF-8"
export LC_ALL="C.UTF-8"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRASTRUCTURE_DIR="${INFRASTRUCTURE_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
PLATFORM_DIR="${PLATFORM_DIR:-/home/tim/cycling-platform}"
COMPOSE_WRAPPER="${COMPOSE_WRAPPER:-$SCRIPT_DIR/compose.sh}"
PREFLIGHT_SCRIPT="${PREFLIGHT_SCRIPT:-$SCRIPT_DIR/preflight.sh}"
DOCKER_BIN="${DOCKER_BIN:-docker}"
GIT_BIN="${GIT_BIN:-git}"
DEPLOY_LOG="${DEPLOY_LOG:-$INFRASTRUCTURE_DIR/logs/platform_deployment.log}"
DEPLOY_LOCK_DIR="${DEPLOY_LOCK_DIR:-/tmp/cycling-platform-deployment.lock}"
DAILY_LOCK_DIR="${DAILY_LOCK_DIR:-/tmp/cycling-platform-daily.lock}"
VALIDATION_LOCK_DIR="${VALIDATION_LOCK_DIR:-/tmp/cycling-platform-validation.lock}"
RESTORE_LOCK_DIR="${RESTORE_LOCK_DIR:-/tmp/cycling-platform-database-restore.lock}"
REFERENCE_READINESS_SCRIPT="${REFERENCE_READINESS_SCRIPT:-$SCRIPT_DIR/reconcile_reference_database.sh}"
REF="origin/main"
EXPECTED_PLATFORM_ORIGIN="${EXPECTED_PLATFORM_ORIGIN:-https://github.com/tim-jc/cycling-platform.git}"
EVIDENCE_FILE=""
CURRENT_STAGE="argument parsing"
LOCK_ACQUIRED=false
MODE=code
old_revision="" old_image="" old_sha=""
from_pinned=false
candidate=""
activation_tmp=""
runtime_retained=false
retention_ref=""
admission_role=not_run
admission_command_status=not_run
admission_validation_status=not_run
routine=/srv/cycling/config/d7/routine
override=/srv/cycling/config/d7/routine.compose.yml
START_TIME="$(date '+%Y-%m-%dT%H:%M:%S%z')"

usage() {
  cat <<'USAGE'
Usage: deploy_platform.sh [--ref BRANCH_TAG_OR_COMMIT] [--evidence-file FILE]
       deploy_platform.sh --from-pinned REVISION IMAGE_ID AUTHORITY_SHA256 [--ref REF]
       deploy_platform.sh --database-deployment [--from-pinned REVISION IMAGE_ID AUTHORITY_SHA256] --recovery PATH SHA256 [--reconcile-products] [--ref REF] [--evidence-file FILE]
       deploy_platform.sh --bootstrap-only [--ref REF] [--evidence-file FILE]

Normal deployment fetches and deploys origin/main. An explicit --ref selects a
branch, tag, or commit. Normal deployment admits and activates compatible code
only. --from-pinned is for initial conversion from the old pinned schedule.
Database deployment requires a drained persistent hold, an installed routine
and a verified matched recovery package. It never removes the hold.
Deployment never runs ingestion or changes schedules.
USAGE
}

log() {
  printf '[deploy-platform] %s\n' "$*"
  printf '%s [%s] %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$CURRENT_STAGE" "$*" >>"$DEPLOY_LOG"
}

fail() {
  printf '[deploy-platform] ERROR [%s]: %s\n' "$CURRENT_STAGE" "$*" >&2
  exit 1
}

verify_retained_runtime() {
  local identity
  identity="$("$DOCKER_BIN" image inspect --format '{{.Id}} {{.Os}}/{{.Architecture}}' "$old_image")" || return 1
  [[ "$identity" == "$old_image linux/arm64" ]] || return 1
  identity="$("$DOCKER_BIN" image inspect --format '{{.Id}} {{.Os}}/{{.Architecture}}' "$retention_ref")" || return 1
  [[ "$identity" == "$old_image linux/arm64" ]]
}

retain_active_runtime() {
  local existing
  retention_ref="cycling-platform:retained-$old_sha"
  existing="$("$DOCKER_BIN" image ls --filter "reference=$retention_ref" --format '{{.ID}}')" || return 1
  if [[ -z "$existing" ]]; then
    "$DOCKER_BIN" image tag "$old_image" "$retention_ref" || return 1
  fi
  verify_retained_runtime || return 1
  runtime_retained=true
  log "Retained active runtime: $old_image as $retention_ref"
}

retain_failure() {
  local status="$1" destination file
  [[ -n "$EVIDENCE_FILE" ]] || return 1
  destination="$(mktemp -d "${EVIDENCE_FILE}.failed.XXXXXXXX")" || return 1
  printf '[deploy-platform] Failure evidence: %s\n' "$destination" >&2
  (
    umask 077
    printf 'format=cycling-deployment-failure-v1\nrecorded_at=%s\nstage=%s\ndeployment_exit_status=%s\nadmission_role=%s\nadmission_command_exit_status=%s\nadmission_validation_exit_status=%s\n' \
      "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$CURRENT_STAGE" "$status" \
      "$admission_role" "$admission_command_status" "$admission_validation_status"
    printf 'infrastructure_revision=%s\ncandidate_revision=%s\ncandidate_image=%s\ncandidate_authority=%s\ncandidate_baseline=%s\nprevious_revision=%s\nprevious_image=%s\nprevious_authority=%s\nprevious_baseline=%s\nrecovery_package=%s\ntemporary_candidate=%s\n' \
      "${infrastructure_commit:-unknown}" "${platform_commit:-unknown}" "${image_id:-unknown}" \
      "${new_sha:-unknown}" "${baseline_sha:-unknown}" \
      "$old_revision" "$old_image" "$old_sha" "${old_baseline:-unknown}" "${package_sha:-not_supplied}" "$candidate"
  ) >"$destination/failure.txt" || return 1
  chmod 0600 "$destination/failure.txt" || return 1
  for file in old-admission.stdout old-admission.stderr old-admission-validation.stderr \
    candidate-admission.stdout candidate-admission.stderr candidate-admission-validation.stderr \
    activated-admission.stdout activated-admission.stderr activated-admission-validation.stderr plan.json; do
    if [[ -n "$candidate" && -f "$candidate/$file" && ! -L "$candidate/$file" ]]; then
      cp -- "$candidate/$file" "$destination/$file" && chmod 0600 "$destination/$file" || return 1
    fi
  done
}

cleanup() {
  local status=$?
  local remove_candidate=true
  if (( status != 0 )) && [[ "$runtime_retained" == true ]] && ! verify_retained_runtime; then
    printf '[deploy-platform] ERROR: retained previous runtime unavailable; preserve exclusion and inspect before any further action.\n' >&2
  fi
  if (( status != 0 )); then
    if [[ -z "$EVIDENCE_FILE" ]]; then
      remove_candidate=false
      printf '[deploy-platform] Evidence destination not initialised; failed candidate retained: %s\n' "${candidate:-not_created}" >&2
    elif ! retain_failure "$status"; then
      remove_candidate=false
      printf '[deploy-platform] Failure evidence retention failed for %s; failed candidate retained: %s\n' "$EVIDENCE_FILE" "${candidate:-not_created}" >&2
    fi
  fi
  if [[ -n "$activation_tmp" ]]; then
    printf '[deploy-platform] Inspect the unpromoted candidate path: %s\n' "$activation_tmp" >&2
  fi
  if [[ -n "$candidate" && "$remove_candidate" == true ]]; then
    rm -f -- "$candidate/authority.json" "$candidate/baseline.json" "$candidate/admission.json" "$candidate/plan.json" \
      "$candidate/old-admission.stdout" "$candidate/old-admission.stderr" "$candidate/old-admission-validation.stderr" \
      "$candidate/candidate-admission.stdout" "$candidate/candidate-admission.stderr" "$candidate/candidate-admission-validation.stderr" \
      "$candidate/activated-admission.stdout" "$candidate/activated-admission.stderr" "$candidate/activated-admission-validation.stderr"
    rmdir "$candidate" || true
  fi
  if [[ "$LOCK_ACQUIRED" == true ]]; then
    rmdir "$DEPLOY_LOCK_DIR" 2>/dev/null || true
  fi
  if (( status != 0 )); then
    printf '%s [%s] deployment_status=failed\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$CURRENT_STAGE" >>"$DEPLOY_LOG" 2>/dev/null || true
    printf '[deploy-platform] Deployment incomplete; schedules were unchanged. Resolve the %s failure, verify repository/database state, and rerun only after checking the active authority.\n' "$CURRENT_STAGE" >&2
  fi
  return "$status"
}
trap cleanup EXIT

normalize_github_origin() {
  local origin="$1"
  local repository
  case "$origin" in
    https://github.com/*)
      repository="${origin#https://github.com/}"
      ;;
    git@github.com:*)
      repository="${origin#git@github.com:}"
      ;;
    *)
      printf '%s\n' "$origin"
      return
      ;;
  esac
  repository="${repository%.git}"
  printf 'github.com/%s\n' "$repository"
}

while (( $# )); do
  case "$1" in
    --database-deployment)
      [[ "$MODE" == code ]] || fail 'Conflicting deployment modes.'
      MODE=database; product_mode=targeted; shift ;;
    --bootstrap-only)
      [[ "$MODE" == code ]] || fail 'Conflicting deployment modes.'
      MODE=bootstrap; shift ;;
    --recovery)
      [[ "$MODE" == database && $# -ge 3 && "$2" == /* && "$3" =~ ^[0-9a-f]{64}$ ]] || fail 'Expected absolute recovery path and package SHA-256.'
      recovery="$2"; package_sha="$3"; shift 3 ;;
    --reconcile-products)
      [[ "$MODE" == database ]] || fail 'Product sweep requires maintenance.'
      product_mode=reconcile; shift ;;
    --from-pinned)
      [[ "$from_pinned" == false && ( "$MODE" == code || "$MODE" == database ) && $# -ge 4 && "$2" =~ ^[0-9a-f]{40}$ &&
         "$3" =~ ^sha256:[0-9a-f]{64}$ && "$4" =~ ^[0-9a-f]{64}$ ]] || fail 'Exact previous release pins required.'
      from_pinned=true
      if [[ "$MODE" == code ]]; then MODE=conversion; fi
      old_revision="$2"; old_image="$3"; old_sha="$4"; shift 4 ;;
    --ref)
      [[ $# -ge 2 && -n "$2" ]] || fail '--ref requires a non-empty value.'
      REF="$2"
      shift 2
      ;;
    --evidence-file)
      [[ $# -ge 2 && -n "$2" ]] || fail '--evidence-file requires a non-empty value.'
      EVIDENCE_FILE="$2"
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      usage >&2
      fail "Unknown argument: $1"
      ;;
  esac
done

if [[ -z "$EVIDENCE_FILE" ]]; then
  CURRENT_STAGE="default evidence preparation"
  mkdir -p "$INFRASTRUCTURE_DIR/logs" || fail 'Default evidence directory creation failed.'
  evidence_directory="$(umask 077; mktemp -d "$INFRASTRUCTURE_DIR/logs/deployment.XXXXXXXX")" ||
    fail 'Default private evidence destination creation failed.'
  EVIDENCE_FILE="$evidence_directory/deployment.txt"
  (umask 077; : >"$EVIDENCE_FILE") || fail 'Default evidence file creation failed.'
  printf '[deploy-platform] Default deployment evidence: %s\n' "$EVIDENCE_FILE" >&2
fi

mkdir -p "$(dirname "$DEPLOY_LOG")"
: >>"$DEPLOY_LOG"

CURRENT_STAGE="concurrency preflight"
if ! mkdir "$DEPLOY_LOCK_DIR" 2>/dev/null; then
  fail "Another deployment appears active: $DEPLOY_LOCK_DIR"
fi
LOCK_ACQUIRED=true
check_exclusion() {
  local p
  for p in "$DAILY_LOCK_DIR" "$VALIDATION_LOCK_DIR" "$RESTORE_LOCK_DIR" /srv/cycling/maintenance/active.json; do
    [[ ! -e "$p" && ! -L "$p" ]] || fail "Conflicting operation appears active: $p"
  done
  if [[ "$MODE" == database ]]; then
    [[ -d /srv/cycling/maintenance/hold && ! -L /srv/cycling/maintenance/hold ]] || fail 'Persistent hold required.'
    for p in /srv/cycling/maintenance /srv/cycling/maintenance/hold; do
      [[ ! -L "$p" && "$(stat -c %u "$p")" == 0 && "$(stat -c %a "$p")" == 755 ]] || fail "Unsafe maintenance path: $p"
    done
    for p in /tmp/cycling-analytics-{render,deployment}.lock; do
      [[ ! -e "$p" && ! -L "$p" ]] || fail "Conflicting operation appears active: $p"
    done
    local running
    running="$("$DOCKER_BIN" ps --format '{{.Names}}')"
    [[ ! "$running" =~ cycling-(grafana|analytics|platform) ]] || fail 'Consumers or writers still running.'
  else
    [[ ! -e /srv/cycling/maintenance/hold && ! -L /srv/cycling/maintenance/hold ]] || fail 'Maintenance active.'
  fi
}
check_exclusion
if [[ "$MODE" == database ]]; then
  [[ -n "${recovery:-}" ]] || fail 'Verified recovery package required.'
fi
if [[ "$MODE" == bootstrap ]]; then
  [[ "$(hostname -s)" != cycling-prod && ! -e "$routine/authority.json" && ! -L "$routine/authority.json" ]] ||
    fail 'Bootstrap is for an isolated host without a routine only.'
else
  [[ "$(hostname -s)" == cycling-prod ]] || fail 'Expected cycling-prod.'
  for p in /srv/cycling/config/d7 "$routine" "$override" "$routine/authority.json" "$routine/baseline.json"; do
    [[ ! -L "$p" && "$(stat -c %u "$p")" == 0 ]] || fail "Unsafe release path: $p"
    mode="$(stat -c %a "$p")"
    (( (8#$mode & 022) == 0 )) || fail "Writable release path: $p"
  done
  for p in "$override" "$routine/authority.json" "$routine/baseline.json"; do
    [[ -f "$p" ]] || fail "Missing release file: $p"
  done
  current_sha="$(sha256sum "$routine/authority.json" | cut -d' ' -f1)"
  if [[ "$from_pinned" == true ]]; then
    [[ "$current_sha" == "$old_sha" ]] || fail 'Existing authority differs from owner pin.'
    jq -e 'has("revision")|not' "$routine/authority.json" >/dev/null || fail 'Already converted.'
    jq -e 'has("image_id")|not' "$routine/authority.json" >/dev/null || fail 'Already converted.'
  else
    old_sha="$current_sha"
    old_revision="$(jq -er .revision "$routine/authority.json")"
    old_image="$(jq -er .image_id "$routine/authority.json")"
  fi
  [[ "$old_revision" =~ ^[0-9a-f]{40}$ && "$old_image" =~ ^sha256:[0-9a-f]{64}$ ]] || fail 'Invalid active release pins.'
  [[ "$("$DOCKER_BIN" image inspect --format '{{.Id}} {{.Os}}/{{.Architecture}}' "$old_image")" == "$old_image linux/arm64" ]] ||
    fail 'Previous immutable runtime unavailable.'
  log "Previous release: $old_revision $old_image $old_sha"
fi

CURRENT_STAGE="preflight"
log "Deployment started at $START_TIME on host $(hostname -s)."
for command in "$GIT_BIN" "$DOCKER_BIN"; do
  command -v "$command" >/dev/null 2>&1 || fail "Required command is unavailable: $command"
done
[[ -x "$COMPOSE_WRAPPER" ]] || fail "Compose wrapper is missing or not executable: $COMPOSE_WRAPPER"
[[ -x "$PREFLIGHT_SCRIPT" ]] || fail "Preflight script is missing or not executable: $PREFLIGHT_SCRIPT"
[[ -x "$REFERENCE_READINESS_SCRIPT" ]] || fail "Reference database readiness script is missing or not executable: $REFERENCE_READINESS_SCRIPT"
[[ -d "$INFRASTRUCTURE_DIR/.git" ]] || fail "Infrastructure repository is absent: $INFRASTRUCTURE_DIR"
[[ -d "$PLATFORM_DIR/.git" ]] || fail "Platform repository is absent: $PLATFORM_DIR"
[[ -z "$("$GIT_BIN" -C "$INFRASTRUCTURE_DIR" status --porcelain)" ]] || fail 'Infrastructure working tree is dirty; commit, preserve, or resolve changes before deployment.'
[[ -z "$("$GIT_BIN" -C "$PLATFORM_DIR" status --porcelain)" ]] || fail 'Platform working tree is dirty; commit, preserve, or resolve changes before deployment.'
"$DOCKER_BIN" info >/dev/null 2>&1 || fail 'Docker daemon is unavailable to the current user.'
"$PREFLIGHT_SCRIPT"

infrastructure_commit="$("$GIT_BIN" -C "$INFRASTRUCTURE_DIR" rev-parse HEAD)"
origin_url="$("$GIT_BIN" -C "$PLATFORM_DIR" remote get-url origin)"
[[ -n "$origin_url" ]] || fail 'Platform origin remote is missing.'
[[ "$(normalize_github_origin "$origin_url")" == "$(normalize_github_origin "$EXPECTED_PLATFORM_ORIGIN")" ]] ||
  fail "Platform origin is unexpected: $origin_url"
log "Infrastructure commit: $infrastructure_commit"
log "Platform origin: $origin_url"

CURRENT_STAGE="revision selection"
"$GIT_BIN" -C "$PLATFORM_DIR" fetch --prune --tags origin
log "Selected revision: $REF"
platform_commit="$("$GIT_BIN" -C "$PLATFORM_DIR" rev-parse --verify "$REF^{commit}")" || fail "Cannot resolve intended revision: $REF"
if [[ "$MODE" != database && "$MODE" != bootstrap ]]; then
  [[ "$platform_commit" =~ ^[0-9a-f]{40}$ ]] || fail 'Expected exact Git revision.'
  "$GIT_BIN" -C "$PLATFORM_DIR" diff --quiet "$old_revision" "$platform_commit" -- \
    sql bootstrap_platform.R R/database/bootstrap_platform_schema.R R/database/run_schema_migrations.R \
    R/reference scripts/reference config/platform_databases.tsv data/reference reference ||
    fail 'Database or Reference changes require separate maintenance review.'
fi
"$GIT_BIN" -C "$PLATFORM_DIR" checkout --detach "$platform_commit"
actual_commit="$("$GIT_BIN" -C "$PLATFORM_DIR" rev-parse HEAD)"
[[ "$actual_commit" == "$platform_commit" ]] || fail 'Checked-out revision does not match the resolved commit.'
log "Platform commit: $actual_commit"

if [[ "$MODE" != bootstrap ]]; then
  CURRENT_STAGE="active runtime retention"
  retain_active_runtime || fail 'Could not retain the active immutable runtime; image build refused.'
fi

CURRENT_STAGE="image build"
log 'Building cycling-platform image.'
"$COMPOSE_WRAPPER" build cycling-platform
if [[ "$runtime_retained" == true ]]; then
  verify_retained_runtime || fail 'Previous runtime retention failed after build; activation refused.'
fi
image_ref="$("$COMPOSE_WRAPPER" config --images | awk '/^cycling-platform:/ { print; exit }')"
[[ -n "$image_ref" ]] || fail 'Configured cycling-platform image reference could not be determined.'
image_id="$("$DOCKER_BIN" image inspect --format '{{.Id}}' "$image_ref" 2>/dev/null || true)"
[[ -n "$image_id" ]] || fail 'Built image identity could not be determined.'
log "Image reference: $image_ref"
log "Image ID: $image_id"

CURRENT_STAGE="Compose validation"
log 'Validating rendered Compose configuration without printing it.'
"$COMPOSE_WRAPPER" config --quiet >/dev/null

CURRENT_STAGE="MariaDB health"
mariadb_container_id="$("$COMPOSE_WRAPPER" ps -q mariadb)"
[[ -n "$mariadb_container_id" ]] || fail 'MariaDB service is not running; start it with scripts/start_mariadb.sh and rerun deployment.'
mariadb_health="$("$DOCKER_BIN" inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$mariadb_container_id")"
[[ "$mariadb_health" == "healthy" ]] || fail "MariaDB service is not healthy (status: ${mariadb_health:-unknown})."
running_platform="$("$COMPOSE_WRAPPER" ps -q cycling-platform)"
[[ -z "$running_platform" ]] || fail 'A cycling-platform container is already running; wait for it to finish before deployment.'
log 'MariaDB is healthy and no platform job is active.'

CURRENT_STAGE="Reference database readiness"
"$REFERENCE_READINESS_SCRIPT" --check-only
log 'Reference database readiness passed.'

if [[ "$MODE" != bootstrap ]]; then
  CURRENT_STAGE="routine release admission"
  [[ "$image_id" =~ ^sha256:[0-9a-f]{64}$ ]] || fail 'Invalid candidate ID.'
  [[ "$("$DOCKER_BIN" image inspect --format '{{.Id}} {{.Os}}/{{.Architecture}}' "$image_id")" == "$image_id linux/arm64" ]] ||
    fail 'Candidate is not the pinned ARM64 image.'
  export D7_PLATFORM_IMAGE="$image_id"
  candidate="$(mktemp -d /tmp/cycling-release.XXXXXXXX)"
  old_baseline="$(sha256sum "$routine/baseline.json" | cut -d' ' -f1)"
  install -m 0600 "$routine/baseline.json" "$candidate/baseline.json"
  entry=run_daily_platform.R
  run_candidate() {
    "$COMPOSE_WRAPPER" -f "$override" run --rm --no-deps --pull never -T \
      -e R_ENVIRON_USER=/dev/null -e CYCLING_PLATFORM_RENVIRON_PATH=/dev/null \
      -e STRAVA_CLIENT_ID= -e STRAVA_CLIENT_SECRET= \
      --entrypoint Rscript "$@" </dev/null
  }
  extra=()
  if [[ "$MODE" == database ]]; then
    CURRENT_STAGE="matched recovery verification"
    python3 -EBs "$SCRIPT_DIR/local_recovery_capture.py" verify "$recovery"
    CURRENT_STAGE="matched recovery identity validation"
    [[ "$(sha256sum "$recovery/package.json" | cut -d' ' -f1)" == "$package_sha" ]] || fail 'Recovery package pin mismatch.'
    hold_since="$(stat -c %Y /srv/cycling/maintenance/hold)"
    jq -e --argjson hold "$hold_since" '(.created_at_utc | fromdateiso8601) >= $hold' "$recovery/state.json" >/dev/null ||
      fail 'Recovery must be captured under this continuous hold.'
    db_identity="$("$DOCKER_BIN" inspect --format '{{.Id}} {{.Image}}' "$mariadb_container_id")"
    db_epoch="$("$DOCKER_BIN" exec "$mariadb_container_id" awk '{print $22}' /proc/1/stat)"
    jq -e --arg rev "$old_revision" --arg image "$old_image" --arg db "$db_identity" --arg epoch "$db_epoch" '
      .application.revision==$rev and .application.image_id==$image and
      .source.host=="cycling-prod" and .source.synthetic==false and
      (.source.container+" "+.source.database_image)==$db and .source.database_process_epoch==$epoch' \
      "$recovery/acquisition.json" >/dev/null || fail 'Recovery does not match the active release and database.'
    CURRENT_STAGE="old-release admission command"
    admission_role=old
    admission_command_status=0
    if [[ "$from_pinned" == true ]]; then
      # The original pinned release predates admit-only. Run its own readers,
      # never the scheduled command, with the same checked admission and lock.
      D7_PLATFORM_IMAGE="$old_image" run_candidate cycling-platform --vanilla -e '
        suppressMessages(source("bootstrap.R"))
        pin <- commandArgs(TRUE)[[1L]]
        options(cycling.strava.routine=pin,cycling.strava.routine_owner_operation=TRUE,
          cycling.strava.routine_owner_requires_hold=TRUE)
        stopifnot(strava_routine_active())
        a <- child_handoff_read_json("/routine/authority.json")
        b <- child_handoff_read_json("/routine/baseline.json")
        stopifnot(identical(a$baseline_sha256,history_fixture_hash("/routine/baseline.json")),
          identical(a$config_sha256,history_fixture_hash("config/platform.yml")),
          identical(a$material_sha256,history_fixture_application_hash()),
          identical(a$entry_sha256,history_fixture_hash("scripts/operations/run_strava_routine.R")),
          identical(a$initial_stream_policy,routine_stream_policy_version()),
          child_handoff_hex(a$stream_review_key_sha256),child_handoff_int(a$provider_seconds,1L,3600L))
        con <- get_connection("cycling_platform_admin")
        invisible(DBI::dbExecute(con,"SET SESSION TRANSACTION READ ONLY"))
        acquire_platform_run_lock(con,"routine-release-admission")
        silver_reconciliation_gate(con,a$source_id)
        invisible(revision_with_transaction(con,{
          q <- canonical_sql(con)$q
          stopifnot(q("SELECT @@tx_read_only ro")$ro[[1L]]==1L,
            !nrow(q("SELECT 1 FROM cycling_platform_admin.pipeline_run WHERE run_status=\x27RUNNING\x27 LIMIT 1")))
          strava_routine_admit(con,a,b,load_config())
        }))
        release_platform_run_lock(con,"routine-release-admission")
        DBI::dbDisconnect(con)
        cat(rawToChar(history_json(list(outcome="ROUTINE_RELEASE_ADMITTED",authority_sha256=pin))))
      ' "$old_sha" >"$candidate/old-admission.stdout" 2>"$candidate/old-admission.stderr" || admission_command_status=$?
    else
      D7_PLATFORM_IMAGE="$old_image" run_candidate cycling-platform --vanilla "$entry" "$old_sha" admit-only \
        >"$candidate/old-admission.stdout" 2>"$candidate/old-admission.stderr" || admission_command_status=$?
    fi
    cat "$candidate/old-admission.stderr" >&2
    (( admission_command_status == 0 )) || exit "$admission_command_status"
    CURRENT_STAGE="old-release admission receipt validation"
    admission_validation_status=0
    jq -es --arg sha "$old_sha" 'length==1 and (.[0] | type=="object" and .outcome=="ROUTINE_RELEASE_ADMITTED" and .authority_sha256==$sha)' \
      "$candidate/old-admission.stdout" >/dev/null 2>"$candidate/old-admission-validation.stderr" || admission_validation_status=$?
    cat "$candidate/old-admission-validation.stderr" >&2
    (( admission_validation_status == 0 )) || exit "$admission_validation_status"
    CURRENT_STAGE="database planning"
    run_candidate cycling-platform --vanilla "$entry" "$old_sha" database-plan "$product_mode" >"$candidate/plan.json"
    CURRENT_STAGE="database plan receipt validation"
    jq -e '.outcome=="DATABASE_RELEASE_PLANNED"' "$candidate/plan.json" >/dev/null
    log "Recovery $package_sha; candidate $platform_commit $image_id"
    log "$(cat "$candidate/plan.json")"
    CURRENT_STAGE="database write authorisation"
    read -r -p 'Confirm continuous exclusion, independent custody (including Stage and credentials), and reviewed change. Type APPLY to authorise database writes: ' confirmed </dev/tty
    [[ "$confirmed" == APPLY ]] || fail 'Database mutation not authorised.'
    check_exclusion
    [[ "$(stat -c %Y /srv/cycling/maintenance/hold)" == "$hold_since" ]] || fail 'Maintenance hold changed.'
    [[ "$(sha256sum "$routine/authority.json" | cut -d' ' -f1)" == "$old_sha" ]] || fail 'Authority changed.'
    [[ "$(sha256sum "$routine/baseline.json" | cut -d' ' -f1)" == "$old_baseline" ]] || fail 'Baseline changed.'
    CURRENT_STAGE="database mutation; inspect durable state before any retry"
    run_candidate cycling-platform --vanilla "$entry" "$old_sha" database-apply "$product_mode" |
      jq -e --slurpfile plan "$candidate/plan.json" 'select(.outcome=="DATABASE_RELEASE_APPLIED" and .migrations==[$plan[0].pending[].migration_version])'
    CURRENT_STAGE="independent baseline verification"
    run_candidate cycling-platform --vanilla "$entry" "$old_sha" database-baseline "$product_mode" >"$candidate/baseline.json"
    jq -e '.outcome=="AFFECTED_BASELINE_VERIFIED"' "$candidate/baseline.json" >/dev/null
    jq -c '{ledger,activities,cohort_sha256,settings_sha256,versions}' "$candidate/baseline.json"
    extra=("$(sha256sum "$candidate/baseline.json" | cut -d' ' -f1)")
  fi
  baseline_sha="$(sha256sum "$candidate/baseline.json" | cut -d' ' -f1)"
  CURRENT_STAGE="candidate authority preparation"
  run_candidate cycling-platform --vanilla "$entry" "$old_sha" prepare-release "$platform_commit" "$image_id" ${extra[@]+"${extra[@]}"} >"$candidate/authority.json"
  CURRENT_STAGE="candidate authority validation"
  jq -e --arg rev "$platform_commit" --arg image "$image_id" --arg baseline "$baseline_sha" \
    '.revision==$rev and .image_id==$image and .baseline_sha256==$baseline' "$candidate/authority.json" >/dev/null
  # Only release fields may change; account, policy, budgets and seed survive.
  jq -es 'map(del(.revision,.image_id,.entry_sha256,.material_sha256,.config_sha256,.baseline_sha256)) | .[0]==.[1]' \
    "$routine/authority.json" "$candidate/authority.json" >/dev/null || fail 'Non-release authority changed.'
  new_sha="$(sha256sum "$candidate/authority.json" | cut -d' ' -f1)"
  CURRENT_STAGE="candidate admission command"
  admission_role=candidate
  admission_command_status=0
  admission_validation_status=not_run
  run_candidate -v "$candidate:/routine:ro" cycling-platform --vanilla "$entry" "$new_sha" admit-only \
    >"$candidate/candidate-admission.stdout" 2>"$candidate/candidate-admission.stderr" || admission_command_status=$?
  cat "$candidate/candidate-admission.stderr" >&2
  (( admission_command_status == 0 )) || exit "$admission_command_status"
  CURRENT_STAGE="candidate admission receipt validation"
  admission_validation_status=0
  jq -es --arg sha "$new_sha" --arg rev "$platform_commit" --arg image "$image_id" --arg baseline "$baseline_sha" \
    'length==1 and (.[0] | type=="object" and .outcome=="ROUTINE_RELEASE_ADMITTED" and .authority_sha256==$sha and .revision==$rev and .image_id==$image and .baseline_sha256==$baseline)' \
    "$candidate/candidate-admission.stdout" >/dev/null 2>"$candidate/candidate-admission-validation.stderr" || admission_validation_status=$?
  cat "$candidate/candidate-admission-validation.stderr" >&2
  (( admission_validation_status == 0 )) || exit "$admission_validation_status"
  log "Candidate release: $platform_commit $image_id $new_sha baseline=$baseline_sha"
  jq -c '{entry_sha256,material_sha256,config_sha256}' "$candidate/authority.json"
  CURRENT_STAGE="activation authorisation"
  read -r -p 'Confirm compatibility of the printed candidate release. Type ACTIVATE to approve: ' confirmed </dev/tty
  [[ "$confirmed" == ACTIVATE ]] || fail 'Activation not approved.'
  verify_retained_runtime || fail 'Previous runtime unavailable; activation refused.'
  check_exclusion
  [[ "$(sha256sum "$routine/baseline.json" | cut -d' ' -f1)" == "$old_baseline" ]] || fail 'Baseline changed.'
  [[ "$(sha256sum "$routine/authority.json" | cut -d' ' -f1)" == "$old_sha" ]] || fail 'Authority changed.'
  CURRENT_STAGE="atomic routine activation"
  # Copy from the private staging file, then verify the root-owned copy
  # before its single atomic rename. The previous file remains live until then.
  activation_tmp="$(sudo mktemp "$routine/.authority.XXXXXXXX")"
  sudo install -o root -g root -m 0444 "$candidate/authority.json" "$activation_tmp"
  [[ "$(sha256sum "$activation_tmp" | cut -d' ' -f1)" == "$new_sha" ]] || fail 'Installed candidate hash mismatch.'
  check_exclusion
  if [[ "$MODE" == database && "$baseline_sha" != "$old_baseline" ]]; then
    # The hold excludes readers during the two renames. Authority is the
    # last commit point; any interruption leaves the hold in place.
    baseline_tmp="$(sudo mktemp "$routine/.baseline.XXXXXXXX")"
    sudo install -o root -g root -m 0444 "$candidate/baseline.json" "$baseline_tmp"
    [[ "$(sha256sum "$baseline_tmp" | cut -d' ' -f1)" == "$baseline_sha" ]] || fail 'Installed baseline hash mismatch.'
    check_exclusion
    sudo mv -T "$baseline_tmp" "$routine/baseline.json"
  fi
  sudo mv -T "$activation_tmp" "$routine/authority.json"
  activation_tmp=""
  [[ "$(sha256sum "$routine/authority.json" | cut -d' ' -f1)" == "$new_sha" ]] || fail 'Active release uncertain; inspect before retry.'
  evidence="deployment_status: ready revision=$platform_commit image=$image_id authority=$new_sha baseline=$baseline_sha previous_revision=$old_revision previous_image=$old_image previous_authority=$old_sha previous_baseline=$old_baseline"
  if [[ "$MODE" == database ]]; then
    CURRENT_STAGE="activated admission command"
    admission_role=activated
    admission_command_status=0
    admission_validation_status=not_run
    run_candidate cycling-platform --vanilla "$entry" "$new_sha" admit-only \
      >"$candidate/activated-admission.stdout" 2>"$candidate/activated-admission.stderr" || admission_command_status=$?
    cat "$candidate/activated-admission.stderr" >&2
    (( admission_command_status == 0 )) || exit "$admission_command_status"
    CURRENT_STAGE="activated admission receipt validation"
    admission_validation_status=0
    jq -es --arg sha "$new_sha" 'length==1 and (.[0] | type=="object" and .outcome=="ROUTINE_RELEASE_ADMITTED" and .authority_sha256==$sha)' \
      "$candidate/activated-admission.stdout" >/dev/null 2>"$candidate/activated-admission-validation.stderr" || admission_validation_status=$?
    cat "$candidate/activated-admission-validation.stderr" >&2
    (( admission_validation_status == 0 )) || exit "$admission_validation_status"
    CURRENT_STAGE="post-activation exclusion verification"
    check_exclusion
    evidence="$evidence recovery=$package_sha mode=$product_mode"
  fi
  verify_retained_runtime || fail 'Previous runtime unavailable after activation; inspect installed release.'
  CURRENT_STAGE="successful deployment evidence"
  log "$evidence"
  if [[ -n "$EVIDENCE_FILE" ]]; then printf '%s\n' "$evidence" >>"$EVIDENCE_FILE"; fi
  if [[ "$MODE" == database ]]; then
    echo DATABASE_RELEASE_ACTIVATED_HOLD_RETAINED
  else
    echo ROUTINE_RELEASE_ACTIVATED
  fi
  exit 0
fi

CURRENT_STAGE="bootstrap/migration"
log 'Running required platform bootstrap and migrations.'
"$COMPOSE_WRAPPER" run --rm cycling-platform Rscript bootstrap_platform.R
log 'Platform bootstrap and migrations passed.'

CURRENT_STAGE="Reference publication"
log 'Publishing platform-owned Reference data.'
"$COMPOSE_WRAPPER" run --rm cycling-platform Rscript scripts/reference/publish_reference_data.R
log 'Reference publication passed.'

CURRENT_STAGE="publication validation"
log 'Running required publication validation.'
"$COMPOSE_WRAPPER" run --rm cycling-platform Rscript run_platform_validation.R --publication
log 'Publication validation passed.'

CURRENT_STAGE="evidence"
finish_time="$(date '+%Y-%m-%dT%H:%M:%S%z')"
{
  printf 'deployment_started_at: %s\n' "$START_TIME"
  printf 'deployment_finished_at: %s\n' "$finish_time"
  printf 'deployment_host: %s\n' "$(hostname -s)"
  printf 'infrastructure_commit: %s\n' "$infrastructure_commit"
  printf 'cycling_platform_commit: %s\n' "$actual_commit"
  printf 'cycling_platform_image_ref: %s\n' "$image_ref"
  printf 'cycling_platform_image_id: %s\n' "$image_id"
  printf 'bootstrap_result: passed\n'
  printf 'reference_publication_result: passed\n'
  printf 'publication_validation_result: passed\n'
  printf 'deployment_status: ready\n'
} >>"$DEPLOY_LOG"
if [[ -n "$EVIDENCE_FILE" ]]; then
  {
    printf 'deployment_started_at: %s\n' "$START_TIME"
    printf 'deployment_finished_at: %s\n' "$finish_time"
    printf 'deployment_host: %s\n' "$(hostname -s)"
    printf 'infrastructure_commit: %s\n' "$infrastructure_commit"
    printf 'cycling_platform_commit: %s\n' "$actual_commit"
    printf 'cycling_platform_image_ref: %s\n' "$image_ref"
    printf 'cycling_platform_image_id: %s\n' "$image_id"
    printf 'bootstrap_result: passed\n'
    printf 'reference_publication_result: passed\n'
    printf 'publication_validation_result: passed\n'
    printf 'deployment_status: ready\n'
  } >>"$EVIDENCE_FILE"
  log "Appended deployment evidence to $EVIDENCE_FILE"
fi

CURRENT_STAGE="complete"
log "Deployment ready at $finish_time. Bootstrap, Reference publication and publication validation passed; no ingestion ran and schedules were unchanged."
