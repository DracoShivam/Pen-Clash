#!/usr/bin/env bash
# Process-level edge cases on this machine only (127.0.0.1): real server and client
# processes, killed, stopped and starved in unpleasant ways. The message-level ones are in
# tests/test_net_edge_server.gd.
#   server/tests/edge_suite.sh                 everything (a few minutes)
#   server/tests/edge_suite.sh backend_down    one case (names: the case_* functions below)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GD="$ROOT/tools/gd.sh"
BASE_PORT="${PORT:-19100}"
OUT="$(mktemp -d "${TMPDIR:-/tmp}/penfight-edge.XXXXXX")"
export PENFIGHT_SERVER_SECRET="edge-$RANDOM$RANDOM"
PIDS=()
cleanup() { for p in "${PIDS[@]:-}"; do [ -n "$p" ] && { pkill -TERM -P "$p"; kill "$p"; } 2>/dev/null; done; }
trap cleanup EXIT
FAILED=0

expect() { # <text> <file> <seconds> <what it means>
  for _ in $(seq 1 $(($3 * 5))); do grep -qE "$1" "$2" 2>/dev/null && return 0; sleep 0.2; done
  echo "   missing: $4 ($1 in $2)"; CASE_OK=0; return 1
}
expect_exit() { # <pid> <code> <seconds>
  for _ in $(seq 1 $(($3 * 5))); do kill -0 "$1" 2>/dev/null || break; sleep 0.2; done
  if kill -0 "$1" 2>/dev/null; then echo "   still running: $1"; CASE_OK=0; return; fi
  wait "$1"; local code=$?
  [ "$code" = "$2" ] || { echo "   exit code $code, expected $2"; CASE_OK=0; }
}
server() { # extra args...
  "$ROOT/server/run_server.sh" "$PORT" --bind=127.0.0.1 --result-dir="$DIR/results" "$@" >"$DIR/server.log" 2>&1 &
  SERVER=$!; PIDS+=("$SERVER"); expect "event=hosting" "$DIR/server.log" 30 "server is up"
}
client() { # <name> extra args...
  local name="$1"; shift
  "$GD" --headless res://game/net/net_test_scene.tscn -- --bare --join=127.0.0.1 --port="$PORT" --net-log \
    --auto-ready --autoplay --quit-after-match --name="$name" "$@" >"$DIR/$name.log" 2>&1 &
  CLIENT=$!; PIDS+=("$CLIENT")
}
two_clients() { client ONE "$@"; C1=$CLIENT; client TWO "$@"; C2=$CLIENT; }
backend() { # <mode>
  python3 "$ROOT/server/backend_stub.py" "$((PORT + 500))" "$1" >"$DIR/backend.log" 2>&1 & PIDS+=($!)
}
ticket_match() { # <player> forfeits quickly: TWO leaves mid-match, so a result exists soon
  server --match-id=edge --backend-url="http://127.0.0.1:$((PORT + 500))"
  client ONE --player-id=a --seat=0 --ticket="$(python3 "$ROOT/server/backend_stub.py" ticket edge a 0)"; C1=$CLIENT
  client TWO --player-id=b --seat=1 --ticket="$(python3 "$ROOT/server/backend_stub.py" ticket edge b 1)" --leave-after=2; C2=$CLIENT
}
no_script_errors() {
  if grep -hE "SCRIPT ERROR|Parse Error" "$DIR"/*.log | sort | uniq -c | head -5 | grep .; then CASE_OK=0; fi
}

case_stop_in_lobby() {
  server --once; client ONE; expect "event=joined" "$DIR/ONE.log" 30 "client is in"
  kill -TERM "$SERVER"; expect_exit "$SERVER" 0 10
  expect "NET_FAILED The host closed the game" "$DIR/ONE.log" 10 "client was told"
}
case_stop_in_match() {
  server --once; two_clients; expect "event=pen_launched" "$DIR/server.log" 40 "a shot was fired"
  kill -TERM "$SERVER"; expect_exit "$SERVER" 0 10
  expect "NET_RESULT .*winner=-1" "$DIR/ONE.log" 10 "no winner"
  expect "NET_RESULT .*winner=-1" "$DIR/TWO.log" 10 "no winner"
}
case_stop_while_reporting() {
  backend slow; ticket_match; expect "event=match_finished" "$DIR/server.log" 60 "match decided"
  kill -TERM "$SERVER"; expect "RESULT_OK" "$DIR/backend.log" 10 "the report still arrives"
  expect_exit "$SERVER" 0 10
}
case_nobody_comes() {
  server --once --start-timeout=3; client ONE; expect "event=joined" "$DIR/ONE.log" 20 "one player came"
  expect_exit "$SERVER" 3 15
  expect "NET_FAILED" "$DIR/ONE.log" 10 "the lonely player is told"
}
case_client_killed() {
  server --once; two_clients; expect "event=pen_launched" "$DIR/server.log" 40 "a shot was fired"
  pkill -KILL -f -- "--port=$PORT --net-log --auto-ready --autoplay --quit-after-match --name=TWO"
  expect "event=forfeit seat=. reason=did_not_return" "$DIR/server.log" 60 "forfeit after the grace period"
  expect "NET_RESULT" "$DIR/ONE.log" 10 "the honest player sees the end"
  expect_exit "$SERVER" 0 15
}
case_server_killed() {
  server --once; two_clients; expect "event=pen_launched" "$DIR/server.log" 40 "a shot was fired"
  pkill -KILL -f -- "server_main.tscn -- --server --port=$PORT"
  expect "event=connection_lost" "$DIR/ONE.log" 45 "client notices"
  expect "NET_RESULT .*winner=-1" "$DIR/ONE.log" 45 "client gives up without a winner"
}
case_lan_host_quits() {
  "$GD" --headless res://game/net/net_test_scene.tscn -- --bare --host --bind=127.0.0.1 --port="$PORT" --net-log \
    --auto-ready --autoplay --name=HOST --leave-after=3 >"$DIR/HOST.log" 2>&1 & PIDS+=($!)
  expect "event=hosting" "$DIR/HOST.log" 30 "phone hosts"; client ONE
  expect "NET_RESULT .*winner=1" "$DIR/ONE.log" 40 "the guest wins when the host walks out"
}
case_lan_host_quits_while_loading() { # the guest runs the real screens, so the scene change is real
  "$GD" --headless res://game/net/net_test_scene.tscn -- --bare --host --bind=127.0.0.1 --port="$PORT" --net-log \
    --auto-ready --autoplay --name=HOST --leave-after=0.05 >"$DIR/HOST.log" 2>&1 & PIDS+=($!)
  expect "event=hosting" "$DIR/HOST.log" 30 "phone hosts"
  "$GD" --headless res://game/net/lobby_screen.tscn -- --join=127.0.0.1 --port="$PORT" --net-log \
    --auto-ready --autoplay --name=GUEST >"$DIR/GUEST.log" 2>&1 & PIDS+=($!)
  expect "event=match_starting" "$DIR/GUEST.log" 40 "the match was loading"
  expect "The host closed the game" "$DIR/GUEST.log" 15 "the guest is told"
  sleep 3
}
case_backend_down() {
  ticket_match; expect "event=result_report attempt=3 status=0" "$DIR/server.log" 60 "keeps trying"
  kill -TERM "$SERVER"; expect_exit "$SERVER" 4 12
  [ -s "$DIR/results/edge.json" ] || { echo "   result was not stored"; CASE_OK=0; }
}
case_backend_returns() {
  ticket_match; expect "event=result_report attempt=3 status=0" "$DIR/server.log" 60 "keeps trying"
  backend ok; expect "RESULT_OK" "$DIR/backend.log" 20 "delivered once the backend is back"
  expect_exit "$SERVER" 0 15
  [ ! -e "$DIR/results/edge.json" ] || { echo "   delivered result still stored"; CASE_OK=0; }
}
case_backend_refuses() {
  backend refuse; ticket_match; expect "event=result_report_failed" "$DIR/server.log" 60 "4xx is final"
  grep -q "attempt=2" "$DIR/server.log" && { echo "   retried a 4xx"; CASE_OK=0; }
  expect_exit "$SERVER" 4 15
  [ -s "$DIR/results/edge.json" ] || { echo "   result was not stored"; CASE_OK=0; }
}
case_bad_setup() {
  local code
  PENFIGHT_SERVER_SECRET="" "$ROOT/server/run_server.sh" "$PORT" --bind=127.0.0.1 --match-id=x >"$DIR/nosecret.log" 2>&1; code=$?
  [ $code = 2 ] || { echo "   no secret: exit $code"; CASE_OK=0; }
  "$ROOT/server/run_server.sh" banana --bind=127.0.0.1 >"$DIR/badport.log" 2>&1; code=$?
  [ $code = 2 ] || { echo "   bad port: exit $code"; CASE_OK=0; }
  server --once
  "$ROOT/server/run_server.sh" "$PORT" --bind=127.0.0.1 >"$DIR/taken.log" 2>&1; code=$?
  [ $code = 2 ] || { echo "   port taken: exit $code"; CASE_OK=0; }
}

run_case() { # runs in a subshell so cases cannot disturb each other
  CASE_OK=1; DIR="$OUT/$1"; mkdir -p "$DIR"; trap cleanup EXIT
  "case_$1"; no_script_errors
  [ $CASE_OK = 1 ] && echo "ok    $1" || { echo "FAIL  $1 (logs: $DIR)"; return 1; }
}

CASES=("$@")
[ $# -gt 0 ] || CASES=($(declare -F | sed -n 's/^declare -f case_//p'))
JOBS=(); INDEX=0
for name in "${CASES[@]}"; do
  PORT=$((BASE_PORT + INDEX)); INDEX=$((INDEX + 1))
  (run_case "$name") & JOBS+=($!)
  [ $((INDEX % 4)) = 0 ] && { for j in "${JOBS[@]}"; do wait "$j" || FAILED=$((FAILED + 1)); done; JOBS=(); }
done
for j in "${JOBS[@]:-}"; do [ -n "$j" ] && { wait "$j" || FAILED=$((FAILED + 1)); }; done
echo "${#CASES[@]} edge cases, $FAILED failed (logs: $OUT)"
exit $((FAILED > 0))
