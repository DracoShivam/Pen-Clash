#!/usr/bin/env bash
# Runs headless tests. Usage: tools/test.sh [name_filter | slow | all]
# The long sweeps in tests/slow/ only run with "slow" or "all" (see tests/run_tests.gd).
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/tools/gd.sh" --headless --script res://tests/run_tests.gd -- "$@"
