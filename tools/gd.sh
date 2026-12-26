#!/usr/bin/env bash
# Runs the Godot binary against this project. Usage: tools/gd.sh [godot args...]
GODOT_BIN="${GODOT_BIN:-/Users/shivam.kumar/Downloads/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$GODOT_BIN" --path "$ROOT" "$@"
