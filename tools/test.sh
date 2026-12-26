#!/usr/bin/env bash
# Runs headless tests. Usage: tools/test.sh [name_filter]
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/tools/gd.sh" --headless --script res://tests/run_tests.gd -- "$@"
