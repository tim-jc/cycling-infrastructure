#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
cleanup() {
  status=$?
  rm -rf -- "$TMP"
  return "$status"
}
trap cleanup EXIT
mkdir -p "$TMP/data" "$TMP/config" "$TMP/grafana"
chmod 700 "$TMP/config"
chmod 750 "$TMP/grafana"
printf '%s\n' 'STRAVA_REFRESH_TOKEN=test-only' >"$TMP/config/runtime.Renviron"
chmod 600 "$TMP/config/runtime.Renviron"
current_owner="$(stat -c '%U:%G' "$TMP/config" 2>/dev/null || stat -f '%Su:%Sg' "$TMP/config")"
current_numeric_owner="$(stat -c '%u:%g' "$TMP/grafana" 2>/dev/null || stat -f '%u:%g' "$TMP/grafana")"

write_env() {
  cat >"$TMP/.env" <<EOF
MARIADB_USER=cycling
MARIADB_PASSWORD=$1
MARIADB_MCP_READER_USER=cycling_mcp_reader
MARIADB_MCP_READER_PASSWORD=valid-reader-test-value
MARIADB_GRAFANA_READER_USER=cycling_grafana_reader
MARIADB_GRAFANA_READER_PASSWORD=valid-grafana-reader-value
MARIADB_ROOT_PASSWORD=$2
MARIADB_PORT=3306
GRAFANA_BIND_ADDRESS=192.168.1.20
GRAFANA_PORT=3000
GRAFANA_ADMIN_USER=admin
GRAFANA_ADMIN_PASSWORD=valid-grafana-admin-value
STRAVA_CLIENT_ID=test
STRAVA_CLIENT_SECRET=test
GOOGLE_HEALTH_CLIENT_ID=test
GOOGLE_HEALTH_CLIENT_SECRET=test
NTFY_TOPIC=test
EOF
  chmod 600 "$TMP/.env"
}
run_preflight() {
  local expected_owner="${1:-$current_owner}"
  ENV_FILE="$TMP/.env" MARIADB_DATA_DIR="$TMP/data" \
    GRAFANA_DATA_DIR="$TMP/grafana" EXPECTED_GRAFANA_OWNER="$current_numeric_owner" \
    RUNTIME_RENVIRON="$TMP/config/runtime.Renviron" \
    EXPECTED_RUNTIME_OWNER="$expected_owner" \
    "$ROOT/scripts/preflight.sh"
}

write_env replace-me valid-root-test-value
if run_preflight >"$TMP/out" 2>&1; then
  echo 'expected placeholder application password rejection' >&2; exit 1
fi
grep -q 'known unsafe placeholder' "$TMP/out"
write_env valid-app-test-value password
if run_preflight >"$TMP/out" 2>&1; then
  echo 'expected placeholder root password rejection' >&2; exit 1
fi

write_env valid-app-test-value valid-root-test-value
sed -i.bak 's/MARIADB_MCP_READER_PASSWORD=.*/MARIADB_MCP_READER_PASSWORD=replace-me/' "$TMP/.env"
rm "$TMP/.env.bak"
if run_preflight >"$TMP/out" 2>&1; then
  echo 'expected placeholder cycling-mcp reader password rejection' >&2; exit 1
fi
grep -q 'MARIADB_MCP_READER_PASSWORD uses a known unsafe placeholder' "$TMP/out"

write_env valid-app-test-value valid-root-test-value
sed -i.bak 's/MARIADB_GRAFANA_READER_PASSWORD=.*/MARIADB_GRAFANA_READER_PASSWORD=bad$value/' "$TMP/.env"
rm "$TMP/.env.bak"
if run_preflight >"$TMP/out" 2>&1; then
  echo 'expected Grafana interpolation-unsafe password rejection' >&2; exit 1
fi
grep -Fq 'must not contain $' "$TMP/out"

write_env valid-app-test-value valid-root-test-value
sed -i.bak 's/MARIADB_MCP_READER_USER=.*/MARIADB_MCP_READER_USER=cycling/' "$TMP/.env"
rm "$TMP/.env.bak"
if run_preflight >"$TMP/out" 2>&1; then
  echo 'expected shared platform/cycling-mcp account rejection' >&2; exit 1
