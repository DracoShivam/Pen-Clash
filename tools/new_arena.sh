#!/usr/bin/env bash
# Creates a new arena by copying an existing one. Usage: tools/new_arena.sh <new_id> [template_id]
if [ $# -lt 1 ] || [ "$1" = "-h" ]; then echo "Usage: tools/new_arena.sh <new_id> [template_id]"; exit 2; fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/tools/gd.sh" --headless --script res://tools/new_def.gd -- arena "$@" | grep -v -E "^(Godot Engine|$)"
exit "${PIPESTATUS[0]}"
