#!/usr/bin/env bash
set -euo pipefail

fail() { printf 'DB.2: %s\n' "$*" >&2; exit 1; }
[[ $# == 2 ]] || fail 'Usage: bash scripts/db-assurance.sh {up|verify|down} db2-RUN'
action=$1
project=$2
[[ $project =~ ^db2-[a-z0-9]{1,24}$ ]] || fail 'Expected a project of the form db2-RUN (lowercase letters/digits).'
case $action in up|verify|down) ;; *) fail 'Unknown action.' ;; esac
root=$(cd "$(dirname "$0")/.." && pwd -P)
docker_local() { env -i PATH="$PATH" HOME="$HOME" docker --context desktop-linux "$@"; }
endpoint=$(docker_local context inspect desktop-linux --format '{{.Endpoints.docker.Host}}')
[[ $endpoint == "unix://$HOME/.docker/run/docker.sock" ]] || fail 'Expected the local Docker Desktop socket.'
lock="/tmp/cycling-$project.lock"
mkdir -m 700 "$lock" || fail 'Another operation owns the project lock (or the lock needs owner inspection).'
trap 'rmdir "$lock"' EXIT

DB2_ROOT_PASSWORD_LOCAL=
DB2_PASSWORD_LOCAL=
DB2_READER_PASSWORD_LOCAL=
dc() (
  # Discard inherited Compose/Docker configuration without putting local
  # passwords in process arguments.
  for key in $(compgen -e); do
    case "$key" in PATH|HOME) ;; *) export -n "$key" ;; esac
  done
  export DB2_ROOT_PASSWORD="${DB2_ROOT_PASSWORD_LOCAL:-}" DB2_PASSWORD="${DB2_PASSWORD_LOCAL:-}"
  export DB2_READER_PASSWORD="${DB2_READER_PASSWORD_LOCAL:-}"
  docker --context desktop-linux compose --env-file /dev/null \
      --project-name "$project" --file "$root/compose/db-assurance.yml" "$@"
)

guard() {
  local ids id row service name attached network
  ids=$(docker_local ps -aq --filter "label=com.docker.compose.project=$project")
  for id in $ids; do
    row=$(docker_local inspect --format '{{index .Config.Labels "org.cycling.db-assurance"}} {{index .Config.Labels "com.docker.compose.service"}} {{.Name}}' "$id")
    case "$row" in
      "db2 source /${project}-source-1"|"db2 restore /${project}-restore-1") ;;
      *) fail 'Foreign container in project.' ;;
    esac
  done
  for service in source restore; do
    name="$project-$service-1"
    attached=$(docker_local ps -aq --filter "name=^/${name}$")
    if [[ -n $attached ]] && ! grep -Fxq "$attached" <<< "$ids"; then
      fail "Foreign container using reserved name $name."
    fi
    name="${project}_${service}-data"
    if docker_local volume ls --format '{{.Name}}' | grep -Fx "$name" >/dev/null; then
      row=$(docker_local volume inspect --format '{{index .Labels "org.cycling.db-assurance"}} {{index .Labels "com.docker.compose.project"}} {{index .Labels "com.docker.compose.volume"}} {{.Driver}} {{len .Options}}' "$name")
      [[ $row == "db2 $project $service-data local 0" ]] || fail "Foreign or non-disposable volume $name."
      attached=$(docker_local ps -aq --filter "volume=$name")
      for id in $attached; do
        grep -Fxq "$id" <<< "$ids" || fail "Foreign container attached to $name."
        row=$(docker_local inspect --format '{{index .Config.Labels "com.docker.compose.service"}}' "$id")
        [[ $row == "$service" ]] || fail 'Cross-attached source/restore volume.'
      done
    fi
  done
  network="${project}_isolated"
  if docker_local network ls --format '{{.Name}}' | grep -Fx "$network" >/dev/null; then
    row=$(docker_local network inspect --format '{{index .Labels "org.cycling.db-assurance"}} {{index .Labels "com.docker.compose.project"}} {{index .Labels "com.docker.compose.network"}} {{.Internal}}' "$network")
    [[ $row == "db2 $project isolated true" ]] || fail 'Foreign or non-internal network.'
    attached=$(docker_local ps -aq --filter "network=$network")
    for id in $attached; do
      grep -Fxq "$id" <<< "$ids" || fail 'Foreign container attached to project network.'
    done
  fi
}

query() {
  dc exec -T "$1" sh -c '
    export MYSQL_PWD="$MARIADB_PASSWORD"
    exec mariadb --user=cycling --default-character-set=utf8mb4 --batch --skip-column-names --execute "$1"
  ' query "$2"
}

