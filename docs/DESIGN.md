# Pen Fight - Design & Architecture Contract

Date: 2026-12-26. Engine: Godot 4.8 (GDScript, Jolt 3D physics, Mobile renderer). Target: phones, portrait.
This file is the single source of truth for everyone building the game. If code and this file disagree, fix one of them.

## 1. The game

Turn-based 1v1 tabletop pen duel, seen from behind/above your own pen (third-person, not top-down).
On your turn you do ONE of:

- **Attack (the flick)** - like real pen fight: the pen lies where and how it lies, and you FLICK it. Three choices, in any order: (1) **flick point**: which part of the pen your finger hits, anywhere from the tail end through the middle to the tip end; (2) **flick direction**: orbit the camera around your pen, any direction, 360 degrees; (3) **power**: pull back like a bow. The pen does NOT turn to face the direction. A middle flick slides it flat (a wide sweep if side-on, a narrow spear if end-on). A flick near an end sends it spinning across the table like a helicopter blade, trading some distance for spin. Spinning, tumbling pens are the signature look: two flat slabs sliding into each other is the failure case. Hits are resolved from the speed of the actual contact point, so a spinning pen's far end whacks hard. End-first spear hits are the rare speciality (`PenDef.tip_bonus`).
- **Reposition** - pick the pen up and put it anywhere legal on the table, keeping its facing (facing matters: it decides whether your next flick is a sweep or a spear). Never two turns in a row (`MatchRules.attacks_between_repositions`).

A pen that leaves the table loses the round. Exception (**opening protection**): nobody can be knocked out during the first turn of a round (`MatchRules.no_knockout_turns`, default 1). A pen that goes over the edge on a protected turn, whoever it belongs to, is put back on the table just inside the edge where it left, keeping its facing, and play continues. Best of 3 rounds (configurable). From turn 10 "sudden death" ramps knockback every turn so no match stalls.

**Feel pillar: arcade oomph, not realism.** Big knockback, hit-stop, screen shake, impact frames, comic popups, punchy sound. All of it configurable. Pens must never end up glued together: bonus knockback, forced separation speed, and an un-stick nudge at rest.

**Art pillar:** loud street-arcade cel-shaded look (thick ink outlines, flat saturated colour, halftone shading, graffiti/sticker UI, skewed panels, comic onomatopoeia). Original art only. No realistic materials.

**Audience for the codebase:** game designers first. Every balance/feel value is an exported, commented, ranged field on a Resource in `res://data/`. No magic numbers in logic code.

### Approaches considered
1. **Data-driven Resources + command-based match + arcade layer over Jolt rigid bodies** (chosen). Designers get inspector-editable `.tres`; every input source (touch, bot, network) emits the same `TurnCommand`; physics stays simple while an arcade layer adds knockback/anti-stick.
2. Fully custom kinematic "fake physics". Deterministic and net-friendly, but far more code and loses free tumbling/falling drama.
3. Pure Jolt simulation with tuned materials. Least code, but this is exactly what felt wrong in the reference video (sticking, weak hits).

