# Architecture

For engineers. Godot 4.8, GDScript, Jolt physics at 120 ticks per second, Mobile renderer. The contract is [DESIGN.md](../DESIGN.md).

## Modules

| Folder | Job | May depend on |
|---|---|---|
| `game/core/defs` | Resource types designers edit | nothing |
| `game/core/services` | `Events`, `Config`, `Catalog` autoloads | defs |
| `game/core/physics` | Pens, arena, impacts, separation | defs, services |
| `game/core/match` | Turn state machine and rules | physics |
| `game/core/bot` | Bot decisions | match |
| `game/match_view` | Camera, touch, HUD | core, Style |
| `game/feel` | Shake, freeze, VFX, audio | Events, Config |
| `game/app`, `game/ui`, `game/meta` | Screens, save, store | core |
| `game/net` | Sessions and match sync | core |
| `game/backend` | Client for the online backend. Not used by the game yet | services |
| `server/` | Dedicated game server and `backend/` | net |
| `game/devtools`, `addons/penfight_tools` | Designer tools | all |
| `data/` | All tunable content | |

**Main rule:** `game/core` never refers to feel, UI, audio or view. It emits on `Events`. One known exception: `PenBody` builds its own visual and uses `Style` for the fallback colour, skipped when headless.

## Data flow

```mermaid
flowchart LR
  T[Touch] --> H[HumanController]
  B[BotBrain] --> BC[BotController]
  N[Network] --> R[RemoteController]
  H & BC & R -->|TurnCommand| M[MatchController]
  M -->|TurnRules.validate| M
  M -->|launch / place| P[PenBody + ImpactSolver]
  P --> E((Events))
  M --> E
  E --> F[Feel and Audio]
  E --> U[HUD and camera]
  E --> S[Network sync]
```

## Match states

```mermaid
stateDiagram-v2
  [*] --> IDLE
  IDLE --> INTRO: start()
  INTRO --> AIMING: intro_time
  AIMING --> AIMING: reposition
  AIMING --> RESOLVING: attack or timeout
  RESOLVING --> AIMING: pens settled, or rescued on a protected turn
  RESOLVING --> ROUND_END: a pen is out
  ROUND_END --> INTRO: next round
  ROUND_END --> MATCH_END: enough wins
```

All match timing runs in `_physics_process`, so results do not depend on frame rate. `TurnRules` holds the rules as pure functions.

## Commands
`TurnCommand` is an ATTACK (`yaw` = flick direction, `power01`, `spin` = flick point, -1 tail to 1 tip) or a REPOSITION (`position`). Everything goes through `MatchController.submit_command()`, which returns `false` for an illegal move. `validate_command()` returns the reason. On a network client `submit_command()` only emits `command_requested`.

## Tuning
`Config` loads physics, rules and feel once and holds live copies. Edits emit `Events.tuning_changed`; pens then refresh themselves. `Config.apply_overrides()` accepts `{"rules": {...}, "physics": {...}, "feel": {...}}` and is the remote-config seam.

## Headless
`Config.is_headless()` is true on servers, in tests and in the simulator. Anything visual or audible must do nothing then. The simulator uses `--fixed-fps 15`, which gives 8 physics steps per frame while each step stays 1/120 s.

## Extending

**A new input source.** Extend `PlayerController`, override `begin_turn()` and `end_turn()`, and call `match_controller.submit_command()`. Add a kind to `MatchConfig` and a branch in `MatchController._create_controller()`.

**A new game mode.** Build a `MatchConfig` with your own `rules`, `physics` or `controllers`, and call `App.start_match(config)`. Only 1v1 is supported: `PLAYER_COUNT` is 2 and several functions assume it.

**A new pen ability.** Prefer an exported number on `PenDef` used in `ImpactSolver` or `PenBody.launch()`. The tuning panel and validator pick it up automatically. A scripted ability system does not exist yet; if you add one, run it on the host only and send its effects as events.

**A new event.** Add the signal to `events.gd`. If clients need it, add it to `RELAYED_EVENTS` in `match_net_sync.gd`.
