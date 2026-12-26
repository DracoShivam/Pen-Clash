# Roadmap

For everyone. Ordered by what blocks a release. Honest about gaps.

## Now: make the core trustworthy
1. Rebalance the pens. In the first simulation Big Chonk (62%), Spinner (59%) and Bouncer (57%) won too much, and Lancer (44%), Classic (42%) and Needle (36%) too little. Confirm with `tools/sim.sh --matches=100`.
2. Playtest on real phones. All tuning so far is from bots and desktop.
3. Add an ending for passive matches.
4. Fix critical and important entries in the [review log](review-log.md).

## Next: a soft launch
1. Interactive first match. A "How to play" screen exists; nothing teaches by doing.
2. Performance pass on a low-end Android phone.
3. Remove the test store from release builds.
4. Final package id, signing, store page, privacy policy.
5. Reduced-motion and flash options in Settings.
6. Fix gem pricing.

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
| Docker images, Linux server export | Never built |
| Android and iOS packages | Never built; the Android SDK is not installed here |
| Fun | Only bots have played full matches. Balance is for bots, not people |
| Web build | Not tried in Safari, Firefox or a phone browser |
| Impact effects | Checked in the Feel Lab, not captured in a live match |

## Ideas
- Moving tables, wind, sticky spots.
- Scripted pen abilities.
- Daily challenges, trails and knock-out effects as cosmetics.
- Replays (needs recorded positions, because physics is not identical across devices).
- 2v2, which needs work: the match assumes two players.
