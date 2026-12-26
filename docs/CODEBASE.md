# Codebase tour

For a developer who has done the [Quickstart](QUICKSTART.md). Rules every module follows: [DESIGN.md](DESIGN.md).

## From launch to match end

1. Godot starts the **autoloads**: scripts that always run and are reachable by name. The list is in `project.godot`.
2. `game/app/boot.gd` reads the command line and opens the main menu, a quick match or the server.
3. The menu screens in `game/ui/screens/` collect the choices. `App.make_config()` puts them in a `MatchConfig`.
4. `App.start_match(config)` stores it in `App.pending_config` and opens `game/match_view/match.tscn`.
5. `match_root.gd` creates a `MatchController` and calls `setup(config)`. That builds the arena, one `PenBody` per player, one controller per player, and the `GameMode`.
6. `match_root.gd` connects camera, input and HUD, then calls `start()`.
7. On each turn `MatchController` calls `begin_turn()` on that player's controller: human, bot or remote.
8. The controller answers with a `TurnCommand` (a flick or a reposition) through `submit_command()`.
9. `TurnRules` checks it. A flick calls `PenBody.launch()`.
10. Physics runs. When pens touch, `ImpactSolver` adds the arcade knockback and emits `Events.impact`.
11. Listeners react: `Feel` shakes and freezes, `Audio` plays, the HUD updates, the network host forwards the event.
12. When the pens rest, the next turn starts. If a pen went over the edge, the `GameMode` decides whether the round or match is over.
13. `Events.match_ended` is emitted. The HUD shows the result, and `match_root.gd` pays the coins.

## Match states

```
IDLE -> INTRO -> AIMING -> RESOLVING -> ROUND_END -> MATCH_END
          ^        ^           |            |
          |        +-- rest ---+            |
          +----------- next round ----------+
```

AIMING waits for a command. RESOLVING waits for the pens to rest.

## Modules

**Data types** (`game/core/defs/`): the Resource classes designers fill in.
- Key files: `pen_def.gd`, `match_rules.gd`, `physics_tuning.gd`
- Never: hold game logic beyond small formulas on their own fields.

**Physics** (`game/core/physics/`): moving and colliding pens.
- Key files: `pen_body.gd`, `impact_solver.gd`, `arena.gd`
- Never: know about turns or scores.

**Match** (`game/core/match/`): turns, rules, scoring.
- Key files: `match_controller.gd`, `turn_rules.gd`, `modes/game_mode.gd`
- Never: read input or show anything.

**Bot** (`game/core/bot/`): chooses a command for a computer player.
- Key files: `bot_brain.gd`, `bot_controller.gd`
- Never: bypass `submit_command()`.

**Match view** (`game/match_view/`): camera, touch, HUD.
- Key files: `match_root.gd`, `turn_input.gd`, `match_hud.gd`, `camera_rig.gd`
- Never: decide a rule. Ask `MatchController`.

**Feel** (`game/feel/`): everything that makes a hit look and sound big.
- Key files: `feel_director.gd`, `audio_director.gd`, `time_dilator.gd`, `vfx/vfx_stage.gd`
- Never: change who wins.

**App, UI, meta** (`game/app/`, `game/ui/`, `game/meta/`): screens, save file, store.
- Key files: `app.gd`, `ui/widgets/ui_kit.gd`, `save_game.gd`, `store.gd`
- Never: use default Godot styling, or write the save file outside `SaveGame`.

**Network** (`game/net/`): sessions and match mirroring.
- Key files: `net_session.gd`, `match_net_host.gd`, `match_net_client.gd`, `net_protocol.gd`
- Never: trust a value sent by a client.

**Dev tools** (`game/devtools/`): tuning panel, sandbox, data validator.
- Key files: `tuning_panel.gd`, `sandbox.gd`, `data_validator.gd`
- Never: be needed by the game itself.

**Server** (`server/`): the dedicated game server, and a separate FastAPI (Python) service in `server/backend/`.
- Key files: `server_main.gd`, `backend/app/main.py`, `backend/app/services/`
- Never: put gameplay in the backend.

## Multiplayer in eight lines

1. One device is the **host**. Only the host runs rules and physics.
2. A host is a player's phone, or a **dedicated server**: the same project without a window.
3. Every device opens the same match. On a client, `MatchConfig.authoritative` is false.
4. On a client, `submit_command()` emits `command_requested`, and the command goes to the host.
5. The host checks seat, turn and values, then plays the command.
6. The host sends events, match state and about 30 position updates per second.
7. Client pens are **puppets**: they move to the received positions, without physics of their own.
8. The client emits the host's events on its own `Events`, so HUD, feel and audio need no network code.

Browsers cannot host LAN games, so the web build hides that button. Details: [server/README.md](../server/README.md).

## Where data comes from

| Autoload | Holds |
|---|---|
| `Catalog` | Every pen, arena, skin, bot, mode and cosmetic file in `data/`. A new file is found by itself |
| `Config` | Live copies of rules, physics and feel, plus the command-line arguments |
| `SaveGame` | Coins, owned items, loadout, settings. Stored in `user://save.json`, Godot's per-user folder |

## Debugging

| Need | Use |
|---|---|
| Errors and `print()` | The terminal that started `tools/gd.sh`, or the editor's Output panel |
| Repeat one shot | Sandbox, REPEAT SHOT button |
| Test effects without a match | `tools/gd.sh res://game/feel/feel_lab.tscn` |
| A screenshot | `tools/shot.sh "--quick --p1=tank" /tmp/match.png` |
| Slow motion | F1, speed slider |
| Many matches quickly | `tools/sim.sh` |
| Network log lines | Add `--net-log` to a client. A server always logs |
| A bad connection | Add `--net-lag-ms=120 --net-loss=5` to a joining client |

## Pitfalls

- **"Class not found" after adding a script.** Godot caches `class_name` entries. Run `tools/import.sh`.
- **Autoload and class names clash.** An autoload is already global, so its script has no `class_name`. Never name a class `App`, `Net`, `Feel` and so on.
- **Code that breaks tests or the server.** Those run headless (no window). Guard visuals with `if Config.is_headless(): return`.
- **Timers that run slow.** A hit briefly lowers `Engine.time_scale` (hit-stop). For real-time waits use `get_tree().create_timer(seconds, true, false, true)`.
- **Rules in `_process`.** It runs once per drawn frame. Gameplay belongs in `_physics_process`, which runs 120 times per second.
- **Edits to `Config.rules` that vanish.** `Config` holds copies. Save from the tuning panel, or edit the `.tres` file.
- **Reordered enums.** `.tres` files store enum values as numbers. Add new values at the end.

## Terms

| Term | Meaning |
|---|---|
| Resource | A Godot data object saved in a `.tres` file |
| Scene | A saved tree of nodes, `.tscn` |
| Seat | Player slot: 0 (P1) or 1 (P2) |
| Yaw | Rotation around the vertical axis, in radians |
| Flick point | Where the pen is hit: -1 tail, 0 middle, 1 tip. Stored as `TurnCommand.spin` |
| Settled | Slow enough, for long enough, to count as stopped |
| Ring out | A pen's centre crossed the table edge |
| Rage | The knockback multiplier in sudden death |
| Loadout | The skin and cosmetics a pen wears |
| Host | The device whose result counts |
