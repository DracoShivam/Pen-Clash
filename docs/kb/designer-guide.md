# Designer guide

For game designers. No coding needed. Every step uses the Godot inspector, the in-game tuning panel, or one short command.

All commands are typed in a terminal opened in the project folder.

- [Run the game](#run-the-game)
- [Change a number and feel it](#change-a-number-and-feel-it)
- [Make a pen](#make-a-pen)
- [Make a skin](#make-a-skin)
- [Make a cosmetic](#make-a-cosmetic)
- [Build an arena](#build-an-arena)
- [Make a mode variant](#make-a-mode-variant)
- [Tune physics, rules and feel](#tune-physics-rules-and-feel)
- [The sandbox](#the-sandbox)
- [The Feel Lab](#the-feel-lab)
- [Run simulations](#run-simulations)
- [Check your data](#check-your-data)
- [Worked example: a new heavy pen in 15 minutes](#worked-example-a-new-heavy-pen-in-15-minutes)

## Run the game

| You want | Do this |
|---|---|
| The whole game | Open the project in Godot and press F5 |
| One matchup, right now | `tools/play.sh desk_classic tank needle bot` |
| Two people, one device | `tools/play.sh desk_classic tank needle hotseat` |
| Free practice, no turns | `tools/play.sh desk_classic tank needle sandbox` |
| The same from the editor | "Pen Fight" dock, **Play a matchup**, press **Play** |

The order is arena, player 1 pen, player 2 pen, mode. Type `-` for anything you do not care about.

- Pens: `classic`, `tank`, `needle`, `lancer`, `bouncer`, `spinner`
- Arenas: `desk_classic`, `coaster`, `clutter`, `the_plank`, `big_league`

If the command cannot find Godot, see the [README](../../README.md#run-it).

## Change a number and feel it

1. Start a match with `tools/play.sh`.
2. Press **F1** (or tap with four fingers on a phone running a test build).
3. Pick a tab: Physics, Rules, Feel, or any pen.
4. Move a slider. The change applies at once.
5. Tap a field's name to read what it does.

| Button | What it does |
|---|---|
| SAVE | Writes the values to the project file. On a phone it saves on that phone only |
| RESET | Goes back to the saved file |
| DIFF | Lists what you changed |
| COPY JSON | Copies the values as text you can paste to a teammate |
| RESTART | Puts the pens back, or restarts the match |
| +1000 | Adds 1000 test coins |
| HITSTOP, SHAKE | Switch those effects on or off quickly |
| Speed slider | Slows down or speeds up the whole game |

New fields added by programmers appear here by themselves.

## Make a pen

1. In the "Pen Fight" dock, find **New pen**. Type an id (lowercase, no spaces) and a name, pick a pen to copy, press **Create pen**.
   Terminal version: `tools/new_pen.sh my_pen tank`
2. The new file opens in the inspector. It lives in `data/pens/`.
3. Change the numbers. Every field is explained in the [tuning reference](tuning-reference.md#pendef).
4. Play it: `tools/play.sh desk_classic my_pen classic`

The game finds the file by itself. The number at the start of the file name sets the order in menus. A copied pen keeps the model and skins of the original until you change them.

**What makes a pen feel like its class**

| You want | Raise | Lower |
|---|---|---|
| Hard to move | `mass`, `resistance` | |
| Fast and far | `max_launch_speed` | `linear_damp` |
| Helicopter sweeps | `flick_spin`, `spin_on_hit`, `length` | `spin_speed_cost`, `angular_damp` |
| Big hits from any side | `power` | |
| A rare, deadly spear | `tip_bonus` | `power` |
| Ploughs on after a hit | `recoil_keep` | |
| Bank shots | `bounce` | |

Most hits are side-on or spinning, so `power` and spin matter in every match. `tip_bonus` only matters when the pen slides end-first.

## Make a skin

1. In the FileSystem panel, right-click any file in `data/skins/` and choose **Duplicate**.
2. Give it a new `id` and name, then choose three colours: `primary` (body), `secondary` (caps, grips), `accent` (small details). Stay close to the game palette in [STYLE.md](../STYLE.md).
3. Open the pen in `data/pens/` and add your skin to its `skins` list. A skin that is not on a pen's list never shows up for that pen.
4. Set the price, or tick `unlocked_by_default` to make it free.

## Make a cosmetic

Cosmetics change trails, hit effects, idle animations, ring-out effects and victory poses. They never change strength. Duplicate a file in `data/cosmetics/`, give it a new id and change its settings. The full steps are in [cosmetics](cosmetics.md).

## Build an arena

1. Dock, **New arena**, or `tools/new_arena.sh my_table desk_classic`. The file lives in `data/arenas/`.
2. **Table:** choose rectangle or round and set the size. X is width, Y is depth. For round tables only the first number counts.
3. **Glide:** `glide_mult` below 1 is slippery, above 1 is sticky.
4. **Starts:** `spawn_positions` holds one spot per player. Player 1 starts at the positive end, player 2 at the negative end. To stay fair, keep the first number and flip the sign of the second: `(-0.9, 2.3)` and `(-0.9, -2.3)`.
   - `spawn_yaws_deg` sets how each pen lies, in degrees. Use an angle for player 1 and 180 minus that angle for player 2, for example 35 and 145. Diagonal starts give the best openings.
5. **Props:** add entries to `obstacles`. For each, choose a scene from `assets/props/`, a position, a turn and a scale.
   - `pushable` off = bolted down, acts as a wall.
   - `pushable` on = can be knocked around. `mass` sets how hard that is.
   - Props available: book, eraser, mug, sharpener, ruler, sticky_notes, tape_roll, pencil_cup.
6. **Fairness:** for every prop, put a matching one on the other half of the table, or keep it on the middle line.
7. Test: `tools/play.sh my_table classic classic hotseat`, then [check your data](#check-your-data).

## Make a mode variant

1. Duplicate a file in `data/modes/` and give it a new `id`, name and description.
2. For a Knockout Rush variant, change `time_limit`, `max_turns` or `respawn_delay`.
3. To change other rules, fill in `rules_override`. It replaces **all** normal rules for that mode, so later changes to `default_rules.tres` will not reach it.
4. The mode appears on the arena screen. A mode with a new way of scoring needs an engineer.

## Tune physics, rules and feel

| File | Decides | Changes who wins? |
|---|---|---|
| `data/physics/default_physics.tres` | How hard hits shove | Yes |
| `data/rules/default_rules.tres` | Turns, timer, reposition, sudden death, coins | Yes |
| `data/feel/default_feel.tres` | Shake, freeze, flashes, words, vibration | No |

The most useful knobs, with starting suggestions. Allowed limits for every field are in the [tuning reference](tuning-reference.md).

| Field | What it does | Try | Too high feels like |
|---|---|---|---|
| `knockback_bonus` | Overall oomph of every hit | 1.0 to 2.0 | Rounds end on the first touch |
| `knockback_soft_cap` | Limits the very biggest hits | 5 to 9 | One-hit knock-outs from anywhere |
| `spin_per_speed` | Spin a victim picks up | 0.4 to 1.2 | Pens spin wildly and unpredictably |
| `min_separation_speed` | Pens always part at least this fast | 1.5 to 3 | Soft touches look like explosions |
| `unstick_gap`, `unstick_push_speed` | Stops pens resting together | 0.1 to 0.3, 1 to 2.5 | Pens twitch apart after every shot |
| `stop_brake` | Ends the slow crawl at the end of a slide | 0.5 to 1.5 | Pens stop dead |
| `ring_out_push` | Shove off the edge | 2 to 5 | Falling pens fly sideways |
| `turn_time` | Seconds per turn, 0 = no limit | 15 to 30 | Waiting |
| `attacks_between_repositions` | Attacks needed before moving again | 1 to 2 | Players feel trapped |
| `no_knockout_turns` | Opening turns where nobody can be knocked out | 0 to 2 | Early shots feel pointless |
| `sudden_death_turn` | When hits start growing | 8 to 14 | Slow rounds drag on |
| `rage_per_turn` | How fast they grow | 0.1 to 0.25 | A coin flip |

These ranges are the reviewer's starting suggestions, not playtested limits. For feel recipes such as "make hits heavier", see [audio and feel](audio-and-feel.md).

## The sandbox

`tools/play.sh desk_classic tank needle sandbox`

- Pick the arena and both pens from the dropdowns.
- Set the shot with the sliders, or drag from a pen and let go. The **DRAG** button switches between shooting and moving.
- After each shot you see launch speed, distance, hit strength, how far the victim flew and whether it fell off.
- **SWEEP**, **SPEAR** and **HELICOPTER** set up the three typical flicks for you.
- **REPEAT SHOT** fires exactly the same shot again. Change one number between two repeats to compare.

## The Feel Lab

Open `game/feel/feel_lab.tscn` and press F6. Buttons fire a weak, medium, strong, spear, prop, launch or ring-out effect without playing a match. Press F1 to tune while you watch.

## Run simulations

Bots play each other many times and a report tells you which pens are too strong.

1. Dock: set the matches and arena, press **Run simulation**.
   Terminal: `tools/sim.sh --matches=50 --pens=classic,tank`
2. Open `tools/sim/results/summary.md` (the dock opens it for you).
3. Read the **Flags** first. They are in plain language.

| Number | Healthy |
|---|---|
| Win rate of a matchup | 45 to 55% |
| Turns per round | 5 to 12 |
| Pens knocking themselves off | under 10% |
| First shooter wins | 40 to 60% |

With 20 matches per seat, luck alone can move a win rate by about 15 points. Use `--matches=100` before acting on a small difference. More options: [tools/sim/README.md](../../tools/sim/README.md).

Bots do not bluff or plan bank shots. Use the simulator to find pens that are clearly too strong, and playtests to find out what is fun.

## Check your data

Dock, **Validate data**, or `tools/validate.sh`. It finds duplicate ids, numbers outside their limits, blocked start positions and missing models. **ERROR** must be fixed. **WARNING** means take a look.

## Worked example: a new heavy pen in 15 minutes

Goal: "Brick", even heavier than Big Chonk, but clumsy.

1. **Minute 0.** `tools/new_pen.sh brick tank`
2. **Minute 1.** Open the new file in `data/pens/`. Set `mass` 3.0 and raise `resistance` a little. Then lower `max_launch_speed` and `flick_spin` a little, so it pays for its weight.
3. **Minute 3.** `tools/validate.sh` should report 0 errors.
4. **Minute 4.** `tools/play.sh desk_classic brick classic sandbox`. Fire at full power. Can it reach the other pen? If not, raise `max_launch_speed`.
5. **Minute 7.** Swap shooters and hit Brick with the Classic. It should barely move. Adjust `resistance` with F1, use REPEAT SHOT to compare, then SAVE.
6. **Minute 10.** `tools/sim.sh --pens=brick,classic,needle --matches=20`
7. **Minute 13.** Read the flags. If Brick wins too often, lower **one** number (start with `resistance`) and run again.
8. **Minute 15.** Play one real match against the bot. If it is fair but dull, change its role, not only its numbers.
