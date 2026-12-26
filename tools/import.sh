#!/usr/bin/env bash
# Re-imports assets and refreshes the global class_name cache (needed after adding
# new scripts with class_name, or new assets). Serialized with a lock so several
# people/agents can call it safely at once.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOCK="$ROOT/.godot/.import_lock"
mkdir -p "$ROOT/.godot"
for i in $(seq 1 180); do
  if mkdir "$LOCK" 2>/dev/null; then break; fi
  sleep 1
done
trap 'rmdir "$LOCK" 2>/dev/null' EXIT
"$ROOT/tools/gd.sh" --headless --import 2>&1 | grep -v -E "^(Godot Engine|$)" | tail -${IMPORT_TAIL:-25}
