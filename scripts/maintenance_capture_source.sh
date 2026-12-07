#!/usr/bin/env bash
# Internal M1 adapter: invoked only inside a verified disposable DB.2 source.
set -euo pipefail
[[ ${M1_DISPOSABLE_DB2:-} == 1 ]] || { echo 'M1 disposable adapter marker required' >&2; exit 64; }
export MYSQL_PWD="${MARIADB_ROOT_PASSWORD:?disposable root credential missing}"
root=(mariadb --no-defaults --protocol=socket --user=root --batch --skip-column-names --unbuffered --skip-reconnect)
action=${1:-}; shift || true
case "$action" in
  holder)
    id=${1:-}; [[ $id =~ ^[a-f0-9]{32}$ ]] || exit 64
    umask 077
    printf '%s %s\n' "$$" "$(awk '{print $22}' /proc/$$/stat)" > "/tmp/m1-holder-$id.pid"
    exec "${root[@]}" --force ;;
  epoch) awk '{print $22}' /proc/1/stat ;;
  cancel-holder)
    id=${1:-}; connection=${2:-}; epoch=${3:-}
    [[ $id =~ ^[a-f0-9]{32}$ && $connection =~ ^[0-9]+$ && $epoch =~ ^[0-9]+$ ]] || exit 64
    [[ $(awk '{print $22}' /proc/1/stat) == "$epoch" ]] || exit 65
    record="/tmp/m1-holder-$id.pid"
    [[ -f $record && ! -L $record ]] || { echo 'owned holder record missing' >&2; exit 65; }
    read -r pid started < "$record"
    if [[ -r /proc/$pid/stat ]]; then
      [[ $(awk '{print $22}' "/proc/$pid/stat") == "$started" ]] || exit 65
      grep -azq 'mariadb' "/proc/$pid/cmdline" || exit 65
    fi
    # Only the original non-reconnecting holder's recorded session, same server epoch.
    present=$("${root[@]}" --execute="SELECT COUNT(*) FROM information_schema.PROCESSLIST WHERE ID=$connection AND USER='root';")
    if [[ $present == 1 ]]; then
      "${root[@]}" --execute="KILL CONNECTION $connection;"
    fi
    if [[ -r /proc/$pid/stat ]] && [[ $(awk '{print $22}' "/proc/$pid/stat") == "$started" ]]; then
      kill -TERM "$pid" 2>/dev/null || true
    fi
    rm -f -- "$record" ;;
  holder-gone)
    id=${1:-}; [[ $id =~ ^[0-9]+$ ]] || exit 64
    exec "${root[@]}" --execute="SELECT COUNT(*) FROM information_schema.PROCESSLIST WHERE ID=$id;" ;;
  observe)
    exec "${root[@]}" --execute="SELECT COUNT(*) FROM information_schema.PROCESSLIST WHERE USER='cycling';" ;;
  versions)
    "${root[@]}" --execute='SELECT VERSION(),@@version_compile_machine,@@global.event_scheduler,@@global.read_only;'
    mariadb-dump --no-defaults --version
    mariadb-dump --no-defaults --single-transaction --quick --routines --triggers --help |
      awk '/^(single-transaction|quick |routines |triggers |lock-tables |lock-all-tables |flush-logs |master-data |dump-slave |events |force )/' ;;
  metadata)
    exec "${root[@]}" --execute="SELECT VERSION(),@@global.sql_mode,@@global.time_zone,@@character_set_server,@@collation_server; SELECT SCHEMA_NAME,DEFAULT_CHARACTER_SET_NAME,DEFAULT_COLLATION_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME IN ('cycling_platform_admin','cycling_platform_raw','cycling_platform_reference','cycling_platform_silver','cycling_platform_gold') ORDER BY 1; SELECT TABLE_SCHEMA,TABLE_NAME,TABLE_TYPE,ENGINE FROM information_schema.TABLES WHERE TABLE_SCHEMA IN ('cycling_platform_admin','cycling_platform_raw','cycling_platform_reference','cycling_platform_silver','cycling_platform_gold') ORDER BY 1,2; SELECT * FROM cycling_platform_admin.m1_ledger ORDER BY version; SELECT v FROM cycling_platform_admin.m1_state WHERE id=1;" ;;
  dump|cancel|pause)
    capture=${1:-}; db=${2:-}
    [[ $capture =~ ^[a-f0-9]{32}$ ]] || exit 64
    case "$db" in cycling_platform_admin|cycling_platform_raw|cycling_platform_reference|cycling_platform_silver|cycling_platform_gold) ;; *) exit 64;; esac
    record="/tmp/m1-$capture-$db.pid"
    if [[ $action == cancel || $action == pause ]]; then
      [[ -f $record && ! -L $record ]] || exit 0
      read -r pid started < "$record"
      [[ $pid =~ ^[0-9]+$ && $started =~ ^[0-9]+$ ]] || exit 65
      if [[ -r /proc/$pid/stat ]]; then
        actual=$(awk '{print $22}' "/proc/$pid/stat")
        [[ $actual == "$started" ]] || { echo 'owned process identity mismatch' >&2; exit 65; }
        grep -azq 'mariadb-dump' "/proc/$pid/cmdline" || exit 65
        if [[ $action == pause ]]; then
          kill -STOP "$pid"
        else
          kill -CONT "$pid" 2>/dev/null || true
          kill -TERM "$pid"
        fi
      fi
      exit 0
    fi
    umask 077
    [[ ! -e $record ]] || exit 65
    export MYSQL_PWD="${MARIADB_PASSWORD:?disposable client credential missing}"
    mariadb-dump --no-defaults --protocol=socket --user=cycling --single-transaction --quick --routines --triggers "$db" &
    child=$!
    # Record only our just-created child and Linux process incarnation.
    if [[ -r /proc/$child/stat ]]; then
      printf '%s %s\n' "$child" "$(awk '{print $22}' "/proc/$child/stat")" > "$record"
    fi
    trap 'rm -f -- "$record"' EXIT
    status=0; wait "$child" || status=$?
    printf 'M1_SOURCE_RESULT %s %s\n' "$db" "$status" >&2
    exit "$status" ;;
  *) echo 'unknown fixed M1 adapter action' >&2; exit 64 ;;
esac
