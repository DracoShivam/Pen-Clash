#!/usr/bin/env bash
# Builds everything that can be built on this Mac. Nothing is uploaded or published.
# Usage: tools/build_all.sh [step...] [--debug] [--amd64]
#   steps: --mac --server --server-image --backend-image   (no step = all four)
#   --debug   debug exports (tuning panel, test store). Default: release
#   --amd64   x86_64 server and image, as a cloud host needs. Default: this Mac's arm64
# Logs: build/logs/<step>.log. Exit code = number of failed steps.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOGS="$ROOT/build/logs"
MODE=release; ARCH=arm64; STEPS=()
for arg in "$@"; do
  case "$arg" in
    --mac|--server|--server-image|--backend-image) STEPS+=("${arg#--}") ;;
    --debug) MODE=debug ;;
    --amd64) ARCH=amd64 ;;
    *) sed -n '2,7p' "$0"; exit 64 ;;
  esac
done
[ ${#STEPS[@]} -eq 0 ] && STEPS=(mac server server-image backend-image)
if [ "$ARCH" = arm64 ]; then
  SERVER_PRESET="Linux Server (arm64)"; SERVER_DIR=build/server-arm64; SERVER_BIN=penfight_server.arm64
else
  SERVER_PRESET="Linux Server"; SERVER_DIR=build/server; SERVER_BIN=penfight_server.x86_64
fi
mkdir -p "$LOGS"
FAILED=0

# export_step <preset> <file that must exist afterwards>. The old file is removed first, so
# a failed export can never pass as a success.
export_step() {
  rm -f "$ROOT/$2"
  "$ROOT/tools/export.sh" "$1" "$MODE" && [ -s "$ROOT/$2" ]
}

run_step() {
  case "$1" in
    mac) export_step "macOS (dev build)" build/macos/PenFight.zip ;;
    server) export_step "$SERVER_PRESET" "$SERVER_DIR/$SERVER_BIN" && [ -s "$ROOT/$SERVER_DIR/penfight_server.pck" ] ;;
    server-image)
      [ -s "$ROOT/$SERVER_DIR/$SERVER_BIN" ] || { echo "Missing $SERVER_DIR: run the --server step first."; return 1; }
      docker build --platform "linux/$ARCH" -f "$ROOT/server/Dockerfile" \
        --build-arg EXPORT_DIR="$SERVER_DIR" -t penfight-server:local "$ROOT" ;;
    backend-image) docker build -t penfight-backend:local "$ROOT/server/backend" ;;
  esac
}

for step in "${STEPS[@]}"; do
  start=$SECONDS
  if run_step "$step" >"$LOGS/$step.log" 2>&1; then
    printf 'OK      %-14s %4ss\n' "$step" $((SECONDS - start))
  else
    printf 'FAILED  %-14s %4ss  see %s\n' "$step" $((SECONDS - start)) "$LOGS/$step.log"
    grep -aE 'ERROR|error|Missing|Cannot' "$LOGS/$step.log" | tail -5
    FAILED=$((FAILED + 1))
  fi
done
du -h "$ROOT"/build/macos/PenFight.zip "$ROOT/$SERVER_DIR"/* 2>/dev/null
exit "$FAILED"
