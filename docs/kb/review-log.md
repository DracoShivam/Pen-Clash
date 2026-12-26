# Review log

Findings from the knowledge-base reviewer, newest pass last. The lead routes fixes; an entry is only closed when a later line says so.
Format: `[HH:MM] [severity] [area] finding -> recommended action`

## Pass 1 (contracts and stubs only)

- [11:15] [important] [net/security] game/core/match/turn_command.gd `from_dict` trusts the sender: `pos` is indexed without a type or length check, and NaN/INF in `yaw` or `position` passes through (`clampf` does not reject NaN) -> validate type, length and `is_finite()` before the host simulates a client command.
- [11:15] [important] [config] game/core/services/config.gd `apply_overrides` sets any property by name with no type or range check, and always loads `user://remote_config.json`, which a player can edit on a rooted device -> restrict to exported fields, clamp to the declared ranges; online play must use the host's/server's copy.
- [11:15] [important] [export] project.godot has no `rendering/textures/vram_compression/import_etc2_astc=true` -> add it; Godot's Android and iOS exports need ETC2/ASTC textures.
- [11:15] [important] [design] Sudden death only scales knockback and stops growing at `rage_max` (3.0, reached at turn 23 with defaults). It does nothing if neither pen connects, so two passive players can still stall -> add a hard end (turn cap with a tie-break such as distance from centre, or a shrinking table).
- [11:15] [important] [monetization] PenDef holds both combat stats and `price_gems` -> keep gem prices on skins only, or guarantee every pen is earnable with coins and balance-checked in the simulator.
- [11:15] [minor] [style] game/core/defs/feel_config.gd `impact_frame_color_a/b` default to pure white and black, which STYLE.md forbids -> use Style.PAPER and Style.INK values.
- [11:15] [minor] [style] game/core/defs/arena_def.gd `table_color` f4a259 and skin_def.gd `secondary` 1b1b2f are not palette colours -> use palette values as defaults.
- [11:15] [minor] [tests] tests/run_tests.gd exits 0 when the filter matches no tests, so a typo looks like a pass -> exit 1 on zero tests.
- [11:15] [minor] [tools] tools/import.sh continues without the lock after 180 s and then its exit trap deletes the other process's lock -> abort on timeout.
- [11:15] [minor] [tools] tools/gd.sh defaults to one user's Downloads path -> document `GODOT_BIN` (done in the README) and fall back to `godot` on PATH.
- [11:15] [minor] [docs] game/core/defs/pen_def.gd refers to docs/kb/art-pipeline.md; the page is docs/kb/art-and-style.md -> fix the comment.
- [11:15] [minor] [docs/designer] About 50 exported fields in game/core/defs/ have no `##` comment (e.g. match_rules.gd `rounds_to_win`, `rage_max`, `coins_win`; feel_config.gd `shake_max_offset`), so the inspector tooltip is empty -> copy the texts from docs/kb/tuning-reference.md.

## Pass 2 (first real code; the aiming model changed from dart to flick at 11:22)

Status of code below is as read at 11:26, while owners were migrating.

