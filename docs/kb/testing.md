# Testing

For engineers and designers.

## Run

| What | Command |
|---|---|
| All tests | `tools/test.sh` |
| One area | `tools/test.sh physics` (also `match`, `bot`, `net`, `feel`, `view`, `ui`, `meta`, `art`, `devtools`) |
| Designer data | `tools/validate.sh` |
| Network end to end | `server/net_selftest.sh` |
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
