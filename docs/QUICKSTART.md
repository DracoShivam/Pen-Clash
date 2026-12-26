# Quickstart

For a developer new to Godot and to this project. After this page, read [CODEBASE.md](CODEBASE.md).

## 1. Install

| Tool | Needed for |
|---|---|
| Godot 4.8 | Everything |
| Python 3 | The backend; regenerating sounds (also needs `numpy`) |
| Blender 5.3 | Only regenerating 3D models |

All scripts start Godot through `tools/gd.sh`. Tell it where Godot is:

```bash
export GODOT_BIN=/path/to/Godot.app/Contents/MacOS/Godot   # macOS; on Linux, the binary itself
tools/import.sh        # once after cloning: imports assets, registers classes
```

## 2. Run

| Task | Command |
|---|---|
| Open the editor (F5 plays) | `tools/gd.sh --editor` |
| Play from the main menu | `tools/gd.sh` |
| Jump into a match: arena, P1 pen, P2 pen, mode | `tools/play.sh desk_classic tank needle bot` |
| Two players, one device | `tools/play.sh desk_classic tank needle hotseat` |
| Another game mode | `tools/gd.sh -- --quick --arena=coaster --p1=tank --p2=needle --game-mode=knockout_rush` |
| Sandbox: no turns, free shooting | `tools/play.sh desk_classic tank needle sandbox` |

Arguments after `--` go to the game, not to Godot. Press **F1** in a match to open the tuning panel and change values live.

## 3. Check your work

| Task | Command |
|---|---|
| Normal tests | `tools/test.sh` |
| Tests whose file name contains a word | `tools/test.sh physics` |
| Long sweeps and random-input tests in `tests/slow/` | `tools/test.sh slow` |
| Both | `tools/test.sh all` |
| Validate the files in `data/` | `tools/validate.sh` |
| Balance report, bots against bots | `tools/sim.sh --matches=20 --pens=classic,tank` |

The report goes to `tools/sim/results/summary.md`. Use a filter while working, and run the normal tests before you hand in.

## 4. Multiplayer and backend

| Task | Command |
|---|---|
| Two game windows, one machine | `tools/gd.sh -- --host --auto-ready`, then `tools/gd.sh -- --join=127.0.0.1 --auto-ready` |
| Dedicated server (no window) | `server/run_server.sh 7777` |
| Network self-test: server and two bots | `server/net_selftest.sh` |
| Server crash and shutdown cases (a few minutes) | `server/tests/edge_suite.sh` |
| Browser build, local only | `tools/export_web.sh --serve` |
| Backend: install, run, test | `server/backend/run.sh setup`, then `run.sh dev` or `run.sh test` |

The backend serves its API docs at `http://127.0.0.1:8000/docs`. The game does not use the backend yet.

## 5. Where things live

```
data/              pens, arenas, skins, rules, feel: values, no code
game/core/         rules, physics, bots; runs without a screen
game/match_view/   camera, touch input, HUD
game/feel/         shake, effects, sound
game/app, ui, meta screens, save file, store
game/net/          multiplayer
game/devtools/     tuning panel, sandbox
assets/            models, shaders, audio, style.gd
server/            dedicated server, backend
tests/, tools/     tests, command-line scripts
```

## 6. Five rules

1. Modules talk through signals on `Events`. (A signal is Godot's event: one side emits, others listen.)
2. Tunable values go in Resources (`.tres` data files) in `data/`, not in code.
3. Colours come from `Style` (`assets/style/style.gd`). Never type a colour.
4. `game/core` never calls UI, view, feel or audio.
5. Run `tools/import.sh` after adding a script with `class_name`, or an asset.

## 7. Your first change

Goal: replace a hard-coded number with a pen stat, and show it on the pen card. Today `PenDef.launch_spin()` gives a weak flick half of its spin, written as `0.5`.

1. `game/core/defs/pen_def.gd`: in the "Launch" group add
   ```gdscript
   ## Share of full spin that the weakest flick still gives.
   @export_range(0.0, 1.0, 0.05) var min_spin_share: float = 0.5
   ```
2. Same file, `launch_spin()`: replace `0.5` with `min_spin_share`.
3. `data/pens/06_spinner.tres`: open it in the editor and set the new field to 0.8.
4. `game/ui/widgets/pen_stats.gd`: add `"CONTROL": &"min_spin_share",` to `STATS`. The card draws one bar per entry.
5. `tests/test_physics_pens.gd`: add a test
   ```gdscript
   func test_min_spin_share() -> void:
   	var pen := PenDef.new()
   	pen.min_spin_share = 0.8
   	check_near(pen.launch_spin(0.0, 1.0), pen.flick_spin * 0.8)
   ```
6. Run `tools/validate.sh`, `tools/test.sh physics`, then look at it: `tools/gd.sh -- --screen=pen_select`.

The tuning panel shows the new field by itself.
