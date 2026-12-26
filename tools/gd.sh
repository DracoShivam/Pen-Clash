#!/usr/bin/env bash
# Runs the Godot binary against this project. Usage: tools/gd.sh [godot args...]
# Set GODOT_BIN to your Godot 4.8 binary, or have `godot` on PATH.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -z "$GODOT_BIN" ]; then
  for candidate in "$(command -v godot 2>/dev/null)" \
      "/Applications/Godot.app/Contents/MacOS/Godot" \
      "$HOME/Downloads/Godot.app/Contents/MacOS/Godot"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then GODOT_BIN="$candidate"; break; fi
  done
fi
if [ -z "$GODOT_BIN" ]; then
  echo "Godot not found. Set GODOT_BIN to your Godot 4.8 binary." >&2
  exit 1
fi
exec "$GODOT_BIN" --path "$ROOT" "$@"
