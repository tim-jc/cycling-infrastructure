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
mkdir -p "$TMP/infra/.git" "$TMP/platform/.git" "$TMP/bin" "$TMP/locks"
CALLS="$TMP/calls"
export CALLS FAIL_STAGE="" MOCK_ORIGIN="https://github.com/tim-jc/cycling-platform"

cat >"$TMP/bin/mock-git" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf 'git %s\n' "$*" >>"$CALLS"
[[ "$1" == "-C" ]] || exit 2
repo="$2"
shift 2
case "$1 $2" in
  'status --porcelain')
    [[ "${FAIL_STAGE:-}" == "dirty-infra" && "$repo" == *infra ]] && printf ' M file\n'
    [[ "${FAIL_STAGE:-}" == "dirty-platform" && "$repo" == *platform ]] && printf ' M file\n'
    ;;
  'remote get-url') printf '%s\n' "$MOCK_ORIGIN" ;;
  'fetch --prune') [[ "${FAIL_STAGE:-}" != "revision" ]] ;;
  'rev-parse HEAD')
    if [[ "$repo" == *infra ]]; then printf '%s\n' infra-commit-sha; else printf '%s\n' "${TEST_REV:-platform-commit-sha}"; fi
    ;;
  'rev-parse --verify') printf '%s\n' "${TEST_REV:-platform-commit-sha}" ;;
  'diff --quiet') [[ "${FAIL_STAGE:-}" != schema ]] ;;
  'checkout --detach') : ;;
  *) printf 'unexpected git call: %s\n' "$*" >&2; exit 2 ;;
esac
MOCK

cat >"$TMP/bin/mock-docker" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf 'docker %s\n' "$*" >>"$CALLS"
case "$1 ${2:-}" in
  'ps --format') : ;;
  'exec mariadb-container-id') echo 123 ;;
  'info ') [[ "${FAIL_STAGE:-}" != "docker" ]] ;;
  'image inspect')
    if [[ "$*" == *Architecture* ]]; then printf '%s linux/arm64\n' "${!#}"
    else printf '%s\n' "${TEST_IMAGE:-sha256:image-id}"; fi ;;
  'inspect --format')
    if [[ "$*" == *'{{.Id}} {{.Image}}'* ]]; then echo 'db-id db-image'; exit 0; fi
    if [[ "${FAIL_STAGE:-}" == "mariadb-health" ]]; then printf '%s\n' unhealthy; else printf '%s\n' healthy; fi
    ;;
  *) printf 'unexpected docker call: %s\n' "$*" >&2; exit 2 ;;
esac
MOCK

cat >"$TMP/bin/mock-preflight" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' preflight >>"$CALLS"
[[ "${FAIL_STAGE:-}" != "preflight" ]]
MOCK

cat >"$TMP/bin/mock-reference-readiness" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "reference-readiness $*" >>"$CALLS"
[[ "${FAIL_STAGE:-}" != "reference-readiness" ]]
MOCK

