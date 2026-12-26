# Roadmap

For everyone. Ordered by what blocks a release. Honest about gaps.

## Now: make the core trustworthy
1. Rebalance the pens. Spinner (63%) and Big Chonk (58%) win too much; Needle (36%) and Lancer (42%) too little. Confirm with `tools/sim.sh --matches=100`.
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

## Later: online
1. Connect the game to the backend. A client class exists in `game/backend/` with step-by-step wiring notes.
2. Verified loadouts, encrypted game traffic, a real server fleet.
3. Ranked seasons, room codes with friends, reconnect after an app restart.
4. Real purchases with receipt checks.

## Ideas
- Moving tables, wind, sticky spots.
- Scripted pen abilities.
- Daily challenges, trails and knock-out effects as cosmetics.
- Replays (needs recorded positions, because physics is not identical across devices).
- 2v2, which needs work: the match assumes two players.
