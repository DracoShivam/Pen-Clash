# Glossary

For everyone. One meaning per word, in docs, code and conversation.

| Term | Meaning |
|---|---|
| Aim | Orbiting the camera to choose the flick direction. The pen itself does not turn. |
| Arena | One battlefield: a table, its props and start positions. One file in `data/arenas/`. |
| Archetype | The short class label on a pen card (Tank, Speedster...). Text only, no effect. |
| Authoritative | The device that decides what really happened. In LAN play this is the host; clients only display. |
| Autoload | A script that is always running and reachable by name: `Events`, `Config`, `Catalog`, `SaveGame`, `Store`, `Audio`, `Feel`, `Net`, `App`, `DevTools`. |
| Catalog | The automatic list of every pen, arena, skin and bot found in `data/`. |
| Command | One player's decision for a turn: attack (flick point, direction, power) or reposition (place). |
| Controller | Whoever plays a seat: a person, a bot, or a network player. |
| Facing | The direction the tip points on the table. Separate from the flick direction. |
| Flick | An attack: a flick point, a direction and a power. |
| Flick point | Where along the pen the finger hits: tail, middle or tip. Stored as `spin`, -1 to 1. |
| Cosmetic | A style item (trail, hit effect, idle animation, ring-out effect, victory pose). Looks only. |
| Game mode | The rules for scoring and winning, such as Duel or Knockout Rush. |
| Glide | How far a pen slides before friction stops it. |
| Hit-stop | The tiny freeze when a hit lands. |
| Impact frame | The full-screen two-tone comic flash on big hits. |
| INK PUNK | The art style. See `docs/STYLE.md`. |
| Knockback | Extra arcade shove on a hit, on top of normal collision. |
| Opening protection | On the first turn of a round nobody can be knocked out. |
| Loadout | What a pen wears: one skin and up to five cosmetics. |
| Phase | The match's current step: IDLE, INTRO, AIMING, RESOLVING, ROUND_END, MATCH_END. |
| Pull / power | How far the bow is drawn, from 0 to 1. |
| Puppet | A pen on a network client: it copies the host's pen and does no physics of its own. |
| Rage | The sudden-death knockback multiplier. |
| Reposition | Using your turn to move your pen instead of attacking. Facing is kept. |
| Rescue | Putting a protected pen back on the table. |
| Resolve | The time after a shot while pens are still moving. |
| Ring out | A pen's centre crosses the table edge. That pen loses the round. |
| Round / match | First ring out ends a round; enough round wins ends the match. |
| Seat | Player slot 0 or 1, shown as P1 (pink) and P2 (cyan). |
| Settled | Slow enough, for long enough, to count as stopped. |
| Skin | A recolour of a pen. Looks only. |
| Skin mask | Paint on the model that says which areas take the primary, secondary and accent colour. |
| Strength | How hard a hit was, 0 to 1. Drives shake, sound, popups. |
| Sudden death | From a set turn onward, knockback grows every turn. |
| Spear / tip hit | Sliding end-first along the pen's own length into the opponent. Rare; earns the tip bonus. |
| Spin | How fast the pen turns. Comes from flicking near an end, square to the pen. |
| Sweep | Sliding side-on or spinning, covering a wide path. The usual attack. |
| Turn arc | Removed on 2026-12-26 with the old dart aiming. |
| Un-stick nudge | The small push that separates pens resting too close together. |
