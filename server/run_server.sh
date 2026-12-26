#!/usr/bin/env bash
# Runs the dedicated Pen Fight server from source.
# Usage: server/run_server.sh [port] [extra args...]   e.g. server/run_server.sh 7777 --once
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${1:-7777}"
[ $# -gt 0 ] && shift
exec "$ROOT/server/serve.sh" "$ROOT/tools/gd.sh" --headless res://server/server_main.tscn -- --server --port="$PORT" "$@"