fi
grep -q 'must be distinct' "$TMP/out"

write_env valid-app-test-value valid-root-test-value
if run_preflight definitely-not-the-owner:invalid >"$TMP/out" 2>&1; then
  echo 'expected runtime credential ownership rejection' >&2; exit 1
fi
grep -q 'must be owned by' "$TMP/out"
env_before="$(cksum "$TMP/.env")"
runtime_before="$(cksum "$TMP/config/runtime.Renviron")"
run_preflight >"$TMP/out"
[[ "$(cksum "$TMP/.env")" == "$env_before" ]]
[[ "$(cksum "$TMP/config/runtime.Renviron")" == "$runtime_before" ]]
grep -q 'appears new' "$TMP/out"
mkdir -p "$TMP/data/mysql"
run_preflight >"$TMP/out"
grep -q 'already initialized' "$TMP/out"

# Exercise the guard with a mock official entrypoint; never start MariaDB here.
cat >"$TMP/mock-docker-entrypoint.sh" <<'MOCK'
#!/bin/sh
: >"$CYCLING_MARIADB_ARGV_FILE"
for argument in "$@"; do
  printf '%s\n' "$argument" >>"$CYCLING_MARIADB_ARGV_FILE"
done
MOCK
chmod 700 "$TMP/mock-docker-entrypoint.sh"

run_guard() {
  local data_directory="$1"
  shift
  CYCLING_MARIADB_DATA_DIR="$data_directory" \
    CYCLING_MARIADB_OFFICIAL_ENTRYPOINT="$TMP/mock-docker-entrypoint.sh" \
    CYCLING_MARIADB_ARGV_FILE="$TMP/argv" \
    MARIADB_PASSWORD=valid-app-test-value \
    MARIADB_USER=cycling \
    MARIADB_MCP_READER_USER=cycling_mcp_reader \
    MARIADB_MCP_READER_PASSWORD=valid-reader-test-value \
    MARIADB_ROOT_PASSWORD=valid-root-test-value \
    "$ROOT/compose/mariadb/guarded-entrypoint.sh" "$@"
}

# No arguments default to the image's intended mariadbd command.
mkdir -p "$TMP/new-data"
run_guard "$TMP/new-data" >"$TMP/out" 2>&1
[[ "$(cat "$TMP/argv")" == "mariadbd" ]]
grep -q 'passed credential safety checks' "$TMP/out"

# Explicit arguments are forwarded exactly and are not replaced by the fallback.
run_guard "$TMP/new-data" mariadbd --verbose "two words" >"$TMP/out" 2>&1
printf '%s\n' mariadbd --verbose 'two words' >"$TMP/expected-argv"
cmp -s "$TMP/expected-argv" "$TMP/argv"

# Unsafe new-directory credentials fail before invoking the official entrypoint.
rm -f "$TMP/argv"
if CYCLING_MARIADB_DATA_DIR="$TMP/new-data" \
  CYCLING_MARIADB_OFFICIAL_ENTRYPOINT="$TMP/mock-docker-entrypoint.sh" \
  CYCLING_MARIADB_ARGV_FILE="$TMP/argv" \
  MARIADB_PASSWORD=replace-me MARIADB_ROOT_PASSWORD=valid-root \
  MARIADB_USER=cycling MARIADB_MCP_READER_USER=cycling_mcp_reader \
  MARIADB_MCP_READER_PASSWORD=valid-reader-test-value \
  "$ROOT/compose/mariadb/guarded-entrypoint.sh" >"$TMP/out" 2>&1; then
  echo 'expected guarded entrypoint rejection' >&2; exit 1
fi
grep -q 'refusing first initialization' "$TMP/out"
[[ ! -e "$TMP/argv" ]]

# Existing data emits the initialization-variable warning and still starts MariaDB.
mkdir -p "$TMP/existing-data/mysql"
run_guard "$TMP/existing-data" >"$TMP/out" 2>&1
[[ "$(cat "$TMP/argv")" == "mariadbd" ]]
grep -q 'Existing data directory detected' "$TMP/out"

