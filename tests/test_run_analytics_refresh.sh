#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'status=$?; rm -rf -- "$TMP"; exit "$status"' EXIT
mkdir -p "$TMP/bin" "$TMP/compose" "$TMP/logs" "$TMP/output/index_files" "$TMP/runtime"
printf '%s\n' 'NTFY_TOPIC=platform-topic-must-not-be-used' 'CYCLING_ANALYTICS_NTFY_TOPIC=analytics-topic' 'NTFY_BASE_URL=https://notify.invalid' >"$TMP/compose/.env"
CALLS="$TMP/calls"
CRONTAB_STATE="$TMP/crontab"
export CALLS CRONTAB_STATE MOCK_NOTIFICATION_BODY="$TMP/notification-body" MOCK_NOTIFICATION_ARGS="$TMP/notification-args"

cat >"$TMP/bin/docker" <<'MOCK'
#!/bin/bash
set -eu
[[ "$1 $2 $3" == 'exec -i cycling-mariadb' && -d "$DAILY_LOCK_DIR" ]]
sql=$(cat)
[[ "$sql" == *'START TRANSACTION READ ONLY'* && "$sql" == *'completed_at_utc=last_publication_at_utc'* ]]
[[ "$sql" == *'google_health_failed_cycling_ready'* && "$sql" == *'downstream_token IS NOT NULL'* ]]
printf '%s\n' "${MOCK_READY:-1}"
MOCK
cat >"$TMP/bin/compose" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf 'compose %s\n' "$*" >>"$CALLS"
[[ -d "$DAILY_LOCK_DIR" && "$*" == 'run --rm --no-deps '* ]]
context_dir=""
context_target=""; next_refresh=""
while (($#)); do
  case "$1" in
    --volume)
      case "$2" in
        *:/app/output:rw) MOCK_OUTPUT_FILE="${2%%:*}/index.html" ;;
        *:/run/cycling-analytics-notification:rw) context_dir="${2%%:*}" ;;
      esac
      shift 2 ;;
    --env)
      [[ "$2" == DASHBOARD_NOTIFICATION_CONTEXT_FILE=* ]] && context_target="$2"
      [[ "$2" == CYCLING_ANALYTICS_NEXT_REFRESH_TEXT=* ]] && next_refresh="${2#*=}"
      shift 2
      ;;
    *) shift ;;
  esac
done
printf '%s\n' 'analytics container output'
if [[ "${MOCK_PARTIAL:-no}" == yes ]]; then
  printf '%s\n' 'partial output' >"$MOCK_OUTPUT_FILE"
  if [[ "${MOCK_INTERRUPT:-no}" == yes ]]; then kill -TERM "$PPID"; fi
fi
if [[ "${MOCK_COMPOSE_STATUS:-0}" == 0 ]]; then
  if [[ "${MOCK_WRITE_CONTEXT:-yes}" == yes ]]; then
    [[ "$context_target" == 'DASHBOARD_NOTIFICATION_CONTEXT_FILE=/run/cycling-analytics-notification/context.txt' ]]
    printf '%s\n' 'Rendered: 27 Aug 12:00' 'YTD: 100 mi | 2 tons | 8 hr' 'Latest ride: 20 mi on 26 Aug' "Next refresh: $next_refresh" >"$context_dir/context.txt"
    mkdir -p "$(dirname "$MOCK_OUTPUT_FILE")/index_files"
    printf '%s\n' 'dependency' >"$(dirname "$MOCK_OUTPUT_FILE")/index_files/app.js"
  fi
  if [[ "${MOCK_WRITE_OUTPUT:-yes}" == yes ]]; then
    printf '%s\n' '<html>fresh dashboard</html>' >"$MOCK_OUTPUT_FILE"
    touch -t 203001010000 "$MOCK_OUTPUT_FILE"
  fi
fi
exit "${MOCK_COMPOSE_STATUS:-0}"
MOCK