cat >"$TMP/bin/mock-compose" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf 'compose %s\n' "$*" >>"$CALLS"
case "$1" in
  build) [[ "${FAIL_STAGE:-}" != "build" ]] ;;
  config)
    if [[ "$2" == "--images" ]]; then
      printf '%s\n' cycling-platform:dev
    else
      [[ "${FAIL_STAGE:-}" != "compose-config" ]]
    fi
    ;;
  ps)
    if [[ "$*" == *'mariadb'* ]]; then
      printf '%s\n' mariadb-container-id
    elif [[ "${FAIL_STAGE:-}" == "platform-running" ]]; then
      printf '%s\n' platform-container-id
    fi
    ;;
  -f)
    [[ "$*" == *'--no-deps --pull never'* ]] || exit 2
    case "$*" in
      *database-plan*) echo '{"outcome":"DATABASE_RELEASE_PLANNED","pending":[{"migration_version":"036"}]}' ;;
      *database-apply*) touch "$TEST_ROOT/mutated"; echo '{"outcome":"DATABASE_RELEASE_APPLIED","migrations":["036"]}' ;;
      *database-baseline*) [[ "$FAIL_STAGE" != baseline ]] || exit 1; printf '{"outcome":"AFFECTED_BASELINE_VERIFIED","ledger":"036"}' ;;
      *prepare-release*) cat "$TEST_ROOT/candidate.json" ;;
      *'--vanilla -e'*)
        [[ "$*" == *'history_fixture_hash("scripts/operations/run_strava_routine.R")'* ]] || exit 2
        [[ "$D7_PLATFORM_IMAGE" == "$PINNED_IMAGE" && "$FAIL_STAGE" != old-admission ]] || exit 1
        printf '{"outcome":"ROUTINE_RELEASE_ADMITTED","authority_sha256":"%s"}\n' "${!#}" ;;
      *admit-only*)
        [[ "$FAIL_STAGE" != admission ]] || exit 1
        if [[ "$*" != *'/routine:ro'* && "$D7_PLATFORM_IMAGE" != "$TEST_IMAGE" ]]; then exit 2; fi
        jq -c --arg sha "${@: -2:1}" '{outcome:"ROUTINE_RELEASE_ADMITTED",authority_sha256:$sha,revision,image_id,baseline_sha256}' "$TEST_ROOT/candidate.json" ;;
      *) exit 2 ;;
    esac ;;
  run)
    if [[ "$*" == *'bootstrap_platform.R'* ]]; then
      [[ "${FAIL_STAGE:-}" != "bootstrap" ]]
    elif [[ "$*" == *'scripts/reference/publish_reference_data.R'* ]]; then
      [[ "${FAIL_STAGE:-}" != "reference-publication" ]]
    elif [[ "$*" == *'run_platform_validation.R --publication'* ]]; then
      [[ "${FAIL_STAGE:-}" != "validation" ]]
    else
      printf 'unexpected compose run: %s\n' "$*" >&2
      exit 2
    fi
    ;;
  *) printf 'unexpected compose call: %s\n' "$*" >&2; exit 2 ;;
esac
MOCK
chmod 700 "$TMP/bin/"*

run_deploy() {
  : >"$CALLS"
  rm -rf "$TMP/deploy.lock"
  INFRASTRUCTURE_DIR="$TMP/infra" \
  PLATFORM_DIR="$TMP/platform" \
  COMPOSE_WRAPPER="$TMP/bin/mock-compose" \
  PREFLIGHT_SCRIPT="$TMP/bin/mock-preflight" \
  REFERENCE_READINESS_SCRIPT="$TMP/bin/mock-reference-readiness" \
  DOCKER_BIN="$TMP/bin/mock-docker" \
  GIT_BIN="$TMP/bin/mock-git" \
  DEPLOY_LOG="$TMP/deploy.log" \
  DEPLOY_LOCK_DIR="$TMP/deploy.lock" \
  DAILY_LOCK_DIR="$TMP/daily.lock" \
  VALIDATION_LOCK_DIR="$TMP/validation.lock" \
  RESTORE_LOCK_DIR="$TMP/restore.lock" \
  "${TEST_DEPLOY:-$ROOT/scripts/deploy_platform.sh}" "$@"
}

legacy_deploy() { run_deploy --bootstrap-only; }

line_number() { grep -n "$1" "$CALLS" | head -n 1 | cut -d: -f1; }
assert_not_called() { ! grep -q "$1" "$CALLS"; }

# Successful order and evidence.
if ! legacy_deploy >"$TMP/out" 2>"$TMP/err"; then
  cat "$TMP/err" >&2
  exit 1
