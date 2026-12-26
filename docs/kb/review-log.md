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
