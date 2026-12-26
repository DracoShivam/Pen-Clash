# Game modes

A mode decides who scores, when a round and the match are over, and what the HUD calls it. Turns, physics, bots and online sync are the same in every mode.

| Mode | File | How it plays |
|---|---|---|
| Duel (default) | `data/modes/01_duel.tres` | A knockout wins the round. First to `rounds_to_win` rounds wins |
| Knockout Rush | `data/modes/02_knockout_rush.tres` | One 90 second round. A knockout is a point and the pen comes back. Most points wins |

Knockout Rush details: the clock runs while someone aims and while pens move. A shot already under way when it ends still counts. On a tie, play goes on with sudden-death knockback until a shot leaves someone in the lead. `max_turns` ends a round that never gets decided, as a draw if it is tied.

## How to add a game mode

### Designer: a variant of an existing mode (no code)

1. In `data/modes/`, duplicate the mode closest to your idea. The number at the start of the file name sets its place in the menu; the first file is the default.
2. Open it in the inspector. Give it a new `id`, `display_name` and `description`. Keep `script_path`.
3. Change the numbers: `time_limit`, `max_turns`, `respawn_delay`. The duel ignores these.
4. To change turn time, sudden death or coins for this mode only, fill in `rules_override`. It replaces **all** the normal match rules, so later edits to `data/rules/default_rules.tres` and the tuning panel do not reach this mode.
5. Try it. It is already in the picker on the table select screen, or start it directly:

       tools/gd.sh -- --quick --mode=bot --game-mode=<id>

6. Check the balance with bots:

       tools/sim.sh --mode=<id> --pens=classic,tank --matches=20

### Engineer: new behaviour

1. Write one script in `game/core/match/modes/` that extends `GameMode`. Four functions are required: `is_round_over`, `round_winner`, `is_match_over` and `match_winner`. `DuelMode` is the shortest example.
2. Override only what differs. The comments in `game_mode.gd` say when each function is called. The usual ones:

   | You want to | Override |
   |---|---|
   | Give points | `on_pen_out` or `on_round_end`, calling `game.award_points()` |
   | Let knocked-out pens come back | Nothing: they do whenever `is_round_over()` says no |
   | Run a clock | `tick`, and show it with `status_text` |
   | Change turn order | `first_player`, `next_player` |
   | Change how hard hits are | `knockback_multiplier` |
   | Rename the score | `score_label`, `score_target`, `round_title` |

3. If an "On screen" function uses a variable of your mode, add it to `get_sync_state` and `apply_sync_state`. Otherwise online clients show the wrong thing.
4. If designers need a new number, add an exported field with a `##` comment to `GameModeDef`.
5. Add the data file (designer steps above) with `script_path` pointing at your script.
6. Add tests like `tests/test_match_modes_rush.gd`, then run `tools/import.sh` and `tools/test.sh match`.

`MatchController` should not need changes. If it does, add a function to `GameMode` with a default that keeps the other modes as they are, not an `if` for your mode.

## Limits today

- The online lobby has no mode picker. A host started with `--game-mode=<id>` plays that mode, and the clients follow.
- Modes are for two players. The top of `game_mode.gd` lists what stands in the way of more.
