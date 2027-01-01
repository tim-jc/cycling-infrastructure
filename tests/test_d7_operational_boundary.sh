#!/usr/bin/env bash
# Run only inside a disposable, network-disabled Linux container.
set -euo pipefail
[[ -f /.dockerenv && "$(hostname -s)" == cycling-prod && "$(id -u)" == 0 && ! -e /srv/cycling ]]
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
export FIXTURE="$tmp"
mkdir "$tmp/bin"
export PATH="$tmp/bin:$PATH"
cp "$root/scripts/"{platform_maintenance,run_daily_platform,notify_platform_outer_failure}.sh "$tmp"
export NTFY_TOPIC=fixture CURL_BIN="$tmp/notify"
printf '%s\n' '#!/bin/bash' 'printf "%s\n" "$@" >>"$FIXTURE/alerts"' 'cat >>"$FIXTURE/alerts"' >"$CURL_BIN"
chmod 700 "$CURL_BIN"
printf '%s\n' '#!/bin/bash' '[[ "$*" == --from-daily && /dev/fd/9 -ef /tmp/cycling-platform-daily.lock ]] || exit 75' 'echo analytics >>"$FIXTURE/calls"' '[[ "$CASE" != analytics_failed ]]' >"$tmp/run_analytics_refresh.sh"
cat >"$tmp/compose.sh" <<'MOCK'
#!/bin/bash
case "$CASE" in
  partial|partial_mismatch) echo 'STRAVA_ROUTINE_VERIFIED_PUBLICATION 42'; exit 2 ;;
  failed_marker) echo 'STRAVA_ROUTINE_VERIFIED_PUBLICATION 42'; exit 7 ;;
  missing) echo no-marker ;;
  stale) echo 'STRAVA_ROUTINE_VERIFIED_PUBLICATION 41' ;;
  ambiguous) printf '%s\n' 'STRAVA_ROUTINE_VERIFIED_PUBLICATION 42' 'STRAVA_ROUTINE_VERIFIED_PUBLICATION 43' ;;
  failed) exit 7 ;;
  *) echo 'STRAVA_ROUTINE_VERIFIED_PUBLICATION 42' ;;
esac
MOCK
cat >"$tmp/bin/docker" <<'MOCK'
#!/bin/bash
set -eu
case "$1" in
  ps) [[ ! -f "$FIXTURE/busy" ]] || echo cycling-analytics-test ;;
  image) echo "sha256:$(printf 'b%.0s' {1..64}) linux/arm64" ;;
  exec) while IFS= read -r sql; do
    case "$sql" in
      *GET_LOCK*) echo 1 ;;
      *"run_status='RUNNING'"*) [[ ! -f "$FIXTURE/open" ]] && echo 0 || echo 1 ;;
      *"MAX(pipeline_run_id)"*) echo 41 ;;
      *"pipeline_run_id=42 AND pipeline_run_id>41"*) matched=yes ;;
      *"AND run_status="*)
        [[ "${matched:-}" == yes ]] || exit 1
        if [[ "$CASE" == partial ]]; then
          [[ "$sql" == *"run_status='FAILED' AND failure_class='google_health_failed_cycling_ready'"* ]] && echo 1 || echo 0
        elif [[ "$CASE" == no_receipt || "$CASE" == partial_mismatch ]]; then echo 0
        else [[ "$sql" == *"run_status='SUCCESS' AND failure_class IS NULL"* ]] && echo 1 || echo 0
        fi ;;
    esac
    done ;;
  *) exit 1 ;;
esac
MOCK
chmod 700 "$tmp/"{compose,run_analytics_refresh}.sh "$tmp/bin/docker"
maintenance() { bash "$tmp/platform_maintenance.sh" "$@"; }
refuse() { if "$@"; then echo "Unexpected success: $1" >&2; exit 1; fi; }
active=/srv/cycling/maintenance/active.json
cat >"$tmp/record" <<'JSON'
{"version":"cycling-d7-maintenance-v1","host":"cycling-prod","state":"active","schedules_suspended":true,"consumers_suspended":true,"drained":true,"manual_writers_excluded":true}
JSON
refuse maintenance enter WRONG
[[ ! -e /srv/cycling ]]
maintenance enter OWNER_AUTHORISE_D7_HOLD
touch "$tmp/busy"
refuse maintenance publish "$tmp/record" OWNER_VERIFIED_DRAIN_AND_RECOVERY
rm -- "$tmp/busy"
maintenance publish "$tmp/record" OWNER_VERIFIED_DRAIN_AND_RECOVERY
pin="$(sha256sum "$active" | cut -d' ' -f1)"
for writer in deploy_platform deploy_analytics publish_analytics run_analytics_refresh; do
  rc=0
  bash "$root/scripts/$writer.sh" >"$tmp/writer.log" 2>&1 || rc=$?
  [[ "$rc" == 75 ]]
  grep -q D7_MAINTENANCE_EXCLUDED "$tmp/writer.log"