cat >"$TMP/bin/curl" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf 'curl %s\n' "$*" >>"$CALLS"
printf '%s\n' "$*" >"$MOCK_NOTIFICATION_ARGS"
body_file=""
while (($#)); do
  if [[ "$1" == --data-binary ]]; then body_file="${2#@}"; break; fi
  shift
done
[[ -n "$body_file" ]]
cp "$body_file" "$MOCK_NOTIFICATION_BODY"
exit "${MOCK_CURL_STATUS:-0}"
MOCK

cat >"$TMP/bin/hostname" <<'MOCK'
#!/usr/bin/env bash
[[ "${MOCK_HOSTNAME_FAIL:-no}" != yes ]] || exit 1
printf '%s\n' cycling-prod
MOCK

cat >"$TMP/bin/date" <<'MOCK'
#!/usr/bin/env bash
[[ "${1:-}" == '+%H%M' ]] && { printf '%s\n' '1200'; exit 0; }
printf '%s\n' '2026-08-27T12:00:00+01:00'
MOCK

cat >"$TMP/bin/crontab" <<'MOCK'
#!/usr/bin/env bash
printf 'crontab %s\n' "$*" >>"$CALLS"
[[ "${1:-}" == -l ]] || exit 2
[[ -s "$CRONTAB_STATE" ]] || exit 1
cat "$CRONTAB_STATE"
MOCK


cat >"$TMP/bin/publisher" <<'MOCK'
#!/usr/bin/env bash
printf 'publisher %s\n' "$*" >>"$CALLS"
exit "${MOCK_PUBLISH_STATUS:-0}"
MOCK
chmod 700 "$TMP/bin/"*
invoke_wrapper() {
  COMPOSE_DIR="$TMP/compose" \
  COMPOSE_WRAPPER="$TMP/bin/compose" \
  LOG_DIR="$TMP/logs" \
  DEPLOY_LOCK_DIR="$TMP/analytics-deploy.lock" \
  RENDER_LOCK_DIR="$TMP/analytics-render.lock" \
  RESTORE_LOCK_DIR="$TMP/restore.lock" \
  DAILY_LOCK_DIR="$TMP/platform-daily.lock" \
  VALIDATION_LOCK_DIR="$TMP/platform-validation.lock" \
  PLATFORM_DEPLOY_LOCK_DIR="$TMP/platform-deployment.lock" \
  DOCKER_BIN="$TMP/bin/docker" \
  RUNTIME_TMP_PARENT="$TMP/runtime" \
  CURL_BIN="$TMP/bin/curl" \
  HOSTNAME_BIN="$TMP/bin/hostname" \
  DATE_BIN="$TMP/bin/date" \
  CRONTAB_BIN="$TMP/bin/crontab" \
  ANALYTICS_OUTPUT_DIR="$TMP/output" \
  ANALYTICS_PUBLISHER="$TMP/bin/publisher" \
  COMPOSE_PROJECT_NAME=fixture \
  ANALYTICS_SCRIPT="/home/tim/cycling-infrastructure/scripts/run_daily_platform.sh" \
  "$ROOT/scripts/run_analytics_refresh.sh" "$@"
}

reset_case() {
  : >"$CALLS"
  rm -rf "$MOCK_NOTIFICATION_BODY" "$MOCK_NOTIFICATION_ARGS" "$TMP/output/index.html" "$TMP/output/index_files"
  rmdir "$TMP/analytics-render.lock" "$TMP/analytics-deploy.lock" "$TMP/restore.lock" 2>/dev/null || true
}

assert_runtime_clean() {
  [[ ! -d "$TMP/analytics-render.lock" && ! -d "$TMP/platform-daily.lock" ]]
  [[ -z "$(find "$TMP/runtime" -mindepth 1 -print -quit)" ]]
}

# Successful execution returns zero, captures output, consumes application
# context, validates fresh output and cleans transient state.
reset_case
MOCK_COMPOSE_STATUS=0 invoke_wrapper
status=$?
[[ "$status" == 0 ]]
assert_runtime_clean
grep -q '^compose run --rm --no-deps --volume .*:/run/cycling-analytics-notification:rw --volume .*:/app/output:rw --env DASHBOARD_NOTIFICATION_CONTEXT_FILE=/run/cycling-analytics-notification/context.txt --env CYCLING_ANALYTICS_NEXT_REFRESH_TEXT=not scheduled cycling-analytics$' "$CALLS"
grep -q 'analytics container output' "$TMP/logs/analytics_refresh.log"
grep -q 'START =====' "$TMP/logs/analytics_refresh.log"
grep -q 'END status=0' "$TMP/logs/analytics_refresh.log"
grep -q '^Rendered: 27 Aug 12:00$' "$MOCK_NOTIFICATION_BODY"
grep -q '^publisher --from-refresh$' "$CALLS"
grep -q '^Host: cycling-prod$' "$MOCK_NOTIFICATION_BODY"
grep -q '^YTD: 100 mi | 2 tons | 8 hr$' "$MOCK_NOTIFICATION_BODY"
grep -q '^Latest ride: 20 mi on 26 Aug$' "$MOCK_NOTIFICATION_BODY"
grep -q '^Next refresh: not scheduled$' "$MOCK_NOTIFICATION_BODY"
grep -q 'Title: Dashboard published' "$MOCK_NOTIFICATION_ARGS"
grep -Fq 'Click: https://cycling.pastthegrid.uk' "$MOCK_NOTIFICATION_ARGS"
grep -q 'https://notify.invalid/analytics-topic' "$MOCK_NOTIFICATION_ARGS"
if grep -Eq 'platform-topic-must-not-be-used' "$MOCK_NOTIFICATION_ARGS" "$MOCK_NOTIFICATION_BODY"; then echo 'analytics notification used platform topic' >&2; exit 1; fi
# Missing analytics configuration never falls back to the platform topic.

# The exact installed cron line enables an infrastructure-supplied next-run value.
printf '%s\n' '0 2,20 * * * COMPOSE_PROJECT_NAME=fixture COMPOSE_WRAPPER=/srv/cycling/config/d7/analytics-compose-no-deps.sh /bin/bash /home/tim/cycling-infrastructure/scripts/run_daily_platform.sh >> /srv/cycling/logs/platform/d7-scheduled.log 2>&1' >"$CRONTAB_STATE"
reset_case
MOCK_COMPOSE_STATUS=0 invoke_wrapper
grep -q 'CYCLING_ANALYTICS_NEXT_REFRESH_TEXT=after 20:00 cycling publication' "$CALLS"
grep -q '^Next refresh: after 20:00 cycling publication$' "$MOCK_NOTIFICATION_BODY"
: >"$CRONTAB_STATE"

# Notification remains best effort and does not change render status.
printf '%s\n' 'NTFY_TOPIC=platform-topic-must-not-be-used' 'NTFY_BASE_URL=https://notify.invalid' >"$TMP/compose/.env"
reset_case
MOCK_COMPOSE_STATUS=0 invoke_wrapper
[[ ! -e "$MOCK_NOTIFICATION_BODY" && ! -e "$MOCK_NOTIFICATION_ARGS" ]]
grep -q 'CYCLING_ANALYTICS_NTFY_TOPIC is not configured' "$TMP/logs/analytics_refresh.log"
if grep -q 'platform-topic-must-not-be-used' "$CALLS"; then echo 'missing analytics topic fell back to platform topic' >&2; exit 1; fi
printf '%s\n' 'NTFY_TOPIC=platform-topic-must-not-be-used' 'CYCLING_ANALYTICS_NTFY_TOPIC=' 'NTFY_BASE_URL=https://notify.invalid' >"$TMP/compose/.env"
reset_case
set +e
MOCK_COMPOSE_STATUS=29 invoke_wrapper
status=$?
set -e
[[ "$status" == 29 ]]
[[ ! -e "$MOCK_NOTIFICATION_BODY" && ! -e "$MOCK_NOTIFICATION_ARGS" ]]
grep -q 'preserving refresh status 29' "$TMP/logs/analytics_refresh.log"
if grep -q 'platform-topic-must-not-be-used' "$CALLS"; then echo 'empty analytics topic fell back to platform topic' >&2; exit 1; fi
# Host identity is a required host-side operational fact; failure is explicit
# and occurs before Compose execution.
printf '%s\n' 'NTFY_TOPIC=platform-topic-must-not-be-used' 'CYCLING_ANALYTICS_NTFY_TOPIC=analytics-topic' 'NTFY_BASE_URL=https://notify.invalid' >"$TMP/compose/.env"
reset_case
set +e
MOCK_HOSTNAME_FAIL=yes invoke_wrapper
status=$?
set -e
[[ "$status" == 1 ]]
assert_runtime_clean
if grep -q '^compose ' "$CALLS"; then echo 'hostname failure invoked Compose' >&2; exit 1; fi
grep -q 'cannot resolve the physical host short name' "$TMP/logs/analytics_refresh.log"

# Compose failure preserves the exact application status and notification
# transport failure cannot replace it.
reset_case
set +e
MOCK_COMPOSE_STATUS=42 invoke_wrapper
status=$?
set -e
[[ "$status" == 42 ]]
assert_runtime_clean
grep -q '^Host: cycling-prod$' "$MOCK_NOTIFICATION_BODY"
grep -q '^Operation: analytics refresh and publication$' "$MOCK_NOTIFICATION_BODY"
grep -q '^Failed stage: render$' "$MOCK_NOTIFICATION_BODY"
grep -q '^Exit status: 42$' "$MOCK_NOTIFICATION_BODY"
grep -q 'https://notify.invalid/analytics-topic' "$MOCK_NOTIFICATION_ARGS"
grep -q 'END status=42' "$TMP/logs/analytics_refresh.log"

reset_case
set +e
MOCK_COMPOSE_STATUS=37 MOCK_CURL_STATUS=9 invoke_wrapper
status=$?
set -e
if grep -q '^publisher ' "$CALLS"; then echo 'render failure invoked publisher' >&2; exit 1; fi
[[ "$status" == 37 ]]
assert_runtime_clean
grep -q 'preserving refresh status 37' "$TMP/logs/analytics_refresh.log"

# A notification transport failure after a valid render remains best effort.
reset_case
MOCK_COMPOSE_STATUS=0 MOCK_CURL_STATUS=9 invoke_wrapper

assert_runtime_clean
grep -q 'preserving successful render status 0' "$TMP/logs/analytics_refresh.log"
# A successful render followed by publication failure retains the artefact,
# reports the publication stage and propagates non-zero.
reset_case
set +e
MOCK_COMPOSE_STATUS=0 MOCK_PUBLISH_STATUS=23 invoke_wrapper
status=$?
set -e
[[ "$status" == 23 && -s "$TMP/output/index.html" ]]
grep -q '^publisher --from-refresh$' "$CALLS"
grep -q '^Failed stage: publication$' "$MOCK_NOTIFICATION_BODY"
grep -q '^Render result: succeeded; local artefact retained$' "$MOCK_NOTIFICATION_BODY"
grep -q 'Title: cycling-analytics publication failed' "$MOCK_NOTIFICATION_ARGS"

# A zero container status with no fresh persistent artefact fails validation.
reset_case
set +e
MOCK_COMPOSE_STATUS=0 MOCK_WRITE_OUTPUT=no invoke_wrapper
status=$?
set -e
[[ "$status" == 1 ]]
assert_runtime_clean
grep -q 'Output validation failed' "$TMP/logs/analytics_refresh.log"

# A duplicate render is a harmless skip; deployment and restore are blocking
# errors. Existing foreign locks are never removed.
reset_case; mkdir "$TMP/analytics-render.lock"
invoke_wrapper
[[ -d "$TMP/analytics-render.lock" ]]
if grep -q '^compose ' "$CALLS"; then echo 'duplicate render invoked Compose' >&2; exit 1; fi
rmdir "$TMP/analytics-render.lock"
for blocking_lock in analytics-deploy restore; do
  reset_case; mkdir "$TMP/$blocking_lock.lock"
  set +e; invoke_wrapper; status=$?; set -e
  [[ "$status" == 1 && -d "$TMP/$blocking_lock.lock" ]]
  if grep -q '^compose ' "$CALLS"; then echo "$blocking_lock lock invoked Compose" >&2; exit 1; fi
  rmdir "$TMP/$blocking_lock.lock"
done

# Manual readers cannot overlap writers or consume a withheld publication.
for blocking_lock in platform-daily platform-validation platform-deployment; do
  reset_case; mkdir "$TMP/$blocking_lock.lock"
  if invoke_wrapper; then exit 1; fi
  [[ -d "$TMP/$blocking_lock.lock" && ! -s "$CALLS" ]]
  rmdir "$TMP/$blocking_lock.lock"
done
reset_case
if MOCK_READY=0 invoke_wrapper; then exit 1; fi
if invoke_wrapper --from-daily; then exit 1; fi
[[ ! -s "$CALLS" ]]
assert_runtime_clean

# No Git publication or scheduling command is part of the wrapper.
if grep -Eq 'git (add|commit|push)|systemctl|crontab [^-]' "$CALLS"; then
  echo 'analytics runtime crossed publication or scheduling boundary' >&2
  exit 1
fi
ANALYTICS_TEST_SECRET=must-not-appear MOCK_COMPOSE_STATUS=0 invoke_wrapper
if grep -R -q 'must-not-appear' "$TMP/logs" "$MOCK_NOTIFICATION_BODY" "$MOCK_NOTIFICATION_ARGS"; then echo 'runtime secret leaked' >&2; exit 1; fi

printf '%s\n' 'analytics refresh runtime tests: passed'

for interruption in no yes; do
  reset_case
  mkdir "$TMP/output/index_files"
  printf 'previous dashboard\n' >"$TMP/output/index.html"
  printf 'previous asset\n' >"$TMP/output/index_files/previous.js"
  expected=42
  [[ "$interruption" == no ]] || expected=143
  status=0
  (MOCK_PARTIAL=yes MOCK_INTERRUPT="$interruption" MOCK_COMPOSE_STATUS=42 invoke_wrapper) || status=$?
  [[ "$status" == "$expected" ]]
  [[ "$(cat "$TMP/output/index.html")" == 'previous dashboard' ]]
  [[ "$(cat "$TMP/output/index_files/previous.js")" == 'previous asset' ]]
  ! grep -q '^publisher ' "$CALLS"
  assert_runtime_clean
done
MOCK_COMPOSE_STATUS=0 invoke_wrapper
[[ "$(cat "$TMP/output/index.html")" == '<html>fresh dashboard</html>' ]]
[[ -s "$TMP/output/index_files/app.js" && ! -e "$TMP/output/index_files/previous.js" ]]
[[ -z "$(find "$TMP" -maxdepth 1 -name '.analytics-render.*' -print -quit)" ]]
printf '%s\n' D7_ANALYTICS_ATOMIC_PUBLICATION_VERIFIED