CYCLING_PLATFORM_EXECUTION_HOST="$(hostname -s)"
CYCLING_RUNTIME_UID="$(id -u)"
CYCLING_RUNTIME_GID="$(id -g)"
CYCLING_PLATFORM_RUNTIME_UID="$CYCLING_RUNTIME_UID"
CYCLING_PLATFORM_RUNTIME_GID="$CYCLING_RUNTIME_GID"
export CYCLING_PLATFORM_EXECUTION_HOST CYCLING_RUNTIME_UID CYCLING_RUNTIME_GID CYCLING_PLATFORM_RUNTIME_UID CYCLING_PLATFORM_RUNTIME_GID
printf '%s\n' 'MARIADB_NAME=cycling_platform_gold' 'MARIADB_USER=analytics' \
  'MARIADB_PASSWORD=test' 'CARTO_BASEMAP_API_KEY=test' >"$TMP/analytics.env"
CYCLING_ANALYTICS_ENV_FILE="$TMP/analytics.env" docker compose \
  --env-file "$ROOT/compose/.env.example" \
  -f "$ROOT/compose/docker-compose.yml" config >"$TMP/compose-rendered.yml"
grep -A2 '^    entrypoint:' "$TMP/compose-rendered.yml" | grep -q 'cycling-guarded-entrypoint.sh'
grep -A2 '^    command:' "$TMP/compose-rendered.yml" | grep -q 'mariadbd'
grep -q 'source: /srv/cycling/config/platform$' "$TMP/compose-rendered.yml"
grep -q 'target: /run/cycling-platform$' "$TMP/compose-rendered.yml"
grep -Eq "user: ['\"]?${CYCLING_PLATFORM_RUNTIME_UID}:${CYCLING_PLATFORM_RUNTIME_GID}['\"]?$" "$TMP/compose-rendered.yml"
if grep -q 'source: /srv/cycling/config/platform/runtime.Renviron$' "$TMP/compose-rendered.yml"; then
  echo 'runtime credential file must not be mounted as a bind-mount target' >&2
  exit 1
fi

# Prove the dedicated filesystem supports the sibling-file atomic replace.
printf '%s\n' 'STRAVA_REFRESH_TOKEN=before-rename' >"$TMP/config/runtime.Renviron"
chmod 600 "$TMP/config/runtime.Renviron"
printf '%s\n' 'STRAVA_REFRESH_TOKEN=host-after-rename' >"$TMP/config/.runtime-renviron-host-test"
chmod 600 "$TMP/config/.runtime-renviron-host-test"
mv "$TMP/config/.runtime-renviron-host-test" "$TMP/config/runtime.Renviron"
grep -q '^STRAVA_REFRESH_TOKEN=host-after-rename$' "$TMP/config/runtime.Renviron"

# With a Docker daemon, prove the same operation through the rendered mount boundary.
if docker info >/dev/null 2>&1; then
  docker run --rm --entrypoint sh \
    --user "$CYCLING_PLATFORM_RUNTIME_UID:$CYCLING_PLATFORM_RUNTIME_GID" \
    --volume "$TMP/config:/run/cycling-platform:rw" \
    mariadb:11 -c '
      set -eu
      target=/run/cycling-platform/runtime.Renviron
      temporary=/run/cycling-platform/.runtime-renviron-test
      test -r "$target"
      test -w "$target"
      printf "%s\n" "STRAVA_REFRESH_TOKEN=container-after-rename" >"$temporary"
      chmod 600 "$temporary"
      mv "$temporary" "$target"
      test -r "$target"
      test -w "$target"
    '
  grep -q '^STRAVA_REFRESH_TOKEN=container-after-rename$' "$TMP/config/runtime.Renviron"
  [[ "$(stat -c '%u:%g' "$TMP/config/runtime.Renviron" 2>/dev/null || stat -f '%u:%g' "$TMP/config/runtime.Renviron")" == "$CYCLING_PLATFORM_RUNTIME_UID:$CYCLING_PLATFORM_RUNTIME_GID" ]]
