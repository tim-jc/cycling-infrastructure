#!/usr/bin/env bash
set -euo pipefail
umask 077
[[ "$(hostname -s)" == cycling-prod && $# == 0 ]] || exit 64
dir="$(cd "$(dirname "$0")" && pwd)"
source "$dir/notify_platform_outer_failure.sh"
COMPOSE_ENV_FILE="$dir/../compose/.env"
stage=admission
lock=
routine_exit() {
  local status=$?
  if (( status != 0 )) && [[ "$stage" != analytics ]]; then
    send_platform_outer_failure_notification "$status" strava_revision_routine "$stage" || true
  fi
  if [[ -n "${lock:-}" ]]; then rmdir "$lock"; fi
  return "$status"
}
trap routine_exit EXIT
root=/srv/cycling/maintenance
stage=maintenance_or_exclusion
if [[ -d "$root/hold" || -f "$root/active.json" ]]; then stage=maintenance_hold; fi
[[ ! -e "$root/hold" && ! -L "$root/hold" && ! -e "$root/active.json" && ! -L "$root/active.json" ]] || exit 75
mkdir /tmp/cycling-platform-daily.lock || exit 75
lock=/tmp/cycling-platform-daily.lock
for p in "$root/hold" "$root/active.json" /tmp/cycling-platform-{deployment,validation,database-restore}.lock; do
  [[ ! -e "$p" && ! -L "$p" ]] || exit 75
done
stage=admission
cfg=/srv/cycling/config/d7/routine.compose.yml
routine=/srv/cycling/config/d7/routine
for p in /srv/cycling/config/d7 "$routine" "$routine/authority.json" "$routine/baseline.json"; do
  [[ ! -L "$p" && "$(stat -c %u "$p")" == 0 ]] || exit 65
  mode="$(stat -c %a "$p")"
  (( (8#$mode & 022) == 0 )) || exit 65
done
[[ -f "$routine/authority.json" && -f "$routine/baseline.json" ]] || exit 65
authority_sha="$(sha256sum "$routine/authority.json" | cut -d' ' -f1)"
export D7_PLATFORM_IMAGE="$(python3 -IB -c 'import json,sys; print(json.load(open(sys.argv[1]))["image_id"])' "$routine/authority.json")"
[[ "$D7_PLATFORM_IMAGE" =~ ^sha256:[a-f0-9]{64}$ ]] || exit 65
[[ -f "$cfg" && ! -L "$cfg" && "$(stat -c %u "$cfg")" == 0 ]] || exit 65
permissions="$(stat -c %a "$cfg")"
(( (8#$permissions & 022) == 0 )) || exit 65
actual_image="$(docker image inspect --format '{{.Id}} {{.Os}}/{{.Architecture}}' "$D7_PLATFORM_IMAGE")"
[[ "$actual_image" == "$D7_PLATFORM_IMAGE linux/arm64" ]] || exit 65
receipt="$(mktemp /srv/cycling/logs/platform/d7-routine.XXXXXXXX)"
printf 'Routine output: %s\n' "$receipt"
routine_query() {
  docker exec -i cycling-mariadb sh -ec '
    export MYSQL_PWD="${MARIADB_PASSWORD:?}"
    exec mariadb --no-defaults --protocol=socket --user="${MARIADB_USER:?}" --batch --skip-column-names
  '
}
previous="$(routine_query <<'SQL'
START TRANSACTION READ ONLY;
SELECT COALESCE(MAX(pipeline_run_id),0) FROM cycling_platform_admin.pipeline_run
WHERE pipeline_name='strava_revision_routine';
ROLLBACK;
SQL
)"
[[ "$previous" =~ ^(0|[1-9][0-9]{0,18})$ ]] || exit 65
stage=publication_withheld_or_owner_hold
status=0
"$dir/compose.sh" -f "$cfg" run --rm --no-deps --pull never -T \
  --entrypoint Rscript cycling-platform --vanilla run_daily_platform.R "$authority_sha" >"$receipt" || status=$?
case "$status" in
  0) outcome="run_status='SUCCESS' AND failure_class IS NULL" ;;
  2) outcome="run_status='FAILED' AND failure_class='google_health_failed_cycling_ready'" ;;
  *) exit "$status" ;;
esac
last="$(tail -n 1 "$receipt")"
publication_pattern='^STRAVA_ROUTINE_VERIFIED_PUBLICATION ([1-9][0-9]{0,18})$'
[[ "$last" =~ $publication_pattern ]] || exit 65
id="${BASH_REMATCH[1]}"
marker_count="$(grep -c '^STRAVA_ROUTINE_VERIFIED_PUBLICATION ' "$receipt")"
[[ "$marker_count" == 1 ]] || exit 65
verified="$(routine_query <<SQL
START TRANSACTION READ ONLY;
SELECT COUNT(*) FROM cycling_platform_admin.pipeline_run
WHERE pipeline_run_id=$id AND pipeline_run_id>$previous AND pipeline_name='strava_revision_routine'
AND $outcome AND completed_at IS NOT NULL;
ROLLBACK;
SQL
)"
[[ "$verified" == 1 && ! -e "$root/hold" && ! -L "$root/hold" &&
   ! -e "$root/active.json" && ! -L "$root/active.json" ]] || exit 75
stage=analytics
"$dir/run_analytics_refresh.sh" --from-daily 9<"$lock"
if (( status == 2 )); then
  stage=google_health_failed_cycling_published
  exit 2
fi
