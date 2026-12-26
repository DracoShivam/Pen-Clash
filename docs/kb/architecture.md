# Architecture

For engineers. Godot 4.8, GDScript, Jolt physics at 120 ticks per second, Mobile renderer. The contract is [DESIGN.md](../DESIGN.md).

## Modules

| Folder | Job | May depend on |
|---|---|---|
| `game/core/defs` | Resource types designers edit | nothing |
| `game/core/services` | `Events`, `Config`, `Catalog` autoloads | defs |
| `game/core/physics` | Pens, arena, impacts, separation | defs, services |
| `game/core/match` | Turn state machine and rules | physics |
| `game/core/match/modes` | Game modes: who scores, when it ends | match |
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

## Game modes
`MatchController` runs the turns. A `GameMode` object decides who scores, when a round or match ends, who plays next, and what the HUD calls it. Each mode is a script plus a `GameModeDef` file in `data/modes/`, found by `Catalog`. Shipped: Duel (`duel_mode.gd`) and Knockout Rush (`knockout_rush_mode.gd`). Modes run on the host; clients only use the on-screen functions, fed by `get_sync_state()`.

Two similar names: `MatchConfig.mode` says who is playing where (`bot`, `hotseat`, `lan_host`...). `MatchConfig.game_mode` says which game they play.

## Cosmetics
A `Loadout` is a skin plus at most one `CosmeticDef` per slot. It travels in `MatchConfig.loadouts` as plain ids. Only presentation code reads it, so a cosmetic can never affect a result. Details: [cosmetics](cosmetics.md).

## Commands
`TurnCommand` is an ATTACK (`yaw` = flick direction, `power01`, `spin` = flick point, -1 tail to 1 tip) or a REPOSITION (`position`). Everything goes through `MatchController.submit_command()`, which returns `false` for an illegal move. `validate_command()` returns the reason. On a network client `submit_command()` only emits `command_requested`.

## Tuning
`Config` loads physics, rules and feel once and holds live copies. Edits emit `Events.tuning_changed`; pens then refresh themselves. `Config.apply_overrides()` accepts `{"rules": {...}, "physics": {...}, "feel": {...}}` and is the remote-config seam.

## Headless
`Config.is_headless()` is true on servers, in tests and in the simulator. Anything visual or audible must do nothing then. The simulator uses `--fixed-fps 15`, which gives 8 physics steps per frame while each step stays 1/120 s.

## Extending

**A new input source.** Extend `PlayerController`, override `begin_turn()` and `end_turn()`, and call `match_controller.submit_command()`. Add a kind to `MatchConfig` and a branch in `MatchController._create_controller()`.

**A new game mode.** Extend `GameMode`, override what differs, and add a `GameModeDef` file in `data/modes/`. For a variant that only changes numbers, copy a mode file and fill in `rules_override`. Only two players are supported; the comment at the top of `game_mode.gd` lists what stands in the way.

**A new cosmetic style.** See [cosmetics](cosmetics.md).

**A new pen ability.** Prefer an exported number on `PenDef` used in `ImpactSolver` or `PenBody.launch()`. The tuning panel and validator pick it up automatically. A scripted ability system does not exist yet; if you add one, run it on the host only and send its effects as events.

**A new event.** Add the signal to `events.gd`. If clients need it, add it to `RELAYED_EVENTS` in `match_net_sync.gd`.
