#!/bin/bash
# Fixed container-local operations; invoked only after host/controller identity checks.
set -euo pipefail
umask 077
scope=$1; lifetime=$2; shift 2
[[ $scope =~ ^[a-f0-9]{32}$ && $lifetime =~ ^[0-9]+$ ]] || exit 64
export MYSQL_PWD="${MARIADB_ROOT_PASSWORD:?existing local administrative authority required}"
root=(mariadb --no-defaults --protocol=socket -uroot --batch --skip-column-names --unbuffered --skip-reconnect)
action=$1; shift
prefix="/tmp/l2-$scope"
epoch(){ awk '{print $22}' /proc/1/stat; }
# timeout runs inside the DB container, not merely around docker exec.
bounded(){ timeout --signal=TERM --kill-after=2 10 "$@"; }
launch(){
  local record=$1; shift
  [[ ! -e $record && ! -L $record ]] || exit 65
  setsid timeout --signal=TERM --kill-after=2 "$lifetime" "$@" <&0 &
  local pid=$!
  [[ -r /proc/$pid/stat ]] || { wait "$pid"; return; }
  printf '%s %s %s\n' "$pid" "$(awk '{print $22}' /proc/$pid/stat)" "$(epoch)" > "$record"
  local result=0
  wait "$pid" || result=$?
  # Keep incarnation records for owner inspection/cleanup; absence is verified separately.
  return "$result"
}
cancel(){
  local record=$1 pid started boot
  [[ -f $record && ! -L $record ]] || { echo 'owned record absent' >&2; exit 65; }
  read -r pid started boot < "$record"
  [[ $pid =~ ^[0-9]+$ && $started =~ ^[0-9]+$ && $boot == "$(epoch)" ]] || exit 65
  if [[ -r /proc/$pid/stat ]]; then
    [[ $(awk '{print $22}' /proc/$pid/stat) == "$started" ]] || exit 65
    grep -azq '^timeout' /proc/$pid/cmdline || exit 65
    kill -CONT -- "-$pid" 2>/dev/null || true
    kill -TERM -- "-$pid"
  fi
}
case "$action" in
  epoch) epoch ;;
  preflight) command -v setsid; command -v timeout; bounded "${root[@]}" -e "SELECT VERSION(),@@version_compile_machine,@@global.event_scheduler;" ;;
  register)
    db=$1; case "$db" in cycling_platform_admin|cycling_platform_raw|cycling_platform_reference|cycling_platform_silver|cycling_platform_gold) ;; *) exit 64;; esac
    (set -C; printf 'REGISTERED\n' > "$prefix-work-$db.state") ;;
  receipts)
    shopt -s nullglob; count=0
    for record in "$prefix"-*.pid "$prefix"-work-*.state; do
      [[ -f $record && ! -L $record ]] || exit 65
      count=$((count+1)); [[ $count -le 12 ]] || exit 65
      printf '%s\t' "${record##*/}"; cat "$record"
    done ;;
  work-status)
    pending=0; shopt -s nullglob
    for record in "$prefix"-work-*.state; do
      [[ -f $record && ! -L $record ]] || exit 65
      [[ $(cat "$record") == DONE:* ]] || pending=$((pending+1))
    done
    printf '%s\n' "$pending" ;;
  sessions) bounded "${root[@]}" -e "SELECT ID,USER,HOST,COALESCE(DB,''),COMMAND FROM information_schema.PROCESSLIST WHERE ID<>CONNECTION_ID() ORDER BY ID;" ;;
  holder)
    resource=$1; [[ $resource =~ ^[a-f0-9]{32}$ ]] || exit 64
    launch "$prefix-holder-$resource.pid" "${root[@]}" --force ;;
  holder-gone) [[ $1 =~ ^[0-9]+$ ]] || exit 64; bounded "${root[@]}" -e "SELECT COUNT(*) FROM information_schema.PROCESSLIST WHERE ID=$1;" ;;
  cancel-holder)
    resource=$1; connection=$2; boot=$3
    [[ $resource =~ ^[a-f0-9]{32}$ && $connection =~ ^[0-9]+$ && $boot == "$(epoch)" ]] || exit 65
    record="$prefix-holder-$resource.pid"
    [[ -f $record && ! -L $record ]] || exit 65
    read -r pid started recorded_epoch < "$record"
    [[ $recorded_epoch == "$boot" ]] || exit 65
    if [[ -r /proc/$pid/stat ]]; then [[ $(awk '{print $22}' /proc/$pid/stat) == "$started" ]] || exit 65; fi
    # Pending FTWRL may survive native-client termination. Cancel only this
    # original recorded session, same database process epoch, never by username.
    present=$(bounded "${root[@]}" -e "SELECT COUNT(*) FROM information_schema.PROCESSLIST WHERE ID=$connection AND USER='root';")
    if [[ $present == 1 ]]; then bounded "${root[@]}" -e "KILL CONNECTION $connection;"; fi
    cancel "$prefix-holder-$resource.pid" ;;
  versions)
    bounded "${root[@]}" -e "SELECT VERSION(),@@version_compile_machine,@@global.event_scheduler,@@global.read_only;"
    mariadb-dump --no-defaults --version
    printf '%s\n' "--single-transaction --quick --routines --triggers --max-statement-time=$lifetime; events=refuse-if-present" ;;
  metadata) lifetime=10; bounded "${root[@]}" --init-command='SET SESSION max_statement_time=5' ;;
  dump|cancel)
    capture=$1; db=$2
    [[ $capture == "$scope" ]] || exit 64
    case "$db" in cycling_platform_admin|cycling_platform_raw|cycling_platform_reference|cycling_platform_silver|cycling_platform_gold) ;; *) exit 64;; esac
    if [[ $action == cancel ]]; then
      [[ -e "$prefix-work-$db.state" ]] || exit 0
      cancel "$prefix-$db.pid"; exit
    fi
    [[ $(cat "$prefix-work-$db.state") == REGISTERED ]] || exit 65
    status=0
    launch "$prefix-$db.pid" mariadb-dump --no-defaults --protocol=socket -uroot --single-transaction --quick --routines --triggers --max-statement-time="$lifetime" "$db" || status=$?
    printf 'DONE:%s\n' "$status" > "$prefix-work-$db.state"
    printf 'M1_SOURCE_RESULT %s %s\n' "$db" "$status" >&2
    exit "$status" ;;
  *) exit 64 ;;
esac