fi
build_line="$(line_number '^compose build cycling-platform$')"
config_line="$(line_number '^compose config --quiet$')"
bootstrap_line="$(line_number 'bootstrap_platform.R')"
publication_line="$(line_number 'scripts/reference/publish_reference_data.R')"
validation_line="$(line_number 'run_platform_validation.R --publication')"
reference_line="$(line_number '^reference-readiness --check-only$')"
(( build_line < config_line && config_line < reference_line && reference_line < bootstrap_line && bootstrap_line < publication_line && publication_line < validation_line ))
grep -q 'Infrastructure commit: infra-commit-sha' "$TMP/out"
grep -q 'Platform commit: platform-commit-sha' "$TMP/out"
grep -q 'Image ID: sha256:image-id' "$TMP/out"
grep -q 'Reference publication passed' "$TMP/out"
grep -q 'Deployment ready' "$TMP/out"
grep -q 'bootstrap_result: passed' "$TMP/deploy.log"
grep -q 'reference_publication_result: passed' "$TMP/deploy.log"
grep -q 'publication_validation_result: passed' "$TMP/deploy.log"
grep -q 'deployment_status: ready' "$TMP/deploy.log"
if grep -Eq 'run_daily|Rscript platform\.R|run_silver|run_gold|install_cron|crontab' "$CALLS"; then
  echo 'deployment invoked ingestion or scheduling' >&2
  exit 1
fi
if grep -q '^compose config$' "$CALLS"; then
  echo 'deployment printed unredacted Compose configuration' >&2
  exit 1
fi
if grep -q 'publish_planned_events.R' "$CALLS"; then
  echo 'deployment invoked an individual Reference publisher' >&2
  exit 1
fi

for accepted_origin in https://github.com/tim-jc/cycling-platform.git git@github.com:tim-jc/cycling-platform.git; do
  export MOCK_ORIGIN="$accepted_origin"
  legacy_deploy >"$TMP/out" 2>"$TMP/err"
done
for rejected_origin in https://github.com/other/cycling-platform https://github.com/tim-jc/other https://github.com/tim-jc/cycling-platform-lookalike https://example.invalid/tim-jc/cycling-platform.git; do
  export MOCK_ORIGIN="$rejected_origin"
  if legacy_deploy >"$TMP/out" 2>"$TMP/err"; then printf 'incorrect origin accepted: %s\n' "$rejected_origin" >&2; exit 1; fi
done
export EXPECTED_PLATFORM_ORIGIN=https://github.com/example/platform-fork.git MOCK_ORIGIN=https://github.com/example/platform-fork
legacy_deploy >"$TMP/out" 2>"$TMP/err"
export MOCK_ORIGIN=https://github.com/tim-jc/cycling-platform
if legacy_deploy >"$TMP/out" 2>"$TMP/err"; then echo 'explicit expected-origin override was bypassed' >&2; exit 1; fi
unset EXPECTED_PLATFORM_ORIGIN
export MOCK_ORIGIN=https://github.com/tim-jc/cycling-platform

# Every gate stops later stages and never claims readiness.
for stage in preflight docker build compose-config mariadb-health reference-readiness bootstrap reference-publication validation; do
  export FAIL_STAGE="$stage"
  if legacy_deploy >"$TMP/out" 2>"$TMP/err"; then
    printf 'expected deployment failure at %s\n' "$stage" >&2
    exit 1
  fi
  if grep -q 'Deployment ready' "$TMP/out"; then
    printf 'failed stage %s incorrectly claimed readiness\n' "$stage" >&2
    exit 1
  fi
  grep -q 'Deployment incomplete' "$TMP/err"
  case "$stage" in
    preflight|docker) assert_not_called '^compose build' ;;
    build) assert_not_called 'compose config --quiet' ;;
    compose-config) assert_not_called 'bootstrap_platform.R' ;;
    mariadb-health) assert_not_called 'bootstrap_platform.R' ;;
    reference-readiness) assert_not_called 'bootstrap_platform.R' ;;
    bootstrap) assert_not_called 'publish_reference_data.R' ;;
    reference-publication)
      assert_not_called 'run_platform_validation.R --publication'
      grep -q 'Resolve the Reference publication failure' "$TMP/err"
      ;;
    validation) grep -q 'bootstrap_platform.R' "$CALLS" ;;
  esac
