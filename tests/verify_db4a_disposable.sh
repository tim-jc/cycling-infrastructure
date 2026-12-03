#!/usr/bin/env bash
# This test accepts only the synthetic DB.4 test set, not production backups.
set -euo pipefail
umask 077
[[ $# == 3 && $3 =~ ^db2-[a-z0-9]{1,20}$ ]] || {
  echo 'Usage: bash tests/verify_db4a_disposable.sh SYNTHETIC_DB4_BACKUP NEW_OUTPUT_DIR db2-RUN' >&2
  exit 2
}
script_dir=$(cd "$(dirname "$0")/../scripts" && pwd -P)
input=$(cd "$1" && pwd -P)
mkdir "$2"
out=$(cd "$2" && pwd -P)
run=$3
endpoint="$(docker --context desktop-linux context inspect desktop-linux --format '{{.Endpoints.docker.Host}}')"
[[ "$endpoint" == "unix://$HOME/.docker/run/docker.sock" ]] || exit 2
docker_local() { env -i PATH="$PATH" HOME="$HOME" docker --context desktop-linux "$@"; }
(
  cd "$input"
  [[ $(shasum -a 256 ./*.sql.gz) == "$(cat SHA256SUMS)" ]]
)
prefix=2026-12-03_120000
prepare() {
  local layout=$1 domain
  mkdir "$out/$layout"
  for domain in admin raw reference silver gold; do
    [[ "$layout:$domain" == historical:reference ]] && continue
    cp "$input/cycling_platform_$domain.sql.gz" "$out/$layout/${prefix}_cycling_platform_$domain.sql.gz"
  done
  manifest "$layout"
}
manifest() (
  cd "$out/$1"
  shasum -a 256 ./*.sql.gz > SHA256SUMS
)
invoke() {
  local project=$1 layout=$2
  shift 2
  bash "$script_dir/restore_platform_database.sh" --confirm-empty-target \
    --db2-project "$project" --manifest "$out/$layout/SHA256SUMS" "$@" "$out/$layout/$prefix"
}
refuse() {
  local project=$1 layout=$2 reason=$3 log="$out/refusal-$4.log"
  if invoke "$project" "$layout" >"$log" 2>&1; then
    printf 'Unexpected restore success: %s\n' "$4" >&2
    exit 1
  fi
  grep -Fq "$reason" "$log"
  ! grep -Fq 'Restore complete.' "$log"
  printf 'Verified refusal: %s\n' "$4"
}
query() {
  docker_local exec -i "$1-restore-1" sh -c '
    export MYSQL_PWD="$MARIADB_PASSWORD"
    exec mariadb --user=cycling --batch --skip-column-names --execute "$1"
  ' sql "$2"
}
db2() { bash "$script_dir/db-assurance.sh" "$@"; }

prepare current
prepare historical
prepare checksum
printf '%064d  %s\n' 0 "${prefix}_cycling_platform_admin.sql.gz" >"$out/checksum/SHA256SUMS"
prepare corrupt
printf 'not gzip\n' >"$out/corrupt/${prefix}_cycling_platform_gold.sql.gz"
manifest corrupt
prepare unsupported
printf '%s\n' '-- unsupported dump' | gzip >"$out/unsupported/${prefix}_cycling_platform_gold.sql.gz"
manifest unsupported
prepare broken
gold="$out/broken/${prefix}_cycling_platform_gold.sql.gz"
gzip -cd "$input/cycling_platform_gold.sql.gz" |
  awk '/^\/\*!40103 SET TIME_ZONE=@OLD_TIME_ZONE / {print "INSERT INTO db4a_missing_table VALUES (1);"} {print}' |
  gzip >"$gold"
manifest broken

refuse not-disposable current 'DB.2 requires a disposable project name' unsafe
for layout in current historical; do
  project="$run${layout:0:1}"
  db2 up "$project"
  printf 'If verification stops, preserve %s and use DB.2 down on %s after inspection.\n' "$out" "$project"
  if [[ "$layout" == current ]]; then
    refuse "$project" checksum 'Backup manifest checksum or membership mismatch' checksum
    refuse "$project" corrupt 'gzip integrity validation failed' gzip
    refuse "$project" unsupported 'No database content was imported' unsupported
    [[ $(query "$project" "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA LIKE 'cycling_platform_%'") == 0 ]]
  fi
  invoke "$project" "$layout" | tee "$out/restore-$layout.log"
  [[ $(query "$project" "SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA='cycling_platform_admin' AND DEFINER='cycling@%' AND SECURITY_TYPE='DEFINER'") == 19 ]]
  [[ $(query "$project" "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='cycling_platform_silver' AND DEFINER='cycling@%'") == 4 ]]
  [[ $(query "$project" "SELECT COUNT(*) FROM cycling_platform_raw.activities a LEFT JOIN cycling_platform_admin.etl_run r ON a.run_id=r.run_id WHERE r.run_id IS NULL") == 0 ]]
  [[ $(query "$project" "SELECT COUNT(*) FROM cycling_platform_silver.activity_source_map m LEFT JOIN cycling_platform_silver.activity_identity i USING(activity_key) LEFT JOIN cycling_platform_admin.data_source s ON s.source_id=m.source_id WHERE i.activity_key IS NULL OR s.source_id IS NULL") == 0 ]]
  [[ $(query "$project" "SELECT COUNT(*) FROM cycling_platform_admin.v_operational_debt_condition_latest WHERE debt_key='raw_activity_details'") == 1 ]]
  [[ $(query "$project" "SELECT COUNT(*) FROM cycling_platform_admin.v_platform_health_latest") == 1 ]]
  [[ $(query "$project" "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='cycling_platform_stage'") == 0 ]]
  if [[ "$layout" == historical ]]; then
    [[ $(query "$project" "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='cycling_platform_reference'") == 0 ]]
  else
    [[ $(query "$project" "SELECT COUNT(*) FROM cycling_platform_reference.planned_events WHERE event_key='db-assurance'") == 1 ]]
  fi
  for probe in identity-update identity-delete map-update map-delete; do
    case "$probe" in
      identity-update) sql='UPDATE cycling_platform_silver.activity_identity SET activity_key=activity_key ORDER BY activity_key LIMIT 1'; reason='identities are immutable' ;;
      identity-delete) sql='DELETE FROM cycling_platform_silver.activity_identity ORDER BY activity_key LIMIT 1'; reason='identities cannot be deleted' ;;
      map-update) sql='UPDATE cycling_platform_silver.activity_source_map SET activity_key=activity_key LIMIT 1'; reason='source mappings are immutable' ;;
      map-delete) sql='DELETE FROM cycling_platform_silver.activity_source_map LIMIT 1'; reason='source mappings cannot be deleted' ;;
    esac
    if error=$(query "$project" "$sql" 2>&1); then exit 1; fi
    [[ "$error" == *"ERROR 1644 (45000)"* && "$error" == *"$reason"* ]]
  done
  refuse "$project" "$layout" 'Restore is allowed only into a fresh empty target' "$layout-nonempty"
  (cd "$out/$layout" && shasum -a 256 -c SHA256SUMS)
  db2 down "$project"
done
project="${run}b"
db2 up "$project"
refuse "$project" broken 'Foundation import failed for cycling_platform_gold' import
refuse "$project" current 'Restore is allowed only into a fresh empty target' partial
db2 down "$project"
(cd "$input" && shasum -a 256 -c SHA256SUMS)
printf 'DB4A_DISPOSABLE_VERIFIED\n'
