#!/usr/bin/env bash
# Exports a build. Usage: tools/export.sh "<preset name>" [debug|release]
#   tools/export.sh "Linux Server"        -> build/server/ (dedicated server for Docker)
#   tools/export.sh "macOS (dev build)"   -> build/macos/
#   tools/export.sh "Android"             -> build/android/ (needs Android SDK + keystore)
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PRESET="${1:?preset name required}"
MODE="${2:-debug}"
OUT="$(grep -A12 "name=\"$PRESET\"" "$ROOT/export_presets.cfg" | grep export_path | head -1 | cut -d'"' -f2)"
mkdir -p "$ROOT/$(dirname "$OUT")"
"$ROOT/tools/gd.sh" --headless "--export-$MODE" "$PRESET" "$ROOT/$OUT"