done
unset FAIL_STAGE

if grep -E -q 'publish_reference_data|publish_planned_events' \
  "$ROOT/scripts/run_daily_platform.sh" \
  "$ROOT/scripts/install_cron.sh"; then
  echo 'Reference publication must not be scheduled' >&2
  exit 1
fi

# Lock contention fails before preflight/build and leaves the existing lock.
mkdir -p "$TMP/deploy.lock"
if INFRASTRUCTURE_DIR="$TMP/infra" PLATFORM_DIR="$TMP/platform" \
  COMPOSE_WRAPPER="$TMP/bin/mock-compose" PREFLIGHT_SCRIPT="$TMP/bin/mock-preflight" \
  DOCKER_BIN="$TMP/bin/mock-docker" GIT_BIN="$TMP/bin/mock-git" \
  REFERENCE_READINESS_SCRIPT="$TMP/bin/mock-reference-readiness" \
  DEPLOY_LOG="$TMP/deploy.log" DEPLOY_LOCK_DIR="$TMP/deploy.lock" \
  DAILY_LOCK_DIR="$TMP/daily.lock" VALIDATION_LOCK_DIR="$TMP/validation.lock" \
  RESTORE_LOCK_DIR="$TMP/restore.lock" \
  "$ROOT/scripts/deploy_platform.sh" >"$TMP/out" 2>"$TMP/err"; then
  echo 'expected deployment lock contention failure' >&2
  exit 1
fi
grep -q 'Another deployment appears active' "$TMP/err"
[[ -d "$TMP/deploy.lock" ]]

printf '%s\n' 'deploy platform gate tests: passed'

# Exercise the normal code-only path with a private filesystem, synthetic
# candidate and simulated owner confirmation. No real sudo or host paths.
export TEST_ROOT="$TMP" TEST_DEPLOY="$TMP/deploy.sh"
export TEST_REV="$(printf 'b%.0s' {1..40})" TEST_IMAGE="sha256:$(printf 'c%.0s' {1..64})"
export FAIL_STAGE=""
dir="$TMP/d7/routine"
mkdir -p "$dir" "$TMP/maintenance"
touch "$TMP/d7/routine.compose.yml"
printf '%s\n' baseline >"$dir/baseline.json"
cp "$dir/baseline.json" "$TMP/before-baseline"
baseline="$(shasum -a 256 "$dir/baseline.json" | cut -d' ' -f1)"
old_rev="$(printf 'a%.0s' {1..40})"
old_image="sha256:$(printf 'd%.0s' {1..64})"
printf '{"baseline_sha256":"%s","account_scope":"fixture"}' "$baseline" >"$dir/authority.json"
cp "$dir/authority.json" "$TMP/previous"
old_sha="$(shasum -a 256 "$TMP/previous" | cut -d' ' -f1)"
printf '{"baseline_sha256":"%s","account_scope":"fixture","revision":"%s","image_id":"%s"}' \
  "$baseline" "$TEST_REV" "$TEST_IMAGE" >"$TMP/candidate.json"
shasum -a 256 "$TMP/candidate.json" | cut -d' ' -f1 >"$TMP/decision"
# The portable test adapts only host paths, root ownership and Linux CLI
# spellings. The deployment control flow and atomic rename are unchanged.
sed -e "s|/srv/cycling/config/d7|$TMP/d7|g; s|/srv/cycling/maintenance|$TMP/maintenance|g" \
  -e 's|$(hostname -s)|cycling-prod|; s|$(stat -c %u "$p")|0|; s|$(stat -c %a "$p")|755|' \
  -e "s|</dev/tty|<$TMP/decision|; s|sudo mktemp|mktemp|; s|sudo install -o root -g root|install|; s|sudo mv -T|mv|" \
  -e 's|sha256sum|shasum -a 256|g' "$ROOT/scripts/deploy_platform.sh" >"$TEST_DEPLOY"
