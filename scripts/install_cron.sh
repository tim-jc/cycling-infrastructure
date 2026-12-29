#!/usr/bin/env bash
set -euo pipefail

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

START_MARKER="# >>> CYCLING_PLATFORM_START >>>"
END_MARKER="# <<< CYCLING_PLATFORM_END <<<"
EXPECTED_USER="${CRON_EXPECTED_USER:-tim}"
PRODUCTION_ROOT="${CRON_PRODUCTION_ROOT:-/home/tim/cycling-infrastructure}"
ROUTINE_SCRIPT="$PRODUCTION_ROOT/scripts/run_daily_platform.sh"
HOOK=/srv/cycling/config/d7/analytics-compose-no-deps.sh
ANALYTICS_SCRIPT="$PRODUCTION_ROOT/scripts/run_analytics_refresh.sh"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/analytics_schedule.sh
source "$SCRIPT_DIR/analytics_schedule.sh"
MODE="install"
old_line=""

usage() {
  cat <<'USAGE'
Usage: COMPOSE_PROJECT_NAME=project install_cron.sh [--dry-run|--show|--help]
       COMPOSE_PROJECT_NAME=project install_cron.sh --replace-pinned OLD_SHA OLD_IMAGE

  --dry-run  Print the complete crontab that would be installed.
  --show     Print only the canonical managed block.
  --help     Show this help.
USAGE
}

managed_block() {
  local line
  line="$(analytics_cron_line "$ROUTINE_SCRIPT")" || fail 'Supply the reviewed Compose project name.'
  printf '%s\n' \
    "$START_MARKER" \
    "$line" \
    "$END_MARKER"
}

fail() {
  printf '[install-cron] ERROR: %s\n' "$*" >&2
  exit 1
}

if [[ ${1:-} == --replace-pinned ]]; then
  [[ $# == 3 && "$2" =~ ^[a-f0-9]{64}$ && "$3" =~ ^sha256:[a-f0-9]{64}$ ]] || fail 'Supply the exact former authority and image pins.'
  old_line="0 2,20 * * * COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME:?} COMPOSE_WRAPPER=$HOOK $PRODUCTION_ROOT/scripts/run_d7_routine.sh $2 $3 >> /srv/cycling/logs/platform/d7-scheduled.log 2>&1"
  shift 3
fi
if (( $# > 1 )); then
  usage >&2
  exit 2
fi

if (( $# == 1 )); then
  case "$1" in
    --dry-run)
      MODE="dry-run"
      ;;
    --show)
      managed_block
      exit 0
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
fi

if [[ "$("${ID_BIN:-id}" -un)" != "$EXPECTED_USER" ]]; then
  fail "Run this script as '$EXPECTED_USER', not through sudo."
fi

CRONTAB_BIN="${CRONTAB_BIN:-crontab}"
command -v "$CRONTAB_BIN" >/dev/null 2>&1 || fail "crontab is unavailable; run scripts/bootstrap.sh first."

if [[ "$MODE" == "install" ]]; then
  repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  [[ "$repository_root" == "$PRODUCTION_ROOT" ]] ||
    fail "The infrastructure repository must be located at $PRODUCTION_ROOT."
  [[ -r "$ROUTINE_SCRIPT" ]] || fail "Required script is missing: $ROUTINE_SCRIPT"
  [[ -x "$HOOK" && ! -L "$HOOK" ]] || fail "Required Analytics hook is missing: $HOOK"
  for p in /srv/cycling/maintenance/{hold,active.json} /tmp/cycling-platform-{daily,deployment,validation,database-restore}.lock; do
    [[ ! -e "$p" && ! -L "$p" ]] || fail "Operation excluded: $p"
  done
  [[ -x "$ANALYTICS_SCRIPT" ]] || fail "Required executable is missing: $ANALYTICS_SCRIPT"
  [[ "${COMPOSE_PROJECT_NAME:-}" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || fail 'Supply the reviewed Compose project name.'
  [[ -f /srv/cycling/config/d7/routine/authority.json ]] || fail 'Activate the routine before installing its schedule.'
  python3 -IB -c 'import json,re,sys; a=json.load(open(sys.argv[1])); sys.exit(not re.fullmatch("sha256:[a-f0-9]{64}",a.get("image_id","")))' \
    /srv/cycling/config/d7/routine/authority.json || fail 'No converted active release.'
fi

existing_file="$(mktemp)"
filtered_file="$(mktemp)"
proposed_file="$(mktemp)"
cleanup() {
  rm -f -- "$existing_file" "$filtered_file" "$proposed_file"
}
trap cleanup EXIT

"$CRONTAB_BIN" -l >"$existing_file" || fail 'Cannot read the existing crontab; inspect it before installation.'

start_count="$(grep -Fxc "$START_MARKER" "$existing_file" || true)"
end_count="$(grep -Fxc "$END_MARKER" "$existing_file" || true)"
if [[ "$start_count" != "$end_count" || "$start_count" -gt 1 ]]; then
  fail "Managed cron markers are unbalanced; repair the crontab manually before rerunning."
fi

if ! awk -v start="$START_MARKER" -v end="$END_MARKER" '
  $0 == start {
    if (in_managed_block) exit 1
    in_managed_block = 1
    next
  }
  $0 == end {
    if (!in_managed_block) exit 1
    in_managed_block = 0
    next
  }
  END { if (in_managed_block) exit 1 }
' "$existing_file"; then
  fail "Managed cron markers are malformed; repair the crontab manually before rerunning."
fi

awk -v start="$START_MARKER" -v end="$END_MARKER" '
  $0 == start { in_managed_block = 1; next }
  $0 == end { in_managed_block = 0; next }
  !in_managed_block { print }
' "$existing_file" >"$filtered_file"
if [[ -n "$old_line" ]]; then
  [[ "$(grep -Fxc "$old_line" "$filtered_file" || true)" == 1 ]] || fail 'Expected one exact unmanaged pinned line.'
  awk -v line="$old_line" '$0 != line' "$filtered_file" >"$proposed_file"
  mv "$proposed_file" "$filtered_file"
fi
if grep -Eq '^[[:space:]]*[^#[:space:]].*(run_daily_platform|run_platform_validation|run_analytics_refresh|run_d7_routine)\.sh' "$filtered_file"; then
  fail 'Unmanaged Cycling writer or duplicate routine; review the existing crontab first.'
fi

# Remove trailing blank lines before appending one canonical block.
awk '
  { lines[NR] = $0 }
  $0 !~ /^[[:space:]]*$/ { last_content = NR }
  END {
    for (line = 1; line <= last_content; line++) {
      print lines[line]
    }
  }
' "$filtered_file" >"$proposed_file"

if [[ -s "$proposed_file" ]]; then
  printf '\n' >>"$proposed_file"
fi
managed_block >>"$proposed_file"

if cmp -s "$existing_file" "$proposed_file"; then
  printf '[install-cron] Managed cron block is already current; no changes made.\n'
  exit 0
fi

if [[ "$MODE" == "dry-run" ]]; then
  printf '[install-cron] Crontab would be updated to:\n'
  cat "$proposed_file"
  exit 0
fi

"$CRONTAB_BIN" -l | cmp -s - "$existing_file" || fail 'Crontab changed during review.'
"$CRONTAB_BIN" "$proposed_file"
"$CRONTAB_BIN" -l | cmp -s - "$proposed_file" || fail 'Installed crontab differs from the proposal.'
printf '[install-cron] Installed the cycling production managed cron block and preserved unrelated entries.\n'
