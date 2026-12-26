# Roadmap

For everyone. Ordered by what blocks a release. Honest about gaps.

## Now: make the core trustworthy
1. Recheck Spinner. It won 41% of bot matches at `power` 1.2, so `power` was raised to 1.25. That value has not been simulated on all tables. The other pens are between 50 and 55%.
2. Playtest on real phones. All tuning so far is from bots and desktop.
3. Add an ending for passive matches.
4. Fix critical and important entries in the [review log](review-log.md).

## Next: a soft launch
1. Watch new players use the first-match tutorial and fix what confuses them.
2. Performance pass on a low-end Android phone.
3. Final package id, signing, store page, privacy policy.
4. Reduced-motion and flash options in Settings.
5. Fix gem pricing.

## Open findings from the code reviews

Four code reviews and one edge-case test pass were done; most findings are fixed. As of 12:37 these were still open or not confirmed fixed.

| Area | Finding | Where |
|---|---|---|
| Match | A prop still rolling can decide the next turn | `match_controller.gd` |
| Physics | Props use the global tuning and ignore the gravity setting | `arena.gd` |
| Network | A match result is lost if the backend is down too long; it is saved to a file, not sent again | `server/result_reporter.gd` |
| Network | The server accepts weaker shots than the screen allows | needs a value in `MatchRules` |
| Online | Nobody checks that a player owns the pen, skin or cosmetics they use | game server and backend |
| Online | Game traffic is not encrypted | ENet transport |
| Performance | Each backdrop model has its own materials: at least 56 draw calls | `toon_model.gd` |
| Phones | ETC2/ASTC texture import is not switched on | `project.godot` |
| Players | No switch for full-screen flashes; vibration has no minimum gap | `settings.gd`, `feel_director.gd` |
| Tests | `test_pull_gesture_reaches_the_bow_through_the_hud` fails in a full run; its owner reports it depends on test order | `tests/test_view_smoke.gd` |
| Economy | Knockout Rush pays coins per knock-out without a limit | `match_root.gd` |

## Web build
`tools/export_web.sh` makes a local browser build, checked in Chrome on one computer only. Nothing has been uploaded, and nothing should be without the owner's go-ahead. Open before itch.io: try real phone browsers and Safari, and find out why the audio files sometimes fail to load. See [web-build](web-build.md).

## Later: online
1. Connect the game to the backend. A client class exists in `game/backend/` with step-by-step wiring notes.
2. Verified loadouts, encrypted game traffic, a real server fleet.
3. Ranked seasons, room codes with friends, reconnect after an app restart.
4. Real purchases with receipt checks.

## Not verified yet

| Item | State |
|---|---|
| Sound and music | Generated and wired up, but no person has listened to them |
| Phones | Never run on a real device |
| LAN on real Wi-Fi | Only tested between programs on one machine |
| Docker images | Built and tried on this Mac only. Never run on a cloud host |
| Android and iOS packages | Both fail today: no Android SDK, no Apple team id. See [build-and-release](build-and-release.md) |
| Fun | Only bots have played full matches. Balance is for bots, not people |
| Web build | Not tried in Safari, Firefox or a phone browser |
| Impact effects | Checked in the Feel Lab, not captured in a live match |

## Ideas
- Moving tables, wind, sticky spots.
- Scripted pen abilities.
- Daily challenges, trails and knock-out effects as cosmetics.
- Replays (needs recorded positions, because physics is not identical across devices).
- 2v2, which needs work: the match assumes two players.
