# Game designer guide

For game designers. No code needed. You edit numbers in the Godot inspector or inside the running game, then test.

Commands are typed in a terminal opened in the project folder. If Godot is not found, see "Install" in [QUICKSTART.md](QUICKSTART.md).

**Jump to:** [Play](#1-play) | [Tune live](#2-tune-live) | [Pen](#3-make-a-pen) | [Skin or cosmetic](#4-make-a-skin-or-a-cosmetic) | [Arena](#5-make-an-arena) | [Mode](#6-make-a-game-mode-variant) | [Rules, physics, feel](#7-tune-rules-physics-and-feel) | [Sandbox](#8-sandbox) | [Check data](#9-check-your-data) | [Simulate](#10-simulate) | [Worked example](#11-worked-example-a-heavy-pen-in-15-minutes)

## The game in six lines

1. **Angle:** orbit the camera to choose the flick direction. The pen does not turn.
2. **Flick point:** choose tail, middle or tip. Near an end, the pen spins.
3. **Pull:** pull back for power, let go to flick.
4. Or **move** the pen instead. You must attack before moving again.
5. A pen off the table loses the round. On the first turn of a round nobody can be knocked out: the pen is put back.
6. From turn 10, hits get stronger every turn.

## 1. Play

| You want | Command |
|---|---|
| A match against a bot | `tools/play.sh desk_classic tank needle bot` |
| Two players, one device | `tools/play.sh desk_classic tank needle hotseat` |
| Free practice | `tools/play.sh desk_classic tank needle sandbox` |
| Knockout Rush | `tools/gd.sh -- --quick --dev --game-mode=knockout_rush` |

The order is arena, player 1 pen, player 2 pen, mode. Type `-` to skip one.

- **Pens:** `classic` `tank` `needle` `lancer` `bouncer` `spinner`
- **Arenas:** `desk_classic` `coaster` `clutter` `the_plank` `big_league`

**In the editor:** open the project (`tools/gd.sh --editor`) and find the **Pen Fight** dock. It can play a matchup, create a pen or arena, validate data and run simulations.

## 2. Tune live

1. Start a match and press **F1** (four-finger tap on a phone test build).
2. Pick a tab: Physics, Rules, Feel, or a pen.
3. Move a slider. It applies at once. Size, weight and glide change immediately; launch values count from the next flick.
4. Tap a field's name to read what it does.

| Button | Does |
|---|---|
| SAVE | Writes to the project file. On a phone: saves on that phone only |
| RESET | Back to the saved values |
| DIFF | Lists your changes |
| COPY JSON | Copies the values, to send to a teammate |
| RESTART | Restarts the round |

## 3. Make a pen

1. Dock, **New pen**: type an id (lowercase, no spaces) and a name, pick a pen to copy, press **Create pen**.
   Or: `tools/new_pen.sh my_pen classic`
2. Open the new file in `data/pens/`. The game finds it by itself.
3. Change the numbers.
4. Play it: `tools/play.sh desk_classic my_pen classic`

The copy keeps the model and skins of the original. For a new model see [Art and style](kb/art-and-style.md).

| You want | Change |
|---|---|
| Harder to push | Raise `mass`, `resistance` |
| Faster, further | Raise `max_launch_speed`, lower `linear_damp` |
| More spin | Raise `flick_spin` (about 6 = one turn per second) |
| Spin without losing distance | Lower `spin_speed_cost` |
| Keep spinning longer | Lower `angular_damp` |
| Hit harder | Raise `power` |
| Make the victim spin | Raise `spin_on_hit` |
| A deadly end-first spear | Raise `tip_bonus`. Spears are rare, so this matters less than `power` |
| Bank shots | Raise `bounce` |

Current pens, for comparison:

| Pen | `mass` | `max_launch_speed` | `flick_spin` | `power` | `resistance` |
|---|---|---|---|---|---|
| Classic | 1.0 | 18.0 | 26.0 | 1.1 | 1.1 |
| Big Chonk | 2.4 | 10.5 | 9.0 | 0.65 | 1.32 |
| Needle | 0.5 | 23.0 | 40.0 | 1.9 | 0.95 |
| Lancer | 0.95 | 19.0 | 20.0 | 1.05 | 1.2 |
| Bouncer | 1.05 | 18.5 | 28.0 | 1.0 | 0.9 |
| Spinner | 0.8 | 20.0 | 40.0 | 1.4 | 1.2 |

Every field with its limits: [tuning reference](kb/tuning-reference.md).

## 4. Make a skin or a cosmetic

**Skin** (colours):
1. Duplicate a file in `data/skins/`. Set a new `id`, a name and three colours.
2. Open the pen in `data/pens/` and add the skin to its `skins` list. Without this step it never appears.

**Cosmetic** (trail, hit effect, idle animation, ring-out effect, victory pose):
1. Duplicate a file of the same kind in `data/cosmetics/`. Set a new `id` and name.
2. Change its settings. It appears in the Locker and Shop. Details: [cosmetics](kb/cosmetics.md).

Both: set `price_coins` **or** `price_gems`, not both, or tick `unlocked_by_default` to make it free. Neither can change who wins.

## 5. Make an arena

1. Dock, **New arena**, or `tools/new_arena.sh my_table desk_classic`. The file is in `data/arenas/`.
2. Choose the shape and `table_size` (width, depth). A round table uses only the first number.
3. `glide_mult`: below 1 is slippery, above 1 is sticky.
4. Start positions: keep the first number, flip the sign of the second. Example: `(-0.9, 2.3)` and `(-0.9, -2.3)`.
5. Start angles: use an angle for player 1, and 180 minus it for player 2. Example: 35 and 145. Diagonal starts give the best openings.
6. Props: add entries to `obstacles`. Pick a scene from `assets/props/`, a position and an angle.
   - `pushable` off: fixed, works as a wall.
   - `pushable` on: can be knocked around; `mass` sets how hard that is.
7. Fairness: mirror each prop on the other half, or put it on the middle line.

## 6. Make a game mode variant

1. Duplicate a file in `data/modes/`. Set a new `id`, name and description.
2. Knockout Rush variants: change `time_limit`, `max_turns`, `respawn_delay`.
3. To change other rules for this mode only, fill in `rules_override`. It replaces **all** normal rules.
4. Play it: `tools/gd.sh -- --quick --dev --game-mode=<id>`

A new way of scoring needs an engineer: [game modes](kb/game-modes.md).

## 7. Tune rules, physics and feel

| File | Controls | Changes who wins? |
|---|---|---|
| `data/rules/default_rules.tres` | Turns, timer, sudden death, coins | Yes |
| `data/physics/default_physics.tres` | How hits push | Yes |
| `data/feel/default_feel.tres` | Shake, freeze, flashes, words | No |

"Try" is a suggested starting range, not a playtested limit.

| Field | Does | Now | Try | Too high feels like |
|---|---|---|---|---|
| `knockback_bonus` | Strength of every hit | 1.4 | 1 to 2 | Over too quickly |
| `knockback_soft_cap` | Limits the biggest hits | 6.4 | 5 to 9 | One-hit knock-outs |
| `spin_per_speed` | Spin given to the victim | 0.7 | 0.4 to 1.2 | Random |
| `min_separation_speed` | Pens never stick after a hit | 2.2 | 1.5 to 3 | Soft touches explode |
| `turn_time` | Seconds per turn, 0 = no limit | 20 | 15 to 30 | Waiting |
| `no_knockout_turns` | Safe turns at the start of a round | 1 | 0 to 2 | Early shots feel pointless |
| `sudden_death_turn` | Turn when hits start to grow | 10 | 8 to 14 | Rounds drag |
| `rage_per_turn` | Growth per turn | 0.15 | 0.1 to 0.25 | A coin flip |

**Feel only:** open `game/feel/feel_lab.tscn`, press F6, and fire test hits while tuning with F1. Recipes: [audio and feel](kb/audio-and-feel.md).

## 8. Sandbox

`tools/play.sh desk_classic tank needle sandbox`

1. Pick the arena and pens at the top.
2. Press **SWEEP**, **SPEAR** or **HELICOPTER** to set up a typical flick, or use the sliders.
3. Press **FIRE!**. Read the result: speed, distance, spin, hit strength, who fell.
4. Press F1 and change **one** number.
5. Press **REPEAT SHOT**. It fires the same flick again, so you can compare.

**DRAG** switches between shooting and moving pens by hand.

## 9. Check your data

`tools/validate.sh`, or **Validate data** in the dock.

- **ERROR**: must be fixed. Examples: duplicate id, number outside its limits.
- **WARNING**: works, but take a look. Example: missing model.

## 10. Simulate

Bots play many matches and write a report.

1. Run `tools/sim.sh --pens=my_pen,classic,tank --matches=20`, or use the dock.
2. Open `tools/sim/results/summary.md`.
3. Read **Flags** first: plain-language warnings.
4. Then **Overall win rate per pen** and **Pace**.

| Number | Healthy | If not |
|---|---|---|
| Win rate | 45 to 55% | Change one stat of one pen |
| Turns per round | 5 to 12 | Too short: lower `knockback_bonus`. Too long: raise it |
| Self ring-outs | under 10% | Raise the pen's `linear_damp` |
| First shooter wins | 40 to 60% | Move the start positions |
| Stalled matches | 0 | Tell an engineer |

- Few matches means luck: with 20 per seat, a win rate can be off by 15 points. Use `--matches=100` before you decide.
- Other options: `--arena=all`, `--bot=hard`, `--mode=knockout_rush`, `--out=<folder>` to keep an older report.
- Bots are not people. The report finds pens that are too strong. Only playtests find what is fun.

## 11. Worked example: a heavy pen in 15 minutes

Goal: "Brick", heavier than Big Chonk, but clumsy.

| Minute | Do |
|---|---|
| 0 | `tools/new_pen.sh brick tank` |
| 1 | Open the new file in `data/pens/`. Set `mass` 3.0, `resistance` 1.4, `max_launch_speed` 9.5, `flick_spin` 8 |
| 3 | `tools/validate.sh`. It must report 0 errors |
| 4 | `tools/play.sh desk_classic brick classic sandbox`. Fire a full-power SWEEP. If it cannot reach the other pen, raise `max_launch_speed` |
| 7 | Switch shooter and hit Brick. It should barely move. Press F1, adjust `resistance`, REPEAT SHOT, then SAVE |
| 10 | `tools/sim.sh --pens=brick,classic,needle --matches=20` |
| 13 | Read the flags. If Brick wins too often, lower **one** number, `resistance` first, and simulate again |
| 15 | Play a match against the bot. If it is fair but dull, change its role, not only its numbers |

Not keeping it? Delete the new file in `data/pens/`.
