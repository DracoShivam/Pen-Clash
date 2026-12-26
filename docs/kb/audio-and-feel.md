# Audio and feel

For designers and sound artists. Feel never changes who wins.

## How it works
Gameplay announces what happened. `Feel` reacts with freeze, shake, flash, words, particles, sound and vibration. Every number is in `data/feel/default_feel.tres`. Each hit has a **strength** from 0 to 1, and everything scales with it.

`data/feel/feel_calm.tres` is a reduced-motion example. Nothing in the game selects it yet.

## Cookbook
Try changes in the Feel Lab (`game/feel/feel_lab.tscn`, F6), with F1 for live edits.

| You want | Change |
|---|---|
| Heavier hits | Raise `hitstop_max` to 0.2, lower `hit_pitch_strong`, raise `shake_max_offset` slightly |
| Snappier hits | Lower `hitstop_max` to 0.1, raise `shake_decay` |
| Less nausea | Lower `shake_max_roll_deg` and `fov_kick` first, then `shake_intensity` |
| Rarer, more special flashes | Raise `impact_frame_threshold` |
| Bigger knock-outs | Raise `ko_slowmo_duration`, lower `ko_slowmo_scale` |
| New comic words | Edit the `popup_words_...` lists |
| Fewer particles on weak phones | Lower `particles_at_max` |

Too much freeze makes the game feel broken rather than strong. Stay under about 0.2 seconds. A safety limit ends any time effect after 3 seconds.

## Sounds
All sounds are listed in `data/feel/sfx_library.tres`. Each entry has an id, one or more files (one is picked at random), a volume and a pitch wobble.

| Group | Ids |
|---|---|
| Hits | `hit_light`, `hit_medium`, `hit_heavy`, `hit_tip`, `hit_prop` |
| Flick | `charge_loop`, `charge_tick`, `launch_whoosh` |
| Reposition | `reposition_pick`, `reposition_drop` |
| Falling | `ring_out_stinger`, `fall_whistle`, `floor_crash`, `rescue_boing` |
| Match | `turn_start`, `round_start`, `round_win`, `match_win`, `match_lose`, `sudden_death_alarm`, `countdown_beep` |
| Menus | `ui_click`, `ui_confirm`, `ui_back`, `ui_error`, `ui_tick`, `coin`, `unlock` |
| Music | `music_menu`, `music_battle` |

**Replace a sound:** drop a wav or ogg into `assets/audio/`, open the library, and put it in the entry's `streams`.

**Regenerate the built-in sounds:** `python3 tools/audio/synth_sfx.py` (needs numpy), then `tools/import.sh`. Add a name such as `hit_` to rebuild only those. The recipes are in that script.

Audio currently takes about 4.7 MB as uncompressed wav files.

## Player settings
Screen shake, vibration, sound volume and music volume are saved per player.