chmod 700 "$TEST_DEPLOY"
for stage in schema build admission; do
  export FAIL_STAGE="$stage"
  if run_deploy --from-pinned "$old_rev" "$old_image" "$old_sha" >"$TMP/out" 2>"$TMP/err"; then
    cat "$TMP/err" >&2
    echo "Unexpected success at $stage" >&2
    exit 1
  fi
  cmp "$dir/authority.json" "$TMP/previous"
  cmp "$dir/baseline.json" "$TMP/before-baseline"
done
export FAIL_STAGE=""
mkdir "$TMP/daily.lock"
if run_deploy --from-pinned "$old_rev" "$old_image" "$old_sha" >"$TMP/out" 2>"$TMP/err"; then exit 1; fi
rmdir "$TMP/daily.lock"
mkdir "$TMP/maintenance/hold"
if run_deploy --from-pinned "$old_rev" "$old_image" "$old_sha" >"$TMP/out" 2>"$TMP/err"; then exit 1; fi
rmdir "$TMP/maintenance/hold"
cmp "$dir/authority.json" "$TMP/previous"
run_deploy --from-pinned "$old_rev" "$old_image" "$old_sha" >"$TMP/out" 2>"$TMP/err" || { cat "$TMP/err" >&2; exit 1; }
grep -Fxq ROUTINE_RELEASE_ACTIVATED "$TMP/out"
cmp "$dir/authority.json" "$TMP/candidate.json"
cmp "$dir/baseline.json" "$TMP/before-baseline"
if grep -Eq '^compose run .*([b]ootstrap_platform|publish_reference|run_platform_validation)|install_cron|crontab' "$CALLS"; then exit 1; fi
run_deploy >"$TMP/out" 2>"$TMP/err" || { cat "$TMP/err" >&2; exit 1; }
cmp "$dir/baseline.json" "$TMP/before-baseline"
echo ROUTINE_CODE_ONLY_ACTIVATION_VERIFIED

# Use the real deployment flow, with a synthetic verified package boundary.
mkdir "$TMP/package"
printf 'fixture' >"$TMP/package/package.json"
package="$(shasum -a 256 "$TMP/package/package.json" | cut -d' ' -f1)"
printf '{"application":{"revision":"%s","image_id":"%s"},"source":{"host":"cycling-prod","synthetic":false,"container":"db-id","database_image":"db-image","database_process_epoch":"123"}}' \
  "$TEST_REV" "$TEST_IMAGE" >"$TMP/package/acquisition.json"
printf '%s\n' 'print("L2_PACKAGE_VERIFIED")' >"$TMP/local_recovery_capture.py"
cp "$dir/authority.json" "$TMP/previous"
new_baseline="$(printf '{"outcome":"AFFECTED_BASELINE_VERIFIED","ledger":"036"}' | shasum -a 256 | cut -d' ' -f1)"
jq --arg pin "$new_baseline" '.baseline_sha256=$pin' "$TMP/previous" >"$TMP/candidate.json"
shasum -a 256 "$TMP/candidate.json" | cut -d' ' -f1 >"$TMP/decision"
sed -i.bak -e "/Confirm continuous exclusion/s|<$TMP/decision|<$TMP/recovery-pin|" \
  -e 's/stat -c %Y/stat -f %m/' "$TEST_DEPLOY"
printf '%s\n' "$package" >"$TMP/recovery-pin"
database_deploy() { run_deploy --database-deployment --recovery "$TMP/package" "$package" "$@"; }
if database_deploy >"$TMP/out" 2>"$TMP/err"; then exit 1; fi
mkdir "$TMP/maintenance/hold"
printf '{"created_at_utc":"%s"}' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >"$TMP/package/state.json"
# Execute the actual adjacent recovery modules through the deployment invocation.
# The invalid synthetic package must refuse before any planning or database write.
cp "$TMP/package/package.json" "$TMP/package-before"
cp "$TMP/package/state.json" "$TMP/state-before"
for file in local_recovery_capture.py maintenance_capture.py local_recovery_source.sh maintenance_capture_source.sh local_recovery_metadata.sql; do
  cp "$ROOT/scripts/$file" "$TMP/$file"
