#!/usr/bin/env bash
# Opt-in native check on existing local Docker Desktop; no public downloads.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ $(uname -s) == Darwin ]]
[[ $(docker --context desktop-linux context inspect desktop-linux --format '{{.Endpoints.docker.Host}}') == "unix://$HOME/.docker/run/docker.sock" ]]
[[ $(docker --context desktop-linux info --format '{{json .DriverStatus}}') == *io.containerd.snapshotter.v1* ]]
[[ $(docker --context desktop-linux buildx inspect desktop-linux --format '{{.Driver}}') == docker ]]
TMP=$(mktemp -d)
nonce=$(python3 -B -c 'import uuid;print(uuid.uuid4().hex)')
base="cycling-platform-retention-test-$nonce:base"
candidate="cycling-platform-retention-test-$nonce:candidate"
old_sha=$(printf 'synthetic installed authority %s\n' "$nonce" | shasum -a 256 | cut -d' ' -f1)
retention_ref="cycling-platform:retained-$old_sha"
base_created=false candidate_created=false retention_created=false
cleanup() {
  local status=$?
  if [[ $retention_created == true ]]; then docker --context desktop-linux image rm "$retention_ref" >/dev/null; fi
  if [[ $candidate_created == true ]]; then docker --context desktop-linux image rm "$candidate" >/dev/null; fi
  if [[ $base_created == true ]]; then docker --context desktop-linux image rm "$base" >/dev/null; fi
  rm -rf -- "$TMP"
  return "$status"
}
trap cleanup EXIT
for ref in "$base" "$candidate" "$retention_ref"; do
 [[ -z $(docker --context desktop-linux image ls --filter "reference=$ref" --format '{{.ID}}') ]]
done
cached=$(docker --context desktop-linux image inspect cycling-platform:dev --format '{{.Id}} {{.Os}}/{{.Architecture}}')
[[ $cached == *' linux/arm64' ]]
docker --context desktop-linux image tag "${cached%% *}" "$base"
base_created=true
printf 'FROM %s\nCOPY marker /runtime-retention-test-marker\n' "$base" > "$TMP/Dockerfile"
printf 'old synthetic runtime\n' > "$TMP/marker"
build() {
 docker --context desktop-linux buildx build --builder desktop-linux --load --pull=false --network none --platform linux/arm64 --provenance=true -t "$candidate" "$TMP"
}
build
candidate_created=true
old_image=$(docker --context desktop-linux image inspect --format '{{.Id}}' "$candidate")
printf 'synthetic installed authority %s\n' "$nonce" > "$TMP/authority"
authority_before=$(shasum -a 256 "$TMP/authority")
# Execute the actual production retention functions, not a second implementation.
python3 -B - "$ROOT/scripts/deploy_platform.sh" "$TMP/functions.sh" <<'PY'
import pathlib,sys
s=pathlib.Path(sys.argv[1]).read_text();start=s.index('verify_retained_runtime() {');end=s.index('\nretain_failure() {',start)
pathlib.Path(sys.argv[2]).write_text(s[start:end])
PY
source "$TMP/functions.sh"
retention_docker() { docker --context desktop-linux "$@"; }
log() { printf '%s\n' "$*"; }
DOCKER_BIN=retention_docker
retain_active_runtime
retention_created=true
printf 'new synthetic candidate\n' > "$TMP/marker"
build
new_image=$(docker --context desktop-linux image inspect --format '{{.Id}}' "$candidate")
[[ $old_image != "$new_image" ]]
verify_retained_runtime
# Cancellation leaves authority unchanged; the full control-flow suite tests refusal.
[[ $(shasum -a 256 "$TMP/authority") == "$authority_before" ]]
docker --context desktop-linux run --rm --network none --platform linux/arm64 --entrypoint /bin/true "$old_image"
printf 'REAL_CONTAINERD_REBUILD_RUNTIME_RETENTION_VERIFIED old=%s candidate=%s\n' "$old_image" "$new_image"
