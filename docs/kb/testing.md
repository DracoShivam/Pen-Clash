# Testing

For engineers and designers.

## Run

| What | Command |
|---|---|
| Normal tests | `tools/test.sh` |
| Long sweeps and random-input tests (`tests/slow/`) | `tools/test.sh slow` |
| Everything | `tools/test.sh all` |
| One area | `tools/test.sh physics` (also `match`, `bot`, `net`, `feel`, `view`, `ui`, `meta`, `art`, `devtools`) |
| Designer data | `tools/validate.sh` |
| Network end to end | `server/net_selftest.sh` |
| Server crashes, shutdown, backend down | `server/tests/edge_suite.sh` |
| Balance | `tools/sim.sh` |

After adding scripts or assets, run `tools/import.sh` first. A filter that matches nothing reports 0 tests and still counts as success, so check the count.

## Add a test
1. Create `tests/test_<area>_<topic>.gd`.
2. Write functions whose names start with `test_`:

```gdscript
extends TestCase

func test_rage_starts_after_the_limit() -> void:
	var rules := MatchRules.new()
	check_near(rules.rage_for_turn(rules.sudden_death_turn - 1), 1.0)
```

3. Helpers: `check`, `check_eq`, `check_near`, `await wait_physics(ticks)`, `await wait_until(condition)`.

Tests run without a window. Anything visual needs a screenshot check.

## Screenshots
`tools/shot.sh res://game/devtools/sandbox.tscn /tmp/sandbox.png` or, for a match, `tools/shot.sh "--quick --p1=tank" /tmp/match.png`.

## The simulator as a balance test
1. Before a change: `tools/sim.sh --matches=100 --out=/tmp/before`
2. Make the change.
3. After: `tools/sim.sh --matches=100 --out=/tmp/after`
4. Compare the two `summary.md` files. Investigate any pen that moved more than 5 points.

It is not an automatic pass or fail check yet.

## Latest results
Recorded on 2026-12-26.

| Check | Result | Who ran it |
|---|---|---|
| `tools/test.sh` | 284 tests, 1 failed (12:37): `test_pull_gesture_reaches_the_bow_through_the_hud` | Knowledge-base reviewer |
| `tools/validate.sh` | 0 errors, 0 warnings (11:42) | Knowledge-base reviewer |
| `server/net_selftest.sh` | Passed, including 120 ms lag with 5% loss, reconnect and signed tickets | Reported by the network owner |
| Backend `run.sh test` | 186 of 186 on SQLite, also run on Postgres | Reported by the backend owner |
| Backend `run.sh e2e` | Passed with a real game server | Reported by the backend owner |
| Balance run, 859 matches | 0 stalls, first shooter 51%, pens from 41% to 55% | Reported by the balance designer |
| Real phones, real Wi-Fi, store builds | Not tested | - |
