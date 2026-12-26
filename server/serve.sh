#!/usr/bin/env bash
# Runs a server command and turns SIGTERM / Ctrl-C (deploys, scale-down) into a clean
# goodbye: Godot itself does not react to SIGTERM, so a stop file is used.
# Usage: server/serve.sh <command> [args...]
set -uo pipefail
STOP_FILE="$(mktemp -u "${TMPDIR:-/tmp}/penfight-stop.XXXXXX")"
GRACE="${STOP_GRACE_SECONDS:-8}"
"$@" --stop-file="$STOP_FILE" &
SERVER=$!
stop() {
  touch "$STOP_FILE"
  for _ in $(seq 1 "$GRACE"); do kill -0 "$SERVER" 2>/dev/null || return; sleep 1; done
  kill "$SERVER" 2>/dev/null
}
trap stop TERM INT
wait "$SERVER"; CODE=$?
if [ -e "$STOP_FILE" ]; then wait "$SERVER" 2>/dev/null; CODE=$?; rm -f "$STOP_FILE"; fi
exit "$CODE"
