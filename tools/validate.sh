#!/usr/bin/env bash
# Checks every file in data/ for mistakes. Exit code 1 if there are errors. Usage: tools/validate.sh
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/tools/gd.sh" --headless --script res://tools/validate_data.gd -- "$@" | grep -v -E "^(Godot Engine|$)"
exit "${PIPESTATUS[0]}"