else
  printf '%s\n' 'container atomic-rename test: skipped (Docker daemon unavailable)'
fi
[[ "$(stat -c '%a' "$TMP/config/runtime.Renviron" 2>/dev/null || stat -f '%Lp' "$TMP/config/runtime.Renviron")" == "600" ]]

# Preflight rejects unrelated entries because the whole directory is exposed.
printf '%s\n' unrelated >"$TMP/config/unrelated-file"
if run_preflight >"$TMP/out" 2>&1; then
  echo 'expected dedicated platform configuration directory rejection' >&2
  exit 1
fi
grep -q 'must be dedicated to runtime.Renviron' "$TMP/out"
rm -f "$TMP/config/unrelated-file"

# Static contracts that are intentionally host-specific and unsafe to execute here.
grep -q 'install.*0600' "$ROOT/bootstrap/40-create-directories.sh"
# Literal bootstrap source contract; expansion is intentionally disabled.
# shellcheck disable=SC2016
grep -Fq 'if [[ ! -e "$runtime_renviron" ]]' "$ROOT/bootstrap/40-create-directories.sh"
grep -q 'chmod 0700' "$ROOT/bootstrap/40-create-directories.sh"
grep -q 'runtime.Renviron' "$ROOT/bootstrap/40-create-directories.sh"
grep -q 'runtime_owner.*EXPECTED_RUNTIME_OWNER' "$ROOT/scripts/preflight.sh"
[[ "$(stat -c '%a' "$TMP/config" 2>/dev/null || stat -f '%Lp' "$TMP/config")" == "700" ]]
grep -q 'EXPECTED_TARGET_HOST' "$ROOT/scripts/restore_platform_database.sh"
# shellcheck disable=SC2016
grep -q 'source "$SCRIPT_DIR/compose_contract.sh"' "$ROOT/scripts/compose.sh"
grep -q 'compose_contract_init' "$ROOT/scripts/compose.sh"
grep -q 'compose_contract_init' "$ROOT/scripts/restore_platform_database.sh"
# Deployment image identity must not depend on an existing service container.
grep -q '^REF="origin/main"$' "$ROOT/scripts/deploy_platform.sh"
"$ROOT/scripts/deploy_platform.sh" --help | grep -q 'deploys origin/main'
grep -q 'config --images' "$ROOT/scripts/deploy_platform.sh"
# Literal command-variable source contract.
# shellcheck disable=SC2016
grep -q '"$DOCKER_BIN" image inspect' "$ROOT/scripts/deploy_platform.sh"
if grep -q 'compose.sh" images -q' "$ROOT/scripts/deploy_platform.sh"; then
  echo 'deployment image identity must not use compose images -q' >&2
  exit 1
fi
# Literal source contract; the dollar sign must not expand here.
# shellcheck disable=SC2016
if grep -R -Eq 'install_cron\.sh' "$ROOT/scripts/bootstrap.sh" "$ROOT/bootstrap"; then
  echo 'bootstrap must not install production cron' >&2
  exit 1
fi
grep -q 'recovery-rehearsal-template.md' "$ROOT/docs/bootstrap-runbook.md"
grep -q 'Rscript bootstrap_platform.R' "$ROOT/docs/bootstrap-runbook.md"
grep -q 'run_daily_platform.sh' "$ROOT/docs/bootstrap-runbook.md"
# Literal deployment source contracts.
# shellcheck disable=SC2016
grep -q '"$COMPOSE_WRAPPER" run --rm cycling-platform Rscript bootstrap_platform.R' \
  "$ROOT/scripts/deploy_platform.sh"
# shellcheck disable=SC2016
grep -q '"$COMPOSE_WRAPPER" run --rm cycling-platform Rscript run_platform_validation.R --publication' \
  "$ROOT/scripts/deploy_platform.sh"

# Canonical cron installation preserves unrelated entries and is idempotent.
mkdir -p "$TMP/cron-bin"
cron_state="$TMP/crontab-state"
cron_installs="$TMP/crontab-installs"
export cron_state cron_installs
cat >"$TMP/cron-bin/crontab" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == -l ]]; then
  [[ -f "$cron_state" ]] || exit 1
  cat "$cron_state"
  exit 0
