#!/usr/bin/env bash
# One entry point for everything local. Usage: ./run.sh setup|dev|test|e2e|catalog [args...]
set -euo pipefail
cd "$(dirname "$0")"
PYTHON=.venv/bin/python

setup() {
  [ -x "$PYTHON" ] || python3 -m venv .venv
  "$PYTHON" -m pip install --quiet --disable-pip-version-check -r requirements-dev.txt -c constraints.txt
}

command="${1:-help}"
[ $# -gt 0 ] && shift
case "$command" in
  help) ;;
  *) [ -x "$PYTHON" ] || setup ;;
esac

case "$command" in
  setup) setup ;;
  catalog) "$PYTHON" tools/export_catalog.py "$@" ;;
  dev)
    if [ -f .env ]; then set -a; . ./.env; set +a; fi
    "$PYTHON" tools/export_catalog.py
    PORT="${PORT:-8000}"
    export PENFIGHT_ENV="${PENFIGHT_ENV:-development}"  # unset means production
    # Game servers report results to this address.
    export PENFIGHT_BACKEND_URL="${PENFIGHT_BACKEND_URL:-http://127.0.0.1:$PORT}"
    # Loopback only. One worker: the local allocator and rate limits live in memory.
    exec "$PYTHON" -m uvicorn --factory app.main:create_app \
      --host 127.0.0.1 --port "$PORT" --no-access-log --timeout-graceful-shutdown 10 "$@"
    ;;
  test) exec "$PYTHON" -m pytest "$@" ;;
  e2e) exec "$PYTHON" tools/e2e_match.py "$@" ;;
  *)
    echo "Usage: ./run.sh setup     create .venv and install pinned packages"
    echo "       ./run.sh dev       regenerate catalog.json and serve http://127.0.0.1:8000/docs"
    echo "       ./run.sh test      run the tests (extra arguments go to pytest)"
    echo "       ./run.sh e2e       play one real match: backend, Godot server, two Godot bots"
    echo "       ./run.sh catalog   regenerate catalog.json from res://data"
    ;;
esac