verify() {
  local service id row image settings expected schemas grants
  for service in source restore; do
    id=$(dc ps -q "$service")
    [[ -n $id ]] || fail "$service is not running."
    row=$(docker_local inspect --format '{{.State.Health.Status}} {{len .HostConfig.PortBindings}} {{len .NetworkSettings.Networks}} {{with index .NetworkSettings.Networks "'"$project"'_isolated"}}{{.NetworkID}}{{end}} {{range .Mounts}}{{if eq .Destination "/var/lib/mysql"}}{{.Type}}:{{.Name}}{{end}}{{end}}' "$id")
    [[ $row =~ ^healthy\ 0\ 1\ [0-9a-f]+\ volume:${project}_${service}-data$ ]] || fail "$service health or isolation mismatch."
    image=$(docker_local inspect --format '{{.Image}}' "$id")
    row=$(docker_local image inspect --format '{{.Os}}/{{.Architecture}}' "$image")
    [[ $row == linux/arm64 ]] || fail "$service image is not Linux ARM64."
    docker_local image inspect --format "$service image={{.Id}} digests={{json .RepoDigests}}" "$image"
    settings=$(query "$service" "SELECT CONCAT_WS('|',VERSION(),@@version_compile_machine,@@system_time_zone,@@global.time_zone,@@character_set_server,@@collation_server,@@global.sql_mode,@@global.event_scheduler,CURRENT_USER(),COALESCE(CURRENT_ROLE(),'NONE'),@@session.time_zone,@@character_set_client,@@character_set_connection,@@character_set_results,@@collation_connection)")
    expected='11.8.8-MariaDB-ubu2404|aarch64|UTC|SYSTEM|utf8mb4|utf8mb4_uca1400_ai_ci|STRICT_TRANS_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION|OFF|cycling@%|NONE|SYSTEM|utf8mb4|utf8mb4|utf8mb4|utf8mb4_uca1400_ai_ci'
    printf '%s settings: %s\n' "$service" "$settings"
    [[ $settings == "$expected" ]] || fail "$service settings differ from the DB.2 contract."
    schemas=$(query "$service" "SELECT CONCAT_WS('|',SCHEMA_NAME,DEFAULT_CHARACTER_SET_NAME,DEFAULT_COLLATION_NAME) FROM information_schema.SCHEMATA WHERE LEFT(SCHEMA_NAME,17)='cycling_platform_' ORDER BY SCHEMA_NAME")
    expected=$(printf 'cycling_platform_%s|utf8mb4|utf8mb4_general_ci\n' admin gold raw reference silver stage)
    [[ $schemas == "$expected" ]] || fail "$service database defaults differ."
    printf '%s database defaults:\n%s\n' "$service" "$schemas"
    grants=$(query "$service" "SELECT COUNT(*) FROM information_schema.USER_PRIVILEGES WHERE GRANTEE=CONCAT(QUOTE('cycling'),'@',QUOTE('%')) AND (PRIVILEGE_TYPE<>'USAGE' OR IS_GRANTABLE<>'NO')")
    [[ $grants == 0 ]] || fail "$service has unexpected global privileges."
    grants=$(query "$service" "SHOW GRANTS FOR CURRENT_USER" | awk '
      /^GRANT ALL PRIVILEGES ON `cycling_platform_(admin|gold|raw|reference|silver|stage)`\.\* TO / && !/WITH GRANT OPTION/ {
        split($0, parts, "`"); seen[parts[2]]=1
      }
      /^GRANT / && !/^GRANT USAGE ON \*\.\* TO / && !/^GRANT ALL PRIVILEGES ON `cycling_platform_(admin|gold|raw|reference|silver|stage)`\.\* TO / {bad=1}
      END { for (i in seen) n++; if (bad || n != 6) exit 1; print n }
    ')
    [[ $grants == 6 ]] || fail "$service lacks the expected six grants."
    # SELECT probes only; positive query immediately afterwards checks connectivity.
    if row=$(query "$service" "SELECT User FROM mysql.user LIMIT 0" 2>&1); then
      fail "$service operational account can read administrative account metadata."
    fi
    [[ $row =~ ERROR\ (1044|1142)\  ]] || fail "$service did not report the expected privilege denial."
    [[ $(query "$service" "SELECT 1") == 1 ]] || fail "$service operational reconnect failed."
    printf '%s: six schema grants, no global administration grant, system account table access denied\n' "$service"
  done
}

guard
case $action in
  up)
    if [[ -n $(docker_local ps -aq --filter "label=com.docker.compose.project=$project") ||
          -n $(docker_local volume ls -q --filter "label=com.docker.compose.project=$project") ]]; then
      fail 'Project already has containers or volumes; verify or tear it down explicitly.'
    fi
    DB2_ROOT_PASSWORD_LOCAL=$(openssl rand -hex 32)
    DB2_PASSWORD_LOCAL=$(openssl rand -hex 32)
    DB2_READER_PASSWORD_LOCAL=$(openssl rand -hex 32)
    dc up --no-build --wait --wait-timeout 180
    guard
    verify
    ;;
  verify) verify ;;
  down)
    # Compose only names the two preflight-checked volumes and internal network.
    dc down --volumes
    ;;
esac