- [11:26] [critical] [flick migration] `PenDef.turn_arc_deg` is gone but still read by match_controller.gd:162, bot_brain.gd:53 and :130, aim_preview.gd:70, pen_stats.gd:11, tests/test_view_smoke.gd:28, tests/test_match_flow.gd:68, and set in all six data/pens/*.tres -> remove every use; `clamp_aim_yaw` should no longer clamp. pen_body.gd `launch` still turns the pen to the flick direction and has no spin.
- [11:26] [critical] [net/security] net_protocol.gd `parse_command` checks `y`, `w` and `pos` but not the new `s` (spin), and turn_rules.gd `validate` does not check it either. A string or NaN from a client reaches the host's physics -> require `is_finite_number(data.get("s"))`, clamp to -1..1, add a test.
- [11:26] [important] [net] match_net_client.gd and match_net_host.gd send `aim_changed` with three values (seat, yaw, power) -> add spin to the AIM message and both emitters, or the replayed signal fails and opponents never see spin.
- [11:26] [important] [physics] impact_solver.gd `_is_tip_hit` only accepts the nose. "End-first" now covers both ends, and closing speed uses centre velocity only -> decide whether a tail spear counts, and use contact-point velocity so spinning ends hit hard.
- [11:26] [important] [balance] tools/sim/results/summary.md (tank 70%, bouncer 24%) was measured with the old aiming, on 180 matches across all pairings (about 10 per pair) -> discard and rerun with `--matches=100` after the migration.
- [11:26] [important] [bots] bot_brain.gd plans end-first arc shots and ignores `knockback_soft_cap` in `_estimated_push` -> plan side-on and spinning flicks and apply the cap, or simulations will reward the wrong pens.
- [11:26] [important] [monetization] store.gd `_ready` always installs MockStoreProvider, which grants products for free, in release builds too -> in a release build use the base StoreProvider (fails safely) unless a real provider is set.
- [11:26] [important] [monetization] store.gd `_try_buy` charges coins AND gems when both prices are set; the inspector does not say so -> document "both are charged" on the fields or have the validator warn. No current item sets both.
- [11:26] [important] [design] Timeouts: the AFK forfeit (net_settings.gd `afk_timeouts_to_forfeit`, 3) covers remote seats only -> fine for LAN and server, but a hot-seat or bot match can stall forever.
- [11:26] [minor] [match] match_controller.gd `_after_round` uses `scores.find(rounds_to_win)` (exact match). Lowering `rounds_to_win` in the live panel mid-match can make the match endless -> compare with `>=`.
- [11:26] [minor] [physics] pen_body.gd `is_settled` / `_glide` read Config.rules, and arena.gd reads Config.physics, instead of the match's own copies -> pass the match values, otherwise a match with custom rules is inconsistent.
- [11:26] [minor] [save] save_game.gd overwrites a damaged save with a fresh profile on the next write, and `_merge` accepts wrong-typed scalars despite its comment -> keep a `.bak` and check types.
- [11:26] [minor] [code] pen_def.gd:74 has a hard-coded 0.4 (spin at minimum power) -> export it.
- [11:26] Closed from pass 1: untrusted command fields are now checked by net_protocol.gd `parse_command` (except spin, above).
- [11:26] [important] [online] Nothing under game/ talks to server/backend (no HTTPRequest); only server/result_reporter.gd does. Login, matchmaking, server wallet and catalog are not reachable from the client, and the phone still trusts its local save -> write a client service before calling online play "ready".
- [11:26] [important] [online] lobby_state.gd `apply_choice` accepts any existing pen or skin without an ownership check, and net_match_setup.gd `find_skin` lets any skin go on any pen -> on the dedicated server, put the owned loadout in the signed ticket or have the server fetch it.
- [11:26] [important] [economy] backend services/matches.py `_pay_rewards` pays the winner in full on a forfeit, and private rooms pay like ranked -> two accounts can farm coins by quitting on repeat. Add a minimum match length, a daily cap, or lower room rewards.
- [11:26] [minor] [online] ENet traffic is not encrypted, so join tickets and session tokens travel in the clear -> enable DTLS before public servers.

## Pass 3 (after the flick migration landed)

Closed since pass 2, confirmed by reading the code:

- [11:39] Closed: `turn_arc_deg` is gone from data and code, and the validator now reports unknown fields. `launch` keeps the facing and applies spin.
- [11:39] Closed: spin is validated in net_protocol.gd `parse_command` and turn_rules.gd `validate`, and travels in the AIM message.
- [11:39] Closed: impact_solver.gd measures speed at the touching point; a spear counts with either end first.

New or still open:

- [11:39] [important] [tests] A full `tools/test.sh` run gave 124 tests, 3 failed, while owners were still editing: test_match_flow `test_cannot_reposition_twice_in_a_row` ("Something is in the way"), test_physics_pens `test_broadside_sweep_hits_hard` (victim moved 1.94) and `test_heavy_beats_light` (tank to needle 3.10 against 2.16 the other way) -> retune or correct before release.
- [11:39] [important] [design] Player 1 opens rounds 1 and 3 of a best of three (turn_rules.gd `first_player`), and the view owner filmed a bot match in which every round ended on turn 1. If openers can win at once, player 1 has the edge -> have the loser of the last round open, randomise the first opener, or cap power on turn 1. Measure "First shooter wins" on every arena.
- [11:39] [important] [balance] tools/sim/results/summary.md still holds pre-flick numbers -> rerun before anyone tunes from it.
- [11:39] [important] [export] project.godot still lacks `rendering/textures/vram_compression/import_etc2_astc=true`.
- [11:39] [important] [monetization] store.gd still installs the free-granting mock store unconditionally.
- [11:39] [important] [online] game/backend/backend_client.gd now exists with a README, but nothing in the game uses it. Online play is not reachable for players.
- [11:39] [important] [online/security] Result signatures (server/result_reporter.gd, backend api/internal.py) cover the body but not the match id, and all servers share one secret (the backend README says so too) -> derive a secret per match before launch.
- [11:39] [minor] [balance] Tank slides 5.7 units at full power (test output) while Big League pens start 9.1 apart -> it cannot reach the opponent on turn one there; check that it is still fun.
- [11:39] [minor] [cleanup] game/net/_probe.gd is a throwaway attack script inside the shipped game folder -> move to tests/ or delete.
- [11:39] [minor] [server] server/Dockerfile expects server/build/pen-fight-server.x86_64, while export_presets.cfg writes build/server/penfight_server.x86_64 -> align the paths.
- [11:39] [minor] [match] match_controller.gd `_after_round` still uses an exact match on `rounds_to_win`.

## Pass 4 (flick point and opening protection)

- [11:44] [important] [design] Opening protection (no_knockout_turns = 1) swaps the edge around: player 1's opening shot cannot win, player 2's reply can, and in a best of three player 1 opens twice. The opener also risks nothing by firing at full power -> compare no_knockout_turns 1 and 2 in the simulator by "First shooter wins", then decide.
- [11:44] [important] [docs] turn_command.gd keeps the name `spin` for what is now the flick point -> acceptable, since the name is in the network message, but rename it before the first public protocol version.
- [11:44] [minor] [accessibility] The flick now asks for three inputs plus reposition in portrait -> watch first-time players. The flick point starts at 0.35 (slightly towards the tip), so even a first flick spins.
- [11:45] [minor] [match] match_controller.gd `_find_rescue_spot` gives up at the table's middle even when a prop stands there (Clutterbomb's mug, Big League's cup) -> fall back to the pen's spawn point.

## Pass 5

- [11:54] Closed: the three failing tests from pass 3. Full run: 136 tests, 0 failed.
- [11:54] [minor] [feel] feel_director.gd `_on_pen_ring_out` plays the full RING OUT! banner and slow motion on a protected turn too, and the rescue word follows -> check that players do not think they lost; a smaller "going over" effect on protected turns would be clearer.
- [11:54] [minor] [docs] game/ui/screens/how_to_play.gd still describes spin as "slide the pull sideways"; since 11:40 it is the flick point -> update steps 1 to 3.
- [11:54] [important] [compliance] backend: one early smoke run by its owner listened on all network interfaces for a short time. Defaults are now 127.0.0.1 -> keep it so; server/run_server.sh still binds to every interface by default, which is right for LAN but not for a laptop on public Wi-Fi.

## Pass 6 (first simulations of the flick model)

Reviewer's run: 720 matches, normal bot, Homeroom Desk and The Coaster, 0 stalls. Only 20 matches per pair per table, and pen numbers were still being edited during the run, so treat single matchups as rough.

- [12:00] Closed: opening advantage. The first shooter wins 52% of rounds on both tables (match owner's run on all arenas: 44 to 52%). Opening protection works, and the pass 4 concern is not borne out for bots.
- [12:00] Closed: stale simulator report. tools/sim/results/ was regenerated at 11:54 by the match owner.
- [12:00] [important] [monetization/balance] The most expensive pen is the strongest: Spinner (800 coins) wins 63% overall, while free Needle wins 36%. That is pay-to-win in a game that sells coins -> bring every pen to 45 to 55% before selling coins, starting with Spinner and Needle.
- [12:00] [important] [balance] Tank (free) is also high: 58% here, 62% in the match owner's run. Lancer is low at 42%, so its spear bonus rarely pays; 81 to 83% of bot flicks are end flicks.
- [12:00] [minor] [bots] The match owner reports that the hard bot beats normal only about 60% of the time -> widen the gap so the top difficulty feels earned.
- [12:00] [minor] [physics] The match owner reports that props ignore PhysicsTuning.gravity (pens scale themselves, props use world gravity) -> apply the same scale in arena.gd, or changing gravity will affect pens only.

## Pass 7 (status of open items at 12:04)

- [12:04] Closed: game/net/_probe.gd was removed.
- [12:04] Still open, checked in the code: ETC2/ASTC import setting (project.godot), mock store in release builds (store.gd:19), `scores.find(rules.rounds_to_win)` (match_controller.gd:371), outdated spin text (how_to_play.gd:8).
- [12:04] [minor] [balance] Pen power, mass and spin were edited again after the pass 6 simulation -> rerun with `--matches=100` once the numbers are frozen.

## Pass 8

- [12:06] [minor] [data] The match owner's run used 4 matches per seat and table, so single matchups ("100%") mean little. Only the overall rates and the pace table are usable.
- [12:06] Closed: outcome "every round ends on turn 1". All five tables now average 5.7 to 8.5 turns per round.

## Pass 9 (modes and cosmetics)

Independent code reviews are in .superpowers/sdd/reviews/ (net, backend, client). Their findings are not repeated here; the unresolved ones are summarised in [roadmap](roadmap.md).

- [12:15] [important] [economy] match_root.gd `_pay_coins` pays coins_per_ring_out for every point. In Knockout Rush the score has no ceiling, so a match against the easy bot can pay far more than a Duel -> give the mode its own reward in `rules_override` or cap the bonus.
- [12:15] [minor] [net] net_content_hash.gd fingerprints pens, arenas, rules and physics but not data/modes/ -> a client without the host's mode would silently show a Duel; add modes to the fingerprint.

## Pass 10 (after the independent reviews; each line checked in the code)

- [12:26] Closed: mock store in release builds (store.gd now uses it only when test purchases are allowed); damaged saves (backup file, checked writes); `rounds_to_win` lowered mid-match (duel_mode.gd uses `>=`); how-to-play text; modes in the content fingerprint; reconnect stalling (one grace budget per seat) and resync abuse in match_net_host.gd; backend production default, player locks and database timeouts.
- [12:26] Still open: ETC2/ASTC import setting in project.godot; no FLASHES switch for players; vibration has no minimum gap; props ignore PhysicsTuning.gravity; minimum shot power is checked only in the client's input code; backdrop models each have their own materials.
- [12:26] Verified by the reviewer in a scratch copy of the project: the Quickstart "first change", the designer guide's Brick example, new_pen.sh, new_arena.sh, quick launch with --game-mode, host and join on one machine, shot.sh, and a Knockout Rush simulation.

## Final pass

- [12:37] [important] [tests] `tools/test.sh`: 284 tests, 1 failed: tests/test_view_smoke.gd `test_pull_gesture_reaches_the_bow_through_the_hud` ("touching the knob grabs the bow"). QA reports it depends on test order -> isolate it; pulling the bow is the main control.
- [12:37] [minor] [balance] tools/sim/results/summary.md currently holds an 8-match test run. Use balance-log.md until a full run replaces it.
- [12:37] [minor] [tools] tools/play.sh has no game-mode argument -> add one, so designers can start Knockout Rush the same way as a Duel.
- [12:37] Closed: seat bias on soft hits (impact_solver.gd now reads both velocities from the physics server), Knockout Rush ending early (`waits_for_all_pens`), per-match signing secret, Dockerfile paths. Checked in the code, not re-measured.
- [12:37] The complete list of open items is in [roadmap](roadmap.md).
