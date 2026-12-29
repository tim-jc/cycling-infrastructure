#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" LANG=C.UTF-8 LC_ALL=C.UTF-8
umask 077
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"; PLATFORM_DIR="${PLATFORM_DIR:-/home/tim/cycling-platform}"; COMPOSE="${COMPOSE_WRAPPER:-$SCRIPT_DIR/compose.sh}"
OUTPUT=""; SET=""; RESTORE_AT=""; RUNTIME=""; STATIC=""; DEPLOY=""; BOOTSTRAP=""; OPERATIONS=""; DEBT="none"
MODE=""; RECEIPT=""; ANALYTICS=""
fail(){ printf '[recovery-acceptance] ERROR: %s\n' "$*" >&2; exit 1; }
while (( $# )); do case "$1" in --output) OUTPUT="${2:-}"; shift 2;; --backup-set) SET="${2:-}"; shift 2;; --restore-completed-at) RESTORE_AT="${2:-}"; shift 2;; --runtime-credentials) RUNTIME="${2:-}"; shift 2;; --static-config) STATIC="${2:-}"; shift 2;; --deployment-ready) DEPLOY="${2:-}"; shift 2;; --bootstrap-migration) BOOTSTRAP="${2:-}"; shift 2;; --isolated) MODE=isolated; shift;; --live-receipt) MODE=live; RECEIPT="${2:-}"; shift 2;; --analytics) ANALYTICS="${2:-}"; shift 2;; --operational-checks) OPERATIONS="${2:-}"; shift 2;; --technical-debt) DEBT="${2:-}"; shift 2;; -h|--help) echo 'Usage: record_recovery_acceptance.sh --output FILE --backup-set PREFIX --restore-completed-at ISO_TIME --runtime-credentials passed --static-config passed --deployment-ready passed --bootstrap-migration passed --operational-checks passed (--isolated | --live-receipt FILE --analytics passed) [--technical-debt TEXT]'; exit 0;; *) fail "Unknown argument: $1";; esac; done
[[ "$OUTPUT" =~ ^/[A-Za-z0-9._/-]+$ ]] || fail 'Output must be a safe absolute path.'; [[ "$SET" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}$ ]] || fail 'Backup set prefix is invalid.'; [[ "$RESTORE_AT" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T ]] || fail 'Restore completion time must be ISO-like.'
for result in "$RUNTIME" "$STATIC" "$DEPLOY" "$BOOTSTRAP" "$OPERATIONS"; do [[ "$result" == passed ]] || fail 'All acceptance result flags must be passed.'; done
[[ -n "$MODE" ]] || fail 'Select isolated restore or live service acceptance.'
[[ "$RESTORE_AT" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || fail 'Expected UTC restore timestamp YYYY-MM-DDTHH:MM:SSZ.'
restore_sql="${RESTORE_AT%Z}"
restore_sql="${restore_sql/T/ }"
static_config="${STATIC_CONFIG_PATH:-$ROOT/compose/.env}"; runtime="${RUNTIME_RENVIRON:-/srv/cycling/config/platform/runtime.Renviron}"
"$SCRIPT_DIR/verify_static_config.sh" --plaintext "$static_config" >/dev/null
[[ "$(stat -c '%U:%G %a' "$runtime")" == 'tim:tim 600' ]] || fail 'Runtime credential metadata is not canonical.'
for lock in /tmp/cycling-platform-{daily,validation,deployment,database-restore}.lock /tmp/cycling-analytics-{deployment,render}.lock; do [[ ! -e "$lock" && ! -L "$lock" ]] || fail "Managed lock remains: $lock"; done
mariadb_id="$($COMPOSE ps -q mariadb)"; [[ -n "$mariadb_id" ]] || fail 'MariaDB is not running.'; health="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$mariadb_id")"; [[ "$health" == healthy ]] || fail "MariaDB is not healthy: $health"
platform_running="$($COMPOSE ps -q cycling-platform)"; [[ -z "$platform_running" ]] || fail 'A platform job remains running.'
host="$(hostname -s)"; cron_state=disabled
cron="$(crontab -l 2>&1)" || [[ "$cron" == "no crontab for $(id -un)" ]] || fail 'Cannot establish schedule state.'
if grep -Eq 'CYCLING_PLATFORM_START|^[[:space:]]*[^#[:space:]].*(run_d7_routine|run_daily_platform|run_platform_validation|run_analytics_refresh)\.sh' <<<"$cron"; then cron_state=enabled; fi
infra_sha="$(git -C "$ROOT" rev-parse HEAD)"; platform_sha="$(git -C "$PLATFORM_DIR" rev-parse HEAD)"
if [[ "$MODE" == isolated ]]; then
  [[ "$host" != cycling-prod && "$cron_state" == disabled && -z "$RECEIPT$ANALYTICS" ]] || fail 'Isolated acceptance requires a non-production host and no production schedule or live results.'
  image_ref="$($COMPOSE config --images | awk '/^cycling-platform:/ {print; exit}')"
  image_id="$(docker image inspect --format '{{.Id}}' "$image_ref")"
  result='isolated_restore=passed live_service=not_tested'
else
  [[ "$host" == cycling-prod && "$ANALYTICS" == passed && "$cron_state" == disabled ]] || fail 'Verify live service before restoring schedules.'
  for p in /srv/cycling/maintenance/{hold,active.json}; do [[ ! -e "$p" && ! -L "$p" ]] || fail 'Maintenance active.'; done
  routine=/srv/cycling/config/d7/routine
  image_id="$(jq -er .image_id "$routine/authority.json")"
  [[ "$(jq -er .revision "$routine/authority.json")" == "$platform_sha" &&
     "$(docker image inspect --format '{{.Id}}' "$image_id")" == "$image_id" &&
     "$(sha256sum "$routine/baseline.json" | cut -d' ' -f1)" == "$(jq -er .baseline_sha256 "$routine/authority.json")" ]] || fail 'Active release mismatch.'
  [[ "$RECEIPT" =~ ^/srv/cycling/logs/platform/d7-routine\.[A-Za-z0-9]+$ && -f "$RECEIPT" && ! -L "$RECEIPT" ]] || fail 'Expected exact routine receipt.'
  marker="$(tail -n 1 "$RECEIPT")"
  [[ "$marker" =~ ^STRAVA_ROUTINE_VERIFIED_PUBLICATION\ ([1-9][0-9]{0,18})$ ]] || fail 'Missing publication marker.'
  id="${BASH_REMATCH[1]}"
  [[ "$(grep -c '^STRAVA_ROUTINE_VERIFIED_PUBLICATION ' "$RECEIPT")" == 1 ]] || fail 'Ambiguous marker.'
  verified="$(docker exec -i cycling-mariadb sh -ec '
    export MYSQL_PWD="${MARIADB_PASSWORD:?}"
    exec mariadb --no-defaults --protocol=socket --user="${MARIADB_USER:?}" --batch --skip-column-names
  ' <<SQL
START TRANSACTION READ ONLY;
SELECT COUNT(*) FROM cycling_platform_admin.pipeline_run WHERE pipeline_run_id=$id
AND pipeline_name='strava_revision_routine' AND run_status='SUCCESS' AND completed_at IS NOT NULL
AND started_at >= '$restore_sql';
ROLLBACK;
SQL
)"
  [[ "$verified" == 1 ]] || fail 'No matching durable post-restore success.'
  result="live_service=passed routine_invocation=$id analytics=passed authority_sha256=$(sha256sum "$routine/authority.json" | cut -d' ' -f1)"
fi
outdir="$(dirname "$OUTPUT")"; [[ -d "$outdir" && -w "$outdir" ]] || fail 'Evidence output directory is unavailable.'; tmp="${OUTPUT}.tmp.$$"; trap 'rm -f -- "$tmp"' EXIT
printf 'format=cycling-recovery-acceptance-v3\nrecorded_at_utc=%s\nrecovery_host=%s\nbackup_set=%s\ndatabase_restore_result=passed\ndatabase_restore_completed_at=%s\nstatic_config_verification=passed\nruntime_credential_verification=passed\ninfrastructure_commit=%s\nplatform_commit=%s\nimage_id=%s\ndeployment_ready=passed\nbootstrap_migration_result=passed\nacceptance_scope=%s\n%s\noperational_checks_result=passed\nruntime_credential_metadata=tim:tim-0600\nmariadb_health=healthy\nproduction_schedule=%s\nmanaged_locks=clear\nplatform_containers=none\naccepted_technical_debt=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$host" "$SET" "$RESTORE_AT" "$infra_sha" "$platform_sha" "$image_id" "$MODE" "$result" "$cron_state" "$(printf '%s' "$DEBT" | tr '\n=' '  ')" >"$tmp"
chmod 600 "$tmp"; mv -f -- "$tmp" "$OUTPUT"; trap - EXIT; printf '[recovery-acceptance] Acceptance evidence recorded: %s\n' "$OUTPUT"