done
printf '%s\n' '{"files":[]}' >"$TMP/package/package.json"
printf '%s\n' '{"phase":"FAILED"}' >"$TMP/package/state.json"
if database_deploy >"$TMP/out" 2>"$TMP/err"; then echo 'invalid recovery accepted' >&2; exit 1; fi
grep -Fq 'L2_REFUSED: acquisition incomplete/invalid' "$TMP/err"
assert_not_called 'database-plan'
assert_not_called 'database-apply'
[[ ! -e "$TMP/mutated" && -d "$TMP/maintenance/hold" ]]
cmp "$dir/authority.json" "$TMP/previous"
cmp "$dir/baseline.json" "$TMP/before-baseline"
echo ACTUAL_RECOVERY_VERIFIER_REFUSAL_BEFORE_DATABASE_PLAN_VERIFIED
# Remaining activation cases keep their established simulated recovery boundary.
cp "$TMP/package-before" "$TMP/package/package.json"
cp "$TMP/state-before" "$TMP/package/state.json"
printf '%s\n' 'print("L2_PACKAGE_VERIFIED")' >"$TMP/local_recovery_capture.py"
export FAIL_STAGE=baseline
if database_deploy >"$TMP/out" 2>"$TMP/err"; then exit 1; fi
[[ -f "$TMP/mutated" && -d "$TMP/maintenance/hold" ]] || { cat "$TMP/err" >&2; exit 1; }
cmp "$dir/authority.json" "$TMP/previous"
cmp "$dir/baseline.json" "$TMP/before-baseline"
export FAIL_STAGE=""
database_deploy >"$TMP/out" 2>"$TMP/err" || { cat "$TMP/err" >&2; exit 1; }
grep -Fxq DATABASE_RELEASE_ACTIVATED_HOLD_RETAINED "$TMP/out"
cmp "$dir/authority.json" "$TMP/candidate.json"
[[ "$(shasum -a 256 "$dir/baseline.json" | cut -d' ' -f1)" == "$new_baseline" && -d "$TMP/maintenance/hold" ]]
echo DATABASE_RELEASE_ACTIVATION_AND_FAILURE_HOLD_VERIFIED

# First database-changing deployment from the original pinned authority.
export PINNED_IMAGE="$old_image"
chmod u+w "$dir/baseline.json" "$dir/authority.json"
cp "$TMP/before-baseline" "$dir/baseline.json"
jq -cj 'del(.revision,.image_id)' "$TMP/previous" >"$dir/authority.json"
test "$(shasum -a 256 "$dir/authority.json" | cut -d' ' -f1)" = "$old_sha"
jq -cj --arg rev "$old_rev" --arg image "$old_image" '.application={revision:$rev,image_id:$image}' \
  "$TMP/package/acquisition.json" >"$TMP/old-acquisition.json"
mv "$TMP/old-acquisition.json" "$TMP/package/acquisition.json"
rm "$TMP/mutated"
export FAIL_STAGE=old-admission
if database_deploy --from-pinned "$old_rev" "$old_image" "$old_sha" >"$TMP/out" 2>"$TMP/err"; then exit 1; fi
[[ ! -e "$TMP/mutated" && -d "$TMP/maintenance/hold" ]]
export FAIL_STAGE=""
database_deploy --from-pinned "$old_rev" "$old_image" "$old_sha" >"$TMP/out" 2>"$TMP/err" || { cat "$TMP/err" >&2; exit 1; }
grep -Fxq DATABASE_RELEASE_ACTIVATED_HOLD_RETAINED "$TMP/out"
cmp "$dir/authority.json" "$TMP/candidate.json"
echo PINNED_DATABASE_RELEASE_ACTIVATION_VERIFIED
