#!/usr/bin/env bash
# Creates a new pen by copying an existing one. Usage: tools/new_pen.sh <new_id> [template_id]
if [ $# -lt 1 ] || [ "$1" = "-h" ]; then echo "Usage: tools/new_pen.sh <new_id> [template_id]"; exit 2; fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/tools/gd.sh" --headless --script res://tools/new_def.gd -- pen "$@" | grep -v -E "^(Godot Engine|$)"
exit "${PIPESTATUS[0]}"