done
mkdir -p /srv/cycling/config/d7/routine /srv/cycling/logs/platform
printf '{"image_id":"sha256:%s"}\n' "$(printf 'b%.0s' {1..64})" >/srv/cycling/config/d7/routine/authority.json
touch /srv/cycling/config/d7/routine/baseline.json
touch /srv/cycling/config/d7/routine.compose.yml "$tmp/schedules" "$tmp/open"
printf 'legacy schedules remain suspended\n' >"$tmp/schedules"
schedules="$(sha256sum "$tmp/schedules")"
refuse maintenance release "$(printf '0%.0s' {1..64})" OWNER_AUTHORISE_D7_RELEASE
refuse maintenance release "$pin" OWNER_AUTHORISE_D7_RELEASE
[[ -f "$active" && -d /srv/cycling/maintenance/hold ]]
rm -- "$tmp/open"
maintenance release "$pin" OWNER_AUTHORISE_D7_RELEASE
[[ ! -e "$active" && ! -e /srv/cycling/maintenance/hold ]]
[[ "$(sha256sum "$tmp/schedules")" == "$schedules" ]]
cmp "$tmp/record" "/srv/cycling/maintenance/released-$pin.json"
echo D7_MAINTENANCE_SHELL_BOUNDARY_VERIFIED
maintenance enter OWNER_AUTHORISE_D7_HOLD
routine=/srv/cycling/config/d7/routine
cp "$routine/authority.json" "$tmp/routine-original"
printf 'baseline' >"$routine/baseline.json"
printf '{"baseline_sha256":"%s"}' "$(sha256sum "$routine/baseline.json" | cut -d' ' -f1)" >"$routine/authority.json"
pin="$(sha256sum "$routine/authority.json" | cut -d' ' -f1)"
refuse maintenance release-deployment "$pin" WRONG
refuse maintenance release-deployment "$(printf '0%.0s' {1..64})" OWNER_AUTHORISE_DEPLOYMENT_RELEASE
printf 'changed' >>"$routine/baseline.json"
refuse maintenance release-deployment "$pin" OWNER_AUTHORISE_DEPLOYMENT_RELEASE
[[ -d /srv/cycling/maintenance/hold ]]
printf 'baseline' >"$routine/baseline.json"
maintenance release-deployment "$pin" OWNER_AUTHORISE_DEPLOYMENT_RELEASE
[[ ! -e /srv/cycling/maintenance/hold ]]
echo DATABASE_RELEASE_EXCLUSION_VERIFIED
cp "$tmp/routine-original" "$routine/authority.json"
truncate -s 0 "$routine/baseline.json"
export CASE
for CASE in missing stale ambiguous failed failed_marker no_receipt partial_mismatch success; do
  args=()
  if [[ "$CASE" != success ]]; then
    refuse bash "$tmp/run_daily_platform.sh" "${args[@]}"
    [[ ! -e "$tmp/calls" ]]
  else
    bash "$tmp/run_daily_platform.sh" "${args[@]}"
    [[ "$(cat "$tmp/calls")" == analytics ]]
  fi
done
grep -q 'Status: publication_withheld_or_owner_hold' "$tmp/alerts"
for CASE in partial analytics_failed; do
  : >"$tmp/alerts"
  rm "$tmp/calls"
  rc=0
  bash "$tmp/run_daily_platform.sh" || rc=$?
  [[ "$(cat "$tmp/calls")" == analytics ]]
  if [[ "$CASE" == partial ]]; then
    [[ "$rc" == 2 ]]
    grep -Fxq 'Title: Google Health failed; cycling publication verified.' "$tmp/alerts"
    grep -Fxq 'Context: Google Health failed; cycling publication verified.' "$tmp/alerts"
    ! grep -q 'publication not verified' "$tmp/alerts" || exit 1
  else
    [[ "$rc" == 1 && ! -s "$tmp/alerts" ]]
  fi
done
echo D7_ROUTINE_PUBLICATION_SHELL_BOUNDARY_VERIFIED
source "$tmp/notify_platform_outer_failure.sh"
send_platform_outer_failure_notification 2 strava_revision_routine publication_withheld_or_owner_hold
grep -Fxq 'Title: cycling-platform outer failure' "$tmp/alerts"
grep -q 'Context: Routine publication not verified.' "$tmp/alerts"
