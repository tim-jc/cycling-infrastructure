#!/bin/bash
set -euo pipefail
umask 077
[[ $# == 2 && $1 =~ ^db2-m1l2[a-z0-9]{1,12}$ && ! -e $2 && ! -L $2 ]] || exit 64
root=$(cd "$(dirname "$0")/.." && pwd -P)
mkdir -m 700 "$2"; out=$(cd "$2" && pwd -P); project=$1
export M1_TEST_PROJECT=$project M1_TEST_OUTPUT=$out PYTHONDONTWRITEBYTECODE=1
trap 'echo "Qualification stopped; retain evidence and scoped resources: $out $project" >&2' EXIT
env -i PATH="$PATH" HOME="$HOME" bash "$root/scripts/db-assurance.sh" up "$project" >"$out/environment.log" 2>&1
python3 "$root/tests/test_local_recovery_capture.py" >"$out/tests.log" 2>&1
env -i PATH="$PATH" HOME="$HOME" bash "$root/scripts/db-assurance.sh" verify "$project" >"$out/final-environment.log" 2>&1
env -i PATH="$PATH" HOME="$HOME" bash "$root/scripts/db-assurance.sh" down "$project" >"$out/teardown.log" 2>&1
trap - EXIT
echo "L2_DISPOSABLE_QUALIFIED evidence=$out"
