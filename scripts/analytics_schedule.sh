#!/usr/bin/env bash

# Infrastructure is the single owner of the Pi production analytics schedule.
ANALYTICS_CRON_EXPRESSION="0 2,20 * * *"

analytics_cron_line() {
  local refresh_script="$1"
  [[ ${COMPOSE_PROJECT_NAME:-} =~ ^[a-z0-9][a-z0-9_-]*$ ]] || return 1
  printf '%s COMPOSE_PROJECT_NAME=%s COMPOSE_WRAPPER=/srv/cycling/config/d7/analytics-compose-no-deps.sh /bin/bash %s >> /srv/cycling/logs/platform/d7-scheduled.log 2>&1\n' "$ANALYTICS_CRON_EXPRESSION" "$COMPOSE_PROJECT_NAME" "$refresh_script"
}
