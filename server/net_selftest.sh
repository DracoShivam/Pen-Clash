#!/usr/bin/env bash
# End-to-end network proof on this machine only (127.0.0.1): one dedicated server and two
# bot-driven clients play a whole match. Passes when both clients and the server agree on
# the winner. Extra arguments go to both clients:
#   server/net_selftest.sh                      clean connection
#   server/net_selftest.sh --net-lag-ms=120     bad connection
#   DROP=6 server/net_selftest.sh               client 2 loses its connection after 6 s and returns
#   VIEW=1 server/net_selftest.sh               clients run the real match scene (headless)
#   TICKET=1 server/net_selftest.sh             backend mode: signed join tickets + result report
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT="${PORT:-17777}"
LIMIT="${LIMIT:-300}"
OUT="$(mktemp -d "${TMPDIR:-/tmp}/penfight-net.XXXXXX")"
GD="$ROOT/tools/gd.sh"
PIDS=()
trap 'kill "${PIDS[@]}" 2>/dev/null' EXIT

fail() { echo "NET SELFTEST FAILED: $1 (logs: $OUT)"; tail -n 8 "$OUT"/*.log; exit 1; }

BARE="--bare"; [ -n "${VIEW:-}" ] && BARE=""
DROP_ARG=""; [ -n "${DROP:-}" ] && DROP_ARG="--drop-after=$DROP"
CLIENT=(--join=127.0.0.1 --port="$PORT" --auto-ready --autoplay --quit-after-match --net-log $BARE)

SERVER_ARGS=(--once); AUTH1=(); AUTH2=()
if [ -n "${TICKET:-}" ]; then
  export PENFIGHT_SERVER_SECRET="selftest-$RANDOM$RANDOM"
  STUB="$ROOT/server/backend_stub.py"; HTTP_PORT=$((PORT + 1000))
  python3 "$STUB" "$HTTP_PORT" >"$OUT/backend.log" 2>&1 & PIDS+=($!)
  SERVER_ARGS=(--match-id=selftest --backend-url="http://127.0.0.1:$HTTP_PORT")
  AUTH1=(--player-id=p1 --seat=0 --ticket="$(python3 "$STUB" ticket selftest p1 0)")
  AUTH2=(--player-id=p2 --seat=1 --ticket="$(python3 "$STUB" ticket selftest p2 1)")
fi

"$ROOT/server/run_server.sh" "$PORT" --bind=127.0.0.1 "${SERVER_ARGS[@]}" ${SERVER_EXTRA:-} >"$OUT/server.log" 2>&1 & PIDS+=($!)
for _ in $(seq 1 60); do grep -q "event=hosting" "$OUT/server.log" && break; sleep 0.5; done
grep -q "event=hosting" "$OUT/server.log" || fail "step 1: server did not start"

LOBBY=res://game/net/lobby_screen.tscn
[ -n "$BARE" ] && LOBBY=res://game/net/net_test_scene.tscn
"$GD" --headless "$LOBBY" -- "${CLIENT[@]}" --name=ONE ${AUTH1[@]+"${AUTH1[@]}"} "$@" >"$OUT/client1.log" 2>&1 & C1=$!; PIDS+=($C1)
"$GD" --headless "$LOBBY" -- "${CLIENT[@]}" --name=TWO $DROP_ARG ${AUTH2[@]+"${AUTH2[@]}"} "$@" >"$OUT/client2.log" 2>&1 & C2=$!; PIDS+=($C2)

for _ in $(seq 1 "$LIMIT"); do
  kill -0 $C1 2>/dev/null || kill -0 $C2 2>/dev/null || break
  sleep 1
done
grep -q "event=match_starting" "$OUT/server.log" || fail "step 2: match never started"
R1="$(grep -o 'winner=.*scores=[0-9-]*' "$OUT/client1.log" | head -1)"
R2="$(grep -o 'winner=.*scores=[0-9-]*' "$OUT/client2.log" | head -1)"
[ -n "$R1" ] && [ -n "$R2" ] || fail "step 3: a client saw no match_ended (1: '$R1' 2: '$R2')"
[ "$R1" = "$R2" ] || fail "step 4: clients disagree ('$R1' vs '$R2')"
W="$(grep -o 'winner_seat=[0-9-]*' "$OUT/server.log" | head -1)"
[ "${W#winner_seat=}" = "$(echo "$R1" | sed -E 's/winner=([0-9-]+).*/\1/')" ] || fail "step 5: server says $W, clients say $R1"
if [ -n "${DROP:-}" ]; then
  grep -q "event=player_returned" "$OUT/server.log" || fail "step 6: dropped client never returned"
  grep -q "forfeit=false" "$OUT/server.log" || fail "step 7: match ended by forfeit instead of play"
fi
if [ -n "${TICKET:-}" ]; then
  sleep 3
  grep -q "RESULT_OK /internal/matches/selftest/result" "$OUT/backend.log" || fail "step 6: backend got no valid result"
fi
if grep -hE "SCRIPT ERROR|Parse Error" "$OUT"/*.log | sort | uniq -c | head; [ "${PIPESTATUS[0]}" = 0 ]; then fail "step 8: script errors"; fi
echo "NET SELFTEST PASSED: $R1 (logs: $OUT)"
grep -h NET_RESULT "$OUT"/client*.log
