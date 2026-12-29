#!/usr/bin/env bash
# Owner-operated persistent hold. This tool does not edit cron, stop
# consumers or release writers on failure. Those are explicit runbook steps.
set -euo pipefail
umask 022
[[ "$(hostname -s)" == cycling-prod && "$(id -u)" == 0 ]] || exit 64
root=/srv/cycling/maintenance
drained() {
  for lock in /tmp/cycling-platform-{daily,deployment,validation,database-restore}.lock \
    /tmp/cycling-analytics-{render,deployment}.lock; do
    [[ ! -e "$lock" && ! -L "$lock" ]] || { echo "D7_LOCK_PRESENT $lock" >&2; return 1; }
  done
  local running
  running="$(docker ps --format '{{.Names}}')" || return 1
  ! grep -Eq 'cycling-(grafana|analytics|platform)' <<<"$running"
}
case "${1:-}" in
  enter)
    [[ $# == 2 && "$2" == OWNER_AUTHORISE_D7_HOLD ]]
    install -d -m 0755 -o root -g root "$root"
    [[ ! -L "$root" && ! -L "$root/active.json" && ! -e "$root/active.json" ]]
    mkdir -m 0755 "$root/hold"
    echo D7_HOLD_INSTALLED_DRAIN_AND_VERIFY
    ;;
  publish)
    [[ $# == 3 && "$3" == OWNER_VERIFIED_DRAIN_AND_RECOVERY ]]
    [[ -d "$root/hold" && ! -L "$root/hold" && ! -e "$root/active.json" && ! -L "$root/active.json" ]]
    drained
    tmp="$(mktemp "$root/.active.XXXXXXXX")"
    trap 'rm -f -- "$tmp"' EXIT
    python3 -IB - "$2" "$tmp" <<'PY'
import json, sys, pathlib
p = pathlib.Path(sys.argv[1])
if not p.is_file() or p.is_symlink() or not 0 < p.stat().st_size < 1048576:
    raise SystemExit("invalid owner record")
b = p.read_bytes()
r = json.loads(b)
if (r.get("host"), r.get("state"), r.get("version")) != ("cycling-prod", "active", "cycling-d7-maintenance-v1"):
    raise SystemExit("wrong owner record")
if not all(r.get(k) is True for k in ("schedules_suspended","consumers_suspended","drained","manual_writers_excluded")):
    raise SystemExit("missing exclusion evidence")
pathlib.Path(sys.argv[2]).write_bytes(b)
PY
    chmod 0444 "$tmp"
    ln -- "$tmp" "$root/active.json"
    sha256sum "$root/active.json"
    ;;
  release|release-deployment)
    [[ $# == 3 && "$2" =~ ^[0-9a-f]{64}$ && -d "$root/hold" && ! -L "$root/hold" && ! -L "$root/active.json" ]]
    if [[ $1 == release ]]; then
      [[ "$3" == OWNER_AUTHORISE_D7_RELEASE && -f "$root/active.json" ]]
      printf '%s  %s\n' "$2" "$root/active.json" | sha256sum -c
    else
      [[ "$3" == OWNER_AUTHORISE_DEPLOYMENT_RELEASE && ! -e "$root/active.json" ]]
    fi
    drained
    # Keep the fence for every failure. Retain the original record and
    # retire the hold only after independently reviewed service release.
    python3 -IB - "$root" "$2" "$1" <<'PY'
import pathlib, subprocess, sys
root = pathlib.Path(sys.argv[1])
with subprocess.Popen(["docker","exec","-i","cycling-mariadb","sh","-ec",
    'export MYSQL_PWD="${MARIADB_PASSWORD:?}"; exec mariadb --no-defaults --protocol=socket '
    '--user="${MARIADB_USER:?}" --batch --skip-column-names --unbuffered'],
    stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True) as db:
    try:
        db.stdin.write("SELECT GET_LOCK('cycling-platform-exclusive-run',2);\n")
        db.stdin.flush()
        if db.stdout.readline().strip() != "1":
            raise SystemExit("D7_RELEASE_DATABASE_LOCK_REFUSED")
        db.stdin.write("SELECT COUNT(*) FROM cycling_platform_admin.pipeline_run "
            "WHERE pipeline_name='strava_revision_routine' AND run_status='RUNNING';\n")
        db.stdin.flush()
        if db.stdout.readline().strip() != "0":
            raise SystemExit("D7_RELEASE_ROUTINE_HOLD")
        if sys.argv[3] == "release":
            (root / ("released-" + sys.argv[2] + ".json")).hardlink_to(root / "active.json")
            (root / "active.json").unlink()
        else:
            import hashlib, json
            routine = root.parent / "config/d7/routine"
            authority = (routine / "authority.json").read_bytes()
            baseline = (routine / "baseline.json").read_bytes()
            if ((root / "active.json").exists() or
                    hashlib.sha256(authority).hexdigest() != sys.argv[2] or
                    hashlib.sha256(baseline).hexdigest() != json.loads(authority)["baseline_sha256"]):
                raise SystemExit("DEPLOYMENT_RELEASE_PIN_MISMATCH")
        (root / "hold").rmdir()
    finally:
        db.stdin.close()
PY
    echo D7_FENCE_RELEASED_SCHEDULES_NOT_CHANGED
    ;;
  *) exit 64 ;;
esac
