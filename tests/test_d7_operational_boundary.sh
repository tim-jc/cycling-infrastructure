#!/usr/bin/env bash
# Run only inside a disposable, network-disabled Linux container.
set -euo pipefail
[[ -f /.dockerenv && "$(hostname -s)" == cycling-prod && "$(id -u)" == 0 && ! -e /srv/cycling ]]
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
export FIXTURE="$tmp"
mkdir "$tmp/bin"
export PATH="$tmp/bin:$PATH"
cp "$root/scripts/"{d7_maintenance,run_d7_routine}.sh "$tmp"
printf '%s\n' '#!/bin/bash' 'echo analytics >>"$FIXTURE/calls"' >"$tmp/run_analytics_refresh.sh"
cat >"$tmp/compose.sh" <<'MOCK'
#!/bin/bash
case "$CASE" in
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
      *"pipeline_run_id=42 AND pipeline_run_id>41"*)
        [[ "${CASE:-}" != no_receipt ]] && echo 1 || echo 0 ;;
    esac
    done ;;
  *) exit 1 ;;
esac
MOCK
chmod 700 "$tmp/"{compose,run_analytics_refresh}.sh "$tmp/bin/docker"
maintenance() { bash "$tmp/d7_maintenance.sh" "$@"; }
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
for writer in deploy_platform deploy_analytics publish_analytics run_daily_platform run_platform_validation run_analytics_refresh; do
  rc=0
  bash "$root/scripts/$writer.sh" >"$tmp/writer.log" 2>&1 || rc=$?
  [[ "$rc" == 75 ]]
  grep -q D7_MAINTENANCE_EXCLUDED "$tmp/writer.log"
done
mkdir -p /srv/cycling/config/d7 /srv/cycling/logs/platform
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
export CASE
for CASE in missing stale ambiguous failed no_receipt success; do
  args=("$(printf 'a%.0s' {1..64})" "sha256:$(printf 'b%.0s' {1..64})")
  if [[ "$CASE" != success ]]; then
    refuse bash "$tmp/run_d7_routine.sh" "${args[@]}"
    [[ ! -e "$tmp/calls" ]]
  else
    bash "$tmp/run_d7_routine.sh" "${args[@]}"
    [[ "$(cat "$tmp/calls")" == analytics ]]
  fi
done
echo D7_ROUTINE_PUBLICATION_SHELL_BOUNDARY_VERIFIED
