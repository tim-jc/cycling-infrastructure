#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMPOSE_WRAPPER="${COMPOSE_WRAPPER:-$SCRIPT_DIR/compose.sh}"
PREFLIGHT_SCRIPT="${PREFLIGHT_SCRIPT:-$SCRIPT_DIR/preflight.sh}"
READER_SCRIPT="${READER_SCRIPT:-$SCRIPT_DIR/reconcile_grafana_reader.sh}"
DOCKER_BIN="${DOCKER_BIN:-docker}"
CURL_BIN="${CURL_BIN:-curl}"
ENV_FILE="${ENV_FILE:-$SCRIPT_DIR/../compose/.env}"

read_env_value() {
  awk -F= -v key="$1" '
    $1 == key {
      value = substr($0, index($0, "=") + 1)
      sub(/^[[:space:]]+/, "", value)
      sub(/[[:space:]]+$/, "", value)
      if ((substr(value,1,1) == "\"" && substr(value,length(value),1) == "\"") ||
          (substr(value,1,1) == "\047" && substr(value,length(value),1) == "\047")) {
        value = substr(value, 2, length(value) - 2)
      }
      print value
      exit
    }
  ' "$ENV_FILE"
}

"$PREFLIGHT_SCRIPT"
"$COMPOSE_WRAPPER" config --quiet
# Ensure MariaDB is running before the reader gate. The reconciliation helper
# streams the checked-out grant script into the container, so a Git checkout
# cannot leave this deployment using a stale file-bind inode.
"$COMPOSE_WRAPPER" up -d --no-deps mariadb
"$READER_SCRIPT"
"$COMPOSE_WRAPPER" pull grafana

image_ref="$($COMPOSE_WRAPPER config --images | grep '^grafana/grafana:' | head -1)"
[[ "$image_ref" == "grafana/grafana:13.2.1" ]] || {
  printf '[deploy-grafana] ERROR: unexpected image reference: %s\n' "$image_ref" >&2
  exit 1
}
architecture="$($DOCKER_BIN image inspect --format '{{.Architecture}}' "$image_ref")"
[[ "$architecture" == "arm64" ]] || {
  printf '[deploy-grafana] ERROR: image architecture is %s, expected arm64.\n' "$architecture" >&2
  exit 1
}

"$COMPOSE_WRAPPER" up -d grafana
container_id="$($COMPOSE_WRAPPER ps -q grafana)"
[[ -n "$container_id" ]] || {
  printf '[deploy-grafana] ERROR: Compose did not return a Grafana container ID.\n' >&2
  exit 1
}
for _ in {1..30}; do
  running="$($DOCKER_BIN inspect --format '{{.State.Running}}' "$container_id")"
  health="$($DOCKER_BIN inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$container_id")"
  [[ "$running" == "true" && "$health" == "healthy" ]] && break
  [[ "$health" == "unhealthy" || "$health" == "exited" || "$health" == "dead" ]] && break
  sleep 2
done
[[ "${running:-false}" == "true" && "${health:-unknown}" == "healthy" ]] || {
  printf '[deploy-grafana] ERROR: Grafana is not both running and healthy (running=%s, health=%s).\n' "${running:-unknown}" "${health:-unknown}" >&2
  exit 1
}

compose_project="$($DOCKER_BIN inspect --format '{{index .Config.Labels "com.docker.compose.project"}}' "$container_id")"
[[ -n "$compose_project" ]] || {
  printf '[deploy-grafana] ERROR: Grafana has no Compose project label; cannot determine its expected network.\n' >&2
  exit 1
}
expected_network="${compose_project}_default"
network_id="$($DOCKER_BIN inspect --format "{{with index .NetworkSettings.Networks \"$expected_network\"}}{{.NetworkID}}{{end}}" "$container_id")"
[[ -n "$network_id" ]] || {
  printf '[deploy-grafana] ERROR: Grafana is not attached to expected Compose network %s. Inspect the container and network; no automatic repair was attempted.\n' "$expected_network" >&2
  exit 1
}

grafana_bind_address="$(read_env_value GRAFANA_BIND_ADDRESS)"
grafana_port="$(read_env_value GRAFANA_PORT)"
[[ -n "$grafana_bind_address" && "$grafana_port" =~ ^[0-9]+$ ]] || {
  printf '[deploy-grafana] ERROR: GRAFANA_BIND_ADDRESS or GRAFANA_PORT is unavailable in %s.\n' "$ENV_FILE" >&2
  exit 1
}
grafana_health_url="http://${grafana_bind_address}:${grafana_port}/api/health"
if ! "$CURL_BIN" --fail --silent --show-error --noproxy '*' --max-time 10 "$grafana_health_url" >/dev/null; then
  printf '[deploy-grafana] ERROR: Grafana is healthy internally but its published host endpoint is unreachable: %s\n' "$grafana_health_url" >&2
  exit 1
fi
"$READER_SCRIPT" --check-only
printf '[deploy-grafana] Grafana 13.2.1 is running, healthy, attached to %s, and reachable at %s. Datasource and dashboard acceptance remain owner-verified through the authenticated LAN UI.\n' "$expected_network" "$grafana_health_url"