fi
cp "$1" "$cron_state"
printf 'installed\n' >>"$cron_installs"
MOCK
chmod 0700 "$TMP/cron-bin/crontab"
export COMPOSE_PROJECT_NAME=fixture
mkdir -p "$TMP/config/d7/routine"
printf '{"image_id":"sha256:%s"}\n' "$(printf 'a%.0s' {1..64})" >"$TMP/config/d7/routine/authority.json"
touch "$TMP/config/d7/analytics-compose-no-deps.sh"
chmod 700 "$TMP/config/d7/analytics-compose-no-deps.sh"
sed "s|/srv/cycling/config/d7|$TMP/config/d7|g; s|^SCRIPT_DIR=.*|SCRIPT_DIR=$ROOT/scripts|; s|^  repository_root=.*|  repository_root=$ROOT|" \
  "$ROOT/scripts/install_cron.sh" >"$TMP/installer.sh"
chmod 700 "$TMP/installer.sh"
cron_install() {
  CRON_EXPECTED_USER="$(id -un)" CRON_PRODUCTION_ROOT="$ROOT" \
    CRONTAB_BIN="$TMP/cron-bin/crontab" "$TMP/installer.sh" "$@"
}
printf '%s\n' '15 1 * * * /usr/local/bin/unrelated' >"$cron_state"
cron_install >/dev/null
grep -Fxq '15 1 * * * /usr/local/bin/unrelated' "$cron_state"
grep -Fxq "0 2,20 * * * COMPOSE_PROJECT_NAME=fixture COMPOSE_WRAPPER=/srv/cycling/config/d7/analytics-compose-no-deps.sh /bin/bash $ROOT/scripts/run_daily_platform.sh >> /srv/cycling/logs/platform/d7-scheduled.log 2>&1" "$cron_state"
! grep -Eq 'run_d7_routine|run_analytics_refresh|run_platform_validation' "$cron_state"
[[ "$(grep -Fxc '# >>> CYCLING_PLATFORM_START >>>' "$cron_state")" == 1 ]]
cron_install >/dev/null
[[ "$(wc -l <"$cron_installs" | tr -d ' ')" == 1 ]]
printf '%s\n' "0 2,20 * * * $ROOT/scripts/run_daily_platform.sh" >>"$cron_state"
cp "$cron_state" "$TMP/duplicate-before"
if cron_install >/dev/null 2>&1; then exit 1; fi
cmp "$TMP/duplicate-before" "$cron_state"
old_sha="$(printf 'b%.0s' {1..64})"
old_image="sha256:$(printf 'c%.0s' {1..64})"
printf '0 2,20 * * * COMPOSE_PROJECT_NAME=fixture COMPOSE_WRAPPER=%s/analytics-compose-no-deps.sh %s/scripts/run_d7_routine.sh %s %s >> /srv/cycling/logs/platform/d7-scheduled.log 2>&1\n' \
  "$TMP/config/d7" "$ROOT" "$old_sha" "$old_image" >"$cron_state"
cron_install --replace-pinned "$old_sha" "$old_image"
test "$(grep -c run_daily_platform.sh "$cron_state")" = 1
! grep -Fq run_d7_routine.sh "$cron_state"
! grep -Fq "$old_sha" "$cron_state"

# Malformed managed blocks fail closed without replacing the crontab.
printf '%s\n' '# >>> CYCLING_PLATFORM_START >>>' '0 0 * * * broken' >"$cron_state"
cp "$cron_state" "$TMP/malformed-before"
if cron_install >/dev/null 2>&1; then
  echo 'malformed managed cron block was accepted' >&2
  exit 1
fi
cmp -s "$cron_state" "$TMP/malformed-before"
if find "$ROOT" -type f \( -name '*.timer' -o -name '*.service' \) | grep -q .; then
  echo 'systemd application scheduling must not be introduced' >&2
  exit 1
fi
printf '%s\n' 'infrastructure hardening tests: passed'
