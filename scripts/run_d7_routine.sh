#!/usr/bin/env bash
set -euo pipefail
umask 077
[[ "$(hostname -s)" == cycling-prod && $# == 2 && "$1" =~ ^[0-9a-f]{64}$ &&
   "$2" =~ ^sha256:[0-9a-f]{64}$ ]] || exit 64
export D7_PLATFORM_IMAGE="$2"
root=/srv/cycling/maintenance
[[ ! -e "$root/hold" && ! -L "$root/hold" && ! -e "$root/active.json" && ! -L "$root/active.json" ]] || exit 75
lock=/tmp/cycling-platform-daily.lock
mkdir "$lock" || exit 75
trap 'rmdir "$lock"' EXIT
[[ ! -e "$root/hold" && ! -e "$root/active.json" && ! -e /tmp/cycling-platform-deployment.lock &&
   ! -e /tmp/cycling-platform-database-restore.lock ]] || exit 75
dir="$(cd "$(dirname "$0")" && pwd)"
cfg=/srv/cycling/config/d7/routine.compose.yml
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
"$dir/compose.sh" -f "$cfg" run --rm --no-deps --pull never -T \
  --entrypoint Rscript cycling-platform --vanilla scripts/operations/run_strava_routine.R "$1" >"$receipt"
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
AND run_status='SUCCESS' AND completed_at IS NOT NULL;
ROLLBACK;
SQL
)"
[[ "$verified" == 1 && ! -e "$root/hold" && ! -e "$root/active.json" ]] || exit 75
"$dir/run_analytics_refresh.sh"
