#!/usr/bin/env bash
# Builds the browser version into build/web/ (local files only, nothing is uploaded).
# Usage: tools/export_web.sh [--serve [port]] [--debug]
#   tools/export_web.sh                 -> release build
#   tools/export_web.sh --serve         -> build, then play at http://127.0.0.1:8060 (Ctrl+C stops)
#   tools/export_web.sh --debug --serve -> debug build with the F1 tuning panel
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/web"
MODE="release"; SERVE=0; PORT=8060
while [ $# -gt 0 ]; do
  case "$1" in
    --serve) SERVE=1; case "${2:-}" in [0-9]*) PORT="$2"; shift ;; esac ;;
    --debug) MODE="debug" ;;
    *) sed -n '2,6p' "$0"; exit 2 ;;
  esac
  shift
done
mkdir -p "$OUT"
rm -f "$OUT"/index.*
"$ROOT/tools/gd.sh" --headless "--export-$MODE" "Web" "$OUT/index.html" 2>&1 | grep -E "ERROR|WARNING"
[ -f "$OUT/index.wasm" ] && [ -f "$OUT/index.pck" ] || { echo "Web export failed"; exit 1; }
echo "Built $OUT ($(du -sh "$OUT" | cut -f1) on disk, $(cat "$OUT"/index.* | gzip -c | wc -c | awk '{printf "%.1f MB", $1 / 1048576}') gzipped)"
if [ "$SERVE" = 1 ]; then
  echo "Play at http://127.0.0.1:$PORT (this computer only, Ctrl+C stops)"
  cd "$OUT" && exec python3 -m http.server "$PORT" --bind 127.0.0.1
fi
