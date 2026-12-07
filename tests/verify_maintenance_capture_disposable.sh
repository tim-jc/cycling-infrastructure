#!/usr/bin/env bash
# Creates only a fresh DB.2 M1 project. No production configuration discovery.
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")/.." && pwd -P)
[[ $# == 2 && $1 =~ ^db2-m1[a-z0-9]{1,18}$ ]] || { echo 'Usage: verify_maintenance_capture_disposable.sh db2-m1RUN NEW_PRIVATE_OUTPUT' >&2; exit 64; }
project=$1
[[ ! -e $2 && ! -L $2 ]] || { echo 'Output already exists' >&2; exit 64; }
mkdir -m 700 "$2"
out=$(cd "$2" && pwd -P)
export M1_TEST_PROJECT=$project M1_TEST_OUTPUT=$out
# No inherited Docker/Compose configuration or production environment files.
env -i PATH="$PATH" HOME="$HOME" bash "$root/scripts/db-assurance.sh" up "$project" >"$out/environment.log" 2>&1
trap 'printf "Inspect retained M1 evidence at %s; resolve owned work before scoped DB.2 teardown of %s.\n" "$out" "$project" >&2' EXIT
PYTHONDONTWRITEBYTECODE=1 python3 "$root/tests/test_maintenance_capture.py" >"$out/tests.log" 2>&1
env -i PATH="$PATH" HOME="$HOME" bash "$root/scripts/db-assurance.sh" verify "$project" >"$out/final-environment.log" 2>&1
env -i PATH="$PATH" HOME="$HOME" bash "$root/scripts/db-assurance.sh" down "$project" >"$out/teardown.log" 2>&1
trap - EXIT
printf 'M1_DISPOSABLE_CAPTURE_QUALIFIED evidence=%s\n' "$out"
