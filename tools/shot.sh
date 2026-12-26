#!/usr/bin/env bash
# Runs the game in a window, saves one screenshot and quits.
# Usage: tools/shot.sh <scene.tscn | "quick-launch args"> <out.png> [extra --args...]
#   tools/shot.sh res://game/devtools/sandbox.tscn /tmp/sandbox.png --tuning=feel
#   tools/shot.sh "--quick --mode=bot --p1=tank" /tmp/match.png --shot-delay=5
# Convention: DevTools handles `--shot=/abs/path.png` for every scene, --shot-delay seconds
# (default 3) after start. A scene that wants a special moment may save and quit earlier itself.
if [ $# -lt 2 ]; then sed -n '3,5p' "$0"; exit 2; fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WHAT="$1"; OUT="$2"; shift 2
mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
rm -f "$OUT"
case "$WHAT" in
  *.tscn) "$ROOT/tools/gd.sh" "$WHAT" -- "--shot=$OUT" "$@" ;;
  *) # shellcheck disable=SC2086  (split the quoted args on purpose)
     "$ROOT/tools/gd.sh" -- $WHAT "--shot=$OUT" "$@" ;;
esac
[ -f "$OUT" ] && echo "Saved $OUT" || { echo "No screenshot was written"; exit 1; }
