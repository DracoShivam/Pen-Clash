# Balance simulator

Two bots play each other over and over, with no graphics and much faster than real time.
Use it after changing a pen, an arena, the rules or the physics tuning.

    tools/sim.sh                                        # all pens, first arena, 20 matches each
    tools/sim.sh --pens=classic,tank --matches=50       # just one matchup, more precise
    tools/sim.sh --arena=all --matches=10               # every arena

| Option | Default | Meaning |
|---|---|---|
| `--matches=N` | 20 | Matches per ordered matchup (A vs B and B vs A are both played) |
| `--pens=all` or ids | all | Comma-separated pen ids |
| `--arena=id`, ids or `all` | first arena | Where to play |
| `--mode=id` | duel | Game mode to play, e.g. `knockout_rush` (see docs/kb/game-modes.md) |
| `--bot=easy/normal/hard` | normal | Who plays both seats. Also accepts the path of a draft `.tres` profile |
| `--bot-b=id` | same as `--bot` | A different bot for player 2, to check that hard really beats easy |
| `--out=folder` | tools/sim/results | Where the results go |
| `--jobs=N` | 4 | How many copies of the game to run at once |
| `--seed=N` | 1 | Change it to get a fresh set of matches |
| `--max-turns=N` | 60 | A round longer than this counts as a stall |

## Results

- `summary.md`: start here. Flags in plain language, then win-rate tables and pace.
- `results.csv`: every number per matchup, for a spreadsheet. `pen_a` is player 1.

Columns worth knowing: `spin_usage_rate` is the share of flicks made near an end of the pen,
`avg_hits_per_round` counts pen-on-pen hits, `rescues_per_round` counts pens put back on the
table by the opening protection (`no_knockout_turns` in the match rules).

Both files are overwritten on each run; use `--out` to keep two versions side by side.

## Healthy numbers (normal bot)

| Number | Healthy | If not |
|---|---|---|
| Matchup win rate | 45-55% ideal, flagged from 65% | Change `power`, `resistance`, `mass` or `max_launch_speed` of one pen, one at a time |
| Turns per round | 5-12 | Too slow: raise `knockback_bonus`. Too fast: lower it or enlarge the table |
| Self ring-outs | under 10% | Raise `linear_damp`, lower `recoil_keep` |
| First shooter wins | 40-60% | Above: move spawns apart. Below: move them closer |
| Stalls, resolve timeouts | 0 | Something is stuck or never stops moving |

With 20 matches per seat (40 per pair) a win rate can be off by about 15 points through luck
alone. Use `--matches=100` before acting on a small difference.

Bots are not people: they never bluff and do not plan bank shots. Trust the simulator for
"is this pen clearly too strong", and playtests for "is this fun".
