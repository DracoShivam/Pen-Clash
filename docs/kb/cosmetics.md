# Cosmetics

Items that change how a pen moves and hits, never how strong it is. One file in `data/cosmetics/` = one item: it appears in the Locker, the Shop (EXTRAS tab) and the backend catalog without code.

| Slot | When it shows | Main settings |
|---|---|---|
| TRAIL | The pen is launched | `trail_style`, `trail_width`, `trail_length`, `trail_spacing` |
| HIT_EFFECT | This pen hits another pen or a prop (`hit_words`: pens only) | `hit_shape`, `hit_words`, `hit_count` |
| IDLE_ANIMATION | The pen lies still, also in the Locker preview | `idle_style`, `idle_speed`, `idle_amount` |
| RING_OUT_EFFECT | The pen wearing it goes over the edge | `ring_out_style`, `ring_out_size` |
| VICTORY_POSE | The pen wins the match | `victory_style`, `victory_speed`, `victory_duration` |

## Add an item
1. Duplicate a file of the same slot in `data/cosmetics/`. The number in the file name sets the order on screen.
2. Give it a new `id` (lowercase, no spaces, not used by any pen, skin or arena) and a `display_name`. Never change an id after release: saves and purchases point to it.
3. Set the fields of its slot; the inspector hides the others. Hover a field for its explanation.
4. Pick `color_source`: PLAYER, SKIN_ACCENT, or STYLE_TOKEN plus a palette colour. The two player colours are not offered as tokens, so nobody can look like the opponent. When a trail is not in the player colour, its middle streak still shows the owner.
5. Look at it: `tools/gd.sh res://game/feel/feel_lab.tscn -- --cosmetics=<id>,<id>` (LAUNCH, STRONG and RING OUT buttons). For idle animations, equip it in the Locker.
6. Run `tools/validate.sh` and `tools/test.sh cosmetics`.

Trail and hit sizes multiply the values in `data/feel/default_feel.tres`, so global feel changes carry over.

## Prices
`price_coins`, `price_gems`, `rarity` and `unlocked_by_default` work as on skins. Use one currency per item. Current range: 150-1200 coins, 60-100 gems. Keep exactly one free item per slot: it stands for the standard look and lets players switch back (a test checks this). After changing prices run `server/backend/run.sh catalog`.

## Bundles
Put items in a skin's `bundled_cosmetics` (at most one per slot). Example: `needle_deep_ink` comes with Leaky Cartridge. The pen uses them while it wears that skin; the player does not own them separately.

What a pen wears in each slot: the player's own choice, else the skin's bundled item, else the standard look.

## Add a new style (engineer)
1. Add the value at the END of its enum in `game/core/defs/cosmetic_def.gd`; files store the number, so never reorder.
2. Draw it:
   - Trail: `_add_marks` / `_append_stamp` in `game/feel/vfx/pen_trail.gd`
   - Hit shape: outline in `vfx_shapes.gd`, then `_hit_meshes` in `vfx_stage.gd`
   - Idle or victory: a branch in `assets/pens/pen_animator.gd` that returns a pose
   - Ring-out: a branch in `VfxStage.ring_out_burst` (and stop it in `cancel_ring_out`)
3. Add its picture to `game/ui/widgets/cosmetic_icon.gd` (idle and victory draw themselves).
4. Run `tools/test.sh cosmetics`: idle, victory and trail tests loop over every enum value.

A new slot also needs an entry in `SLOT_KEYS` and `SLOT_PREFIXES` (`cosmetic_def.gd`), `SLOT_CAPTIONS` (`cosmetic_picker.gd`) and `COSMETIC_SLOTS` (`server/backend/tools/export_catalog.py`).

## How it travels
`SaveGame.get_loadout(pen)` -> `MatchConfig.loadouts` -> `MatchView` dresses the pen models (`PenVisual.apply_loadout`) and `Feel` reads the rest when the match starts. `Loadout.to_dict()` / `from_dict()` are plain ids for the network. LAN matches do not send loadouts yet, so there only skin bundles show.
