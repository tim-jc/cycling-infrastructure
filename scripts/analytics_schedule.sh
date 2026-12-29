#!/usr/bin/env bash

# Infrastructure is the single owner of the Pi production analytics schedule.
ANALYTICS_CRON_EXPRESSION="0 2,20 * * *"

analytics_cron_line() {
  local refresh_script="$1"
  [[ ${COMPOSE_PROJECT_NAME:-} =~ ^[a-z0-9][a-z0-9_-]*$ ]] || return 1
  printf '%s COMPOSE_PROJECT_NAME=%s COMPOSE_WRAPPER=/srv/cycling/config/d7/analytics-compose-no-deps.sh /bin/bash %s >> /srv/cycling/logs/platform/d7-scheduled.log 2>&1\n' "$ANALYTICS_CRON_EXPRESSION" "$COMPOSE_PROJECT_NAME" "$refresh_script"
}

analytics_next_refresh_text() {
  local current_hhmm="$1"

  [[ "$current_hhmm" =~ ^[0-2][0-9][0-5][0-9]$ ]] || return 1
  (( 10#${current_hhmm:0:2} <= 23 )) || return 1

  if (( 10#$current_hhmm < 200 )); then
    printf '%s\n' 'after 02:00 cycling publication'
  elif (( 10#$current_hhmm < 2000 )); then
    printf '%s\n' 'after 20:00 cycling publication'
  else
    printf '%s\n' 'after 02:00 cycling publication'
  fi
}
