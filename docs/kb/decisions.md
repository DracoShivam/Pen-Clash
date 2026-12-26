# Decision log

For anyone asking "why is it like this?". Short records: context, options, decision, consequences.
Source of the decisions: `docs/DESIGN.md`, `docs/STYLE.md` and the project owner's answers on 2026-12-26.

## 1. Third-person camera instead of top-down
- **Context:** the reference video (`pen_fight.mp4`) works but feels weak from above.
- **Options:** top-down; third-person behind the pen.
- **Decision:** behind and above your own pen, like a third-person shooter.
- **Consequences:** impacts read as bigger; depth is harder to judge, so the aim preview and edge stripes carry important information.

## 2. Dart aiming with a turn limit (SUPERSEDED by decision 17)
- **Decision at the start of the build:** the pen fires where its tip points and may only swing within a per-pen turn arc.
- **Status:** replaced at 11:22 the same day, before release. The `turn_arc_deg` field is gone. Kept here so old notes make sense.

## 3. Reposition as a turn, never twice in a row
- **Context:** pens got stuck together in the reference game.
- **Decision:** a player may spend a turn moving the pen anywhere legal, with the facing unchanged; an attack is required before the next one. Under the flick model the kept facing decides whether the next flick is a sweep or a spear.
- **Consequences:** always an escape from bad positions. A weak attack followed by a reposition is still legal, so watch reposition rate in simulations.

## 4. Arcade layer over physics
- **Options:** pure Jolt physics; fully custom motion; Jolt plus an arcade layer.
- **Decision:** Jolt plus added knockback, a minimum separation speed and an un-stick nudge.
- **Consequences:** falls and tumbles come free; the arcade numbers must be tuned together with mass.

## 5. Sudden death from turn 10
- **Decision:** knockback grows each turn up to a cap.
- **Consequences:** speeds up contact fights. It does not force contact (see [review log](review-log.md)).

## 6. Everything tunable is a Resource file
- **Options:** JSON or spreadsheets; constants in code; Godot Resources.
- **Decision:** `.tres` files with ranges and tooltips, found automatically by `Catalog`.
- **Consequences:** designers use the inspector with no code. Bulk edits are slower than in a spreadsheet.

## 7. One command for every input source
- **Decision:** touch, bot and network all produce a `TurnCommand` and submit it to the match.
- **Consequences:** rules are checked in one place; bots, simulation and networking need no special cases.

## 8. Host-authoritative networking
- **Options:** lockstep; peer-to-peer trust; host-authoritative.
- **Decision:** the host simulates and streams results, because physics is not identical across devices.
- **Consequences:** a phone host can cheat, so ranked online play needs the dedicated server (see decision 18).

## 9. Dedicated server is the same project run headless
- **Decision:** no separate server codebase. Nothing is deployed yet (owner's instruction).
- **Consequences:** rules can never drift apart; the server carries the whole engine.

## 10. Feel is separate from gameplay
- **Decision:** gameplay emits on `Events`; feel, sound and UI listen. `game/core` never calls them.
- **Consequences:** the game runs headless, and feel can be tuned without touching balance.

## 11. Skins by painted masks
- **Options:** a texture per skin; three masks painted on the model.
- **Decision:** masks for primary, secondary and accent, plus an optional pattern.
- **Consequences:** a skin is a few colours in a file: cheap to make, small to download.

## 12. INK PUNK with one shared style file
- **Decision:** a fixed ten-colour palette and shared proportions in `assets/style/style.gd`. The owner asked for one consistent style across UI, models, gameplay and effects, so an art director reviews everything against `docs/STYLE.md`.
- **Consequences:** one place to retune the look; anything off-palette is a bug.

## 13. Generated models and sounds
- **Decision:** models are scripted through Blender and audio is synthesised with Python.
- **Consequences:** original and reproducible with no licensing questions; polish is limited compared with hand-made assets.

## 14. Portrait orientation
- **Decision:** portrait (owner's choice).
- **Consequences:** one-hand play; narrow horizontal view, so the camera must keep both pens framed.

## 15. Monetization seams, no real purchases
- **Decision:** price fields, wallet and a swappable store provider exist now; real billing comes later.
- **Consequences:** real money needs server-side receipts and accounts first.

## 16. Parallel build against contracts
- **Decision:** ten builders worked at once in separate folders against shared stub files, to fit a two-hour budget.
- **Consequences:** fast, with integration risk where modules meet.

## 17. The flick model (owner change, 2026-12-26 11:22)
- **Context:** the owner clarified that real pen fight is not tip-to-tip. Pens are flicked from the middle or the side, then slide or spin into the opponent. Tip-to-tip flicks are rare. All collisions may happen, but the game must not lean into tip-to-tip.
- **Options:** keep dart aiming (decision 2); let the pen be flicked in any direction while keeping its facing.
- **Decision:** the flick model.
  - The pen keeps its facing. The player orbits the camera to choose any of 360 degrees.
  - Pull sets power. Sliding the pull sideways flicks nearer an end, adding spin at the cost of some speed.
  - Hits use the speed of the point that touches, so a spinning end hits hard.
  - End-first "spear" hits still exist as a rare speciality, rewarded by `tip_bonus`.
- **Contract changes:** `PenDef.turn_arc_deg` removed; `PenDef.flick_spin` and `PenDef.spin_speed_cost` added; `TurnCommand.spin` added; `Events.aim_changed` carries spin.
- **Consequences:** a pen can never be left unable to face its opponent. "Handling" as a class trait is replaced by spin. All balance numbers measured before the change are void.

## 18. Industry-standard server and multiplayer practice (owner request)
- **Context:** the owner asked for good, industry-standard server logic and for multiplayer development principles to be followed.
- **Decision:** two parts. A hardened host-authoritative game server (the Godot project run headless) plays matches; a FastAPI backend in `server/backend/` handles the services around them.
- **Consequences:** two deployables and two languages. Nothing is deployed; see [multiplayer and server](multiplayer-and-server.md) for what exists.