### Multiplayer model
Host-authoritative. Clients send `TurnCommand`s; the host (a player's phone on LAN, or the headless dedicated server) validates, simulates, and streams pen transforms + gameplay events. Clients run pens as puppets. Jolt is not cross-device deterministic, so we never rely on lockstep. Dedicated server = same project run with `--headless -- --server`.

### Monetization readiness (no real purchases yet)
Pens, skins and arenas carry `unlocked_by_default`, `price_coins`, `price_gems`, `rarity`. `SaveGame` stores wallet + ownership. `Store` talks to a swappable `StoreProvider` (mock now; Play Billing / StoreKit later). Match rewards pay soft currency. `Events.analytics_event` is the analytics seam. `Config.apply_overrides()` is the remote-config seam.

## 2. World conventions (do not deviate)

- 1 unit is about 10 cm. Table top is the plane **y = 0**, centred on the origin. X = width, Z = depth. Default table 7 x 10.
- Player 0 spawns at +Z facing -Z; player 1 mirrors. Player indices are 0 and 1 everywhere (UI shows "P1"/"P2").
- A pen lies along its local Z axis; **tip = local -Z = forward**. A yaw is a rotation about +Y in radians; its direction = `Vector3.FORWARD.rotated(Vector3.UP, yaw)`. A pen's FACING yaw (`PenBody.get_yaw()`) and a flick's DIRECTION yaw (`TurnCommand.yaw`) are independent.
- Pen visual scenes are authored at true size (length = `PenDef.length`), centred on the origin, axis on y = 0.
- Physics layers: 1 table, 2 pens, 3 props, 4 floor. Physics tick 120 Hz. Gravity 32.
- GDScript: static typing everywhere, tabs, `class_name` for shared types, `##` doc comments on every exported field and public method written for a designer to read. No `class_name` equal to an autoload name.
- Cross-module talk goes through the `Events` autoload. `game/core` must never reference feel, UI, audio or view code.
- Headless must work: anything visual/audio checks `Config.is_headless()` and no-ops.

## 3. Folder ownership

| Path | Owner | Contents |
|---|---|---|
| `game/core/defs`, `game/core/services`, `tests/run_tests.gd`, `tools/*.sh`, `project.godot` | lead | Resource types, Events/Config/Catalog, runner |
| `game/core/physics`, `data/pens`, `data/arenas`, `data/physics`, `data/skins` | physics | PenBody, Arena, impact/anti-stick, pen + arena data |
| `game/core/match`, `game/core/bot`, `data/rules`, `data/bots`, `tools/sim` | match | MatchController, TurnRules, bot, simulator |
| `game/match_view`, | view | Camera rig, touch input, HUD, aim preview, match scene |
| `game/feel`, `assets/audio`, `tools/audio`, `data/feel` | feel | FeelDirector, AudioDirector, VFX, synthesized sounds |
| `assets/pens`, `assets/props`, `assets/shaders`, `assets/environment`, `assets/materials`, `tools/blender` | art | Models, toon shaders, prop + backdrop scenes |
| `game/app`, `game/ui`, `game/meta`, `assets/fonts`, `assets/ui`, `data/store` | ui | App flow, menus, theme, save, store |
| `game/net`, `server/` | net | NetSession, match sync, lobby screen, dedicated server |
| `game/devtools`, `addons/penfight_tools`, `tools/validate*` | devtools | Tuning panel, sandbox, editor dock, validators |
| `docs/` | kb | Knowledge base |

Only edit files you own. Need a change elsewhere? Note it in your report. Owners may ADD exported fields to their Resource types (physics: PenDef/ArenaDef/PhysicsTuning; match: MatchRules/BotProfile; feel: FeelConfig) but must not rename or remove existing ones.

## 4. Code contracts

The stub files ARE the contract; read them: `game/core/physics/pen_body.gd`, `arena.gd`, `impact_info.gd`, `game/core/match/match_controller.gd`, `player_controller.gd`, `turn_command.gd`, `match_config.gd`, `game/core/services/events.gd`, `config.gd`, `catalog.gd`, and every file in `game/core/defs/`. Owners fill in the bodies; signatures and signal names stay.

Fixed paths other modules load by string (use `ResourceLoader.exists()` and degrade gracefully if missing):

| Path | Owner | Contract |
|---|---|---|
| `res://game/app/boot.tscn` | ui | Main scene. Reads `Config.args`; handles quick-launch (below) |
| `res://game/match_view/match.tscn` | view | The playable match scene. Reads `App.pending_config: MatchConfig`, creates a `MatchController`, calls `setup()` + `start()`, adds camera/HUD/input. Falls back to a default bot match when `pending_config` is null so the scene runs standalone (F6) |
| `res://game/match_view/human_controller.gd` | view | `class_name HumanController extends PlayerController` |
| `res://game/core/bot/bot_controller.gd` | match | `class_name BotController extends PlayerController`; has `var profile: BotProfile`, `var instant: bool` (no think delay, for sim) |
| `res://game/net/remote_controller.gd` | net | `class_name RemoteController extends PlayerController` |
| `res://game/net/lobby_screen.tscn` | net | LAN host/join screen, opened by the main menu via `App.goto(path)` |
| `res://game/devtools/sandbox.tscn` | devtools | Free-play test bench |
| `res://assets/pens/<id>.tscn` | art | Pen visual. Root script has `apply_skin(skin: SkinDef)`. ids: classic, tank, needle, lancer, bouncer, spinner |
| `res://assets/props/<id>.tscn` | art | Root `RigidBody3D` (layer 3, mask 1+2+3), origin at the prop's base centre. ids: book, eraser, mug, sharpener, ruler, sticky_notes, tape_roll, pencil_cup |
| `res://assets/environment/backdrop_default.tscn` | art | Lights + WorldEnvironment + scenery around/below the table. No camera |
| `res://assets/materials/table_toon.tres` | art | ShaderMaterial; Arena sets shader params `base_color`, `accent_color`, `table_size` (vec2) |
| `res://assets/shaders/toon.gdshader` | art | Generic toon shader, uniform `base_color` |
| `res://assets/fonts/display.ttf`, `body.ttf` | ui | UI fonts; `res://assets/ui/theme.tres` is the shared Theme |

Autoload APIs other modules may call (owners implement exactly these, plus whatever else they need):

- **App** (ui): `var pending_config: MatchConfig`; `start_match(config: MatchConfig)`; `goto_menu()`; `goto(scene_path: String)`; `make_config(mode: StringName, p1_pen: PenDef, p2_pen: PenDef, arena: ArenaDef) -> MatchConfig`.
- **SaveGame** (ui): `get_coins() -> int`; `add_coins(n: int)`; `spend_coins(n: int) -> bool`; `owns(item_id: StringName) -> bool`; `unlock(item_id: StringName)`; `var selected_pen_id: StringName`; `get_setting(key: String, default: Variant) -> Variant`; `set_setting(key, value)`; `save()`.
- **Store** (ui): `try_buy_pen(def: PenDef) -> bool`; `try_buy_skin(...)`; `set_provider(p)`.
- **Feel** (feel): `get_shake_offset() -> Vector3`; `get_shake_roll() -> float` (radians); `get_fov_kick() -> float` (degrees). The view's camera adds these every frame. Everything else Feel does is driven by `Events`.
- **Audio** (feel): `play_sfx(id: StringName, volume_db := 0.0, pitch := 1.0)`; `play_music(id: StringName)`; `stop_music()`; `set_bus_volume(bus: StringName, linear: float)`. Buses: Master, SFX, Music.
- **Net** (net): `host(port := 7777) -> Error`; `join(address: String, port := 7777) -> Error`; `leave()`; `is_active() -> bool`; `is_host() -> bool`; signals `peer_joined`, `connected`, `connection_failed`, `disconnected`. On match start Net adds its own sync node to the match.
- **DevTools** (devtools): `toggle_panel()`; opened by 4-finger tap or F1 in debug builds.

Quick-launch for designers (ui implements in boot, via `Config.get_arg`):
`tools/gd.sh -- --quick --arena=<id> --p1=<pen id> --p2=<pen id> --mode=bot|hotseat|sandbox`

Match flow (match implements): `IDLE -> INTRO -> AIMING -> RESOLVING -> (AIMING | ROUND_END) -> ... -> MATCH_END`.
RESOLVING ends when every pen `is_settled()` for `rules.settle_hold_time`, or a pen is out, or `rules.max_resolve_time` passes. When the turn timer hits 0 the pen auto-fires at `rules.timeout_shot_power`. A reposition ends the turn immediately. After each resolve the un-stick nudge runs before the next AIMING.
On a non-authoritative match `submit_command` only emits `command_requested`; state arrives via `apply_sync_state` and `PenBody.apply_net_state`.

## 5. Pen roster (physics owner authors the numbers; art owner the looks)

| id | Name | Archetype | Fantasy | length | radius |
|---|---|---|---|---|---|
| classic | Classic | Balanced | Everyday ballpoint, does everything OK | 1.5 | 0.10 |
| tank | Big Chonk | Tank | Fat marker: heavy, shrugs off hits, slow, barely spins | 1.4 | 0.20 |
| needle | Needle | Speedster | Tiny fineliner: fastest, spins like a top, gets launched by anything | 1.2 | 0.07 |
| lancer | Lancer | Piercer | Fountain pen: huge end-first spear bonus, weak broadside | 1.6 | 0.10 |
| bouncer | Bouncer | Trickster | Rubbery highlighter: bounces off props, keeps speed after hits | 1.1 | 0.17 |
| spinner | Spinner | Sweeper | Long mechanical pencil: highest flick spin, long reach, wide helicopter sweeps, light | 1.7 | 0.08 |

## 6. Working rules for builders

- Run Godot only through `tools/gd.sh`. After adding scripts with `class_name` or new assets run `tools/import.sh` (lock-protected, safe to call concurrently). Tests: `tools/test.sh [filter]`; test files are `tests/test_<area>_*.gd` extending `TestCase`.
- Other people are editing the same working tree right now. Never revert, reformat or "fix" files you do not own; never run `git` commands that change state (the lead commits).
- Never publish, upload or share anything outside this folder. Downloads of open-licence fonts are allowed; record the licence next to the file.
- Verify before you report: your scripts must load without parse errors under `tools/gd.sh --headless` and your tests must pass. Report honestly what was verified and what was not.
