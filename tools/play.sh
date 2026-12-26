#!/usr/bin/env bash
# Jumps straight into a match with the tuning panel enabled (F1).
# Usage: tools/play.sh [arena] [p1_pen] [p2_pen] [bot|hotseat|sandbox]     e.g. tools/play.sh desk_classic tank needle hotseat
# Leave out or pass "-" for anything you do not care about.
if [ "$1" = "-h" ]; then sed -n '2,4p' "$0"; exit 0; fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ARGS=(--quick --dev "--mode=${4:-bot}")
[ -n "$1" ] && [ "$1" != "-" ] && ARGS+=("--arena=$1")
[ -n "$2" ] && [ "$2" != "-" ] && ARGS+=("--p1=$2")
[ -n "$3" ] && [ "$3" != "-" ] && ARGS+=("--p2=$3")
exec "$ROOT/tools/gd.sh" -- "${ARGS[@]}"
