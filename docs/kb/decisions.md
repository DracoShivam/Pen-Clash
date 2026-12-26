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
  - Pull sets power. An off-centre flick adds spin at the cost of some speed. (The first version set this by sliding the pull sideways; see decision 19.)
  - Hits use the speed of the point that touches, so a spinning end hits hard.
  - End-first "spear" hits still exist as a rare speciality, rewarded by `tip_bonus`.
- **Contract changes:** `PenDef.turn_arc_deg` removed; `PenDef.flick_spin` and `PenDef.spin_speed_cost` added; `TurnCommand.spin` added; `Events.aim_changed` carries spin.
- **Consequences:** a pen can never be left unable to face its opponent. "Handling" as a class trait is replaced by spin. All balance numbers measured before the change are void.

## 18. Industry-standard server and multiplayer practice (owner request)
- **Context:** the owner asked for good, industry-standard server logic and for multiplayer development principles to be followed.
- **Decision:** two parts. A hardened host-authoritative game server (the Godot project run headless) plays matches; a FastAPI backend in `server/backend/` handles the services around them.
- **Consequences:** each match gets its own signing secret, and the backend refuses to start without explicit settings. Two deployables and two languages. Nothing is deployed; see [multiplayer and server](multiplayer-and-server.md) for what exists.

## 19. Explicit flick point and more spin (owner change, 2026-12-26 11:40)
- **Context:** spinning, tumbling pens are the signature look. Two flat slabs sliding into each other is the failure case.
- **Decision:** the player picks where along the pen the finger hits, from tail through middle to tip. This is a third choice next to direction and power.
- **How it works:** `TurnCommand.spin` now means the flick point, -1 (tail) to 1 (tip). Spin = `flick_spin` x flick point x how square the flick is to the pen. `flick_spin` values were raised.
- **Consequences:** one more thing to teach and to fit on a phone screen. Flicking the end of a pen along its own length gives no spin, by design.

## 20. No knock-outs on the opening turn (owner change, 2026-12-26 11:40)
- **Context:** in a filmed bot match every round ended on turn 1.
- **Decision:** on the first turn of a round (`MatchRules.no_knockout_turns`, default 1) a pen that goes over the edge is put back just inside it, facing unchanged, and play continues.
- **Consequences:** the opener can no longer win at once. The opener's first shot also carries no risk, and player two gets the first shot that can knock out. Watch "First shooter wins" in simulations.

## 21. The pencil-case colour script
- **Context:** the owner asked for a strong colour direction that does not look machine-made.
- **Decision:** the same ten colour names, retuned to school-desk colours: ballpoint blue, raspberry, eraser aqua, pencil yellow, warm paper. `PURPLE` and `PURPLE_DEEP` are now blue and navy.
- **Consequences:** names such as `PURPLE` no longer describe the hue. The shared theme stores colours, so rerun `theme_builder.gd` after any change in `Style`.

## 22. Diagonal starts
- **Context:** with pens facing each other, the obvious first flick was a flat slab or a spear.
- **Decision:** both pens start at an angle, mirrored across the middle line.
- **Consequences:** direction and flick point matter from the first turn. New arenas should follow the same mirroring rule.

## 23. Nothing is published yet, web version allowed later
- **Context:** the owner asked whether the game could run in a browser, for example on itch.io.
- **Decision:** a local web build may be made. Nothing is uploaded; this is still a private team project.
- **Consequences:** browsers cannot use the ENet connection, so LAN play needs the WebSocket route there.

## 24. Game modes as plug-ins
- **Context:** the owner asked for code where new modes can be added easily.
- **Options:** switches inside the match controller; one strategy object per mode.
- **Decision:** a `GameMode` base class plus a `GameModeDef` data file. Duel and Knockout Rush both use it.
- **Consequences:** number-only variants need no code. More than two players is still a larger job.

## 25. Cosmetics as data, separate from strength
- **Context:** the owner wants a game that is ready for live service, with skins and different animations.
- **Decision:** five cosmetic slots, one `CosmeticDef` file per item, worn through a `Loadout`.
- **Consequences:** new items can be added without code and cannot be pay-to-win. A new visual style still needs an engineer.
