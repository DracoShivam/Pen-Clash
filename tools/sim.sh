#!/usr/bin/env bash
# Plays bot-vs-bot matches headless and writes a balance report.
#   tools/sim.sh --matches=20 --pens=all --arena=desk_classic --bot=normal
# Options and how to read the results: tools/sim/README.md
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JOBS=4
ARGS=()
for arg in "$@"; do
  case "$arg" in
    --help|-h) cat "$ROOT/tools/sim/README.md"; exit 0 ;;
    --jobs=*) JOBS="${arg#--jobs=}" ;;
    *) ARGS+=("$arg") ;;
  esac
done
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "--jobs must be a positive number"; exit 1; }

# --fixed-fps removes the real-time wait; every physics step is still exactly 1/120 s.
# 15 "frames" per game second = 8 physics steps per frame, the engine's per-frame maximum.
# The filter also hides a harmless engine notice (Jolt briefly waiting for a free job slot).
run_sim() {
  "$ROOT/tools/gd.sh" --headless --fixed-fps 15 res://tools/sim/sim.tscn -- ${ARGS[@]+"${ARGS[@]}"} "$@" 2>&1 \
    | grep -v -E '^(Godot Engine|$)|Jolt Physics job system exceeded|at: CreateJob'
  return "${PIPESTATUS[0]}"
}

START=$SECONDS
PIDS=()
trap 'kill ${PIDS[@]+"${PIDS[@]}"} 2>/dev/null' INT TERM
for ((i = 0; i < JOBS; i++)); do
  run_sim --shard="$i" --shards="$JOBS" &
  PIDS+=($!)
done
FAILED=0
for pid in "${PIDS[@]}"; do wait "$pid" || FAILED=1; done
[ "$FAILED" = 0 ] || { echo "Simulation failed, see the errors above."; exit 1; }
run_sim --merge="$JOBS" || exit 1
echo "Finished in $((SECONDS - START)) s"
