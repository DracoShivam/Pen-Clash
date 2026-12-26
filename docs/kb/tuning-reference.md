# Tuning reference

Every field a designer can edit, read directly from the scripts in `game/core/defs/`. "Default" is the value a brand-new file gets.
A `.tres` file only stores fields that differ from the default; the "Shipped" column shows such values where one shared file exists.

Jump to: [PenDef](#pendef), [SkinDef](#skindef), [ArenaDef](#arenadef), [ObstaclePlacement](#obstacleplacement), [MatchRules](#matchrules), [PhysicsTuning](#physicstuning), [FeelConfig](#feelconfig), [BotProfile](#botprofile), [GameModeDef](#gamemodedef), [CosmeticDef](#cosmeticdef)

## PenDef

One pen class. Lives in: `data/pens/`.


### PenDef: Identity

| Field | Default | Range | What it does |
|---|---|---|---|
| `id` | `&""` | id | Unique id, lowercase, no spaces. Used by saves, network and the simulator. |
| `display_name` | `"Pen"` | String | Name players see. |
| `archetype` | `"Balanced"` | String | Short class label shown on the card, e.g. "Tank", "Speedster". |
| `description` | `""` | String | One or two lines of flavour shown on the card. |

### PenDef: Body

| Field | Default | Range | What it does |
|---|---|---|---|
| `length` | `1.5` | 0.6 to 2.5 | Tip-to-tail length in world units (1 unit is roughly 10 cm). |
| `radius` | `0.1` | 0.04 to 0.4 | Barrel radius. Fatter pens are easier to hit and harder to slip past. |
| `mass` | `1.0` | 0.2 to 6.0 | Heavier pens shove lighter pens further in a collision. |

### PenDef: Launch

| Field | Default | Range | What it does |
|---|---|---|---|
| `max_launch_speed` | `18.0` | 4.0 to 40.0 | Speed (units/second) at 100% pull. |
| `min_launch_speed` | `3.0` | 0.5 to 10.0 | Speed at the weakest allowed pull. |
| `flick_spin` | `24.0` | 0.0 to 60.0 | Spin (radians/second) from a full-power flick on the very end of the pen, square to it. About 6.3 = one turn per second. Pens should SPIN: this is the look of pen fight. |
| `spin_speed_cost` | `0.35` | 0.0 to 0.8 | Fraction of launch speed lost at full spin (an off-centre flick trades distance for spin). |

### PenDef: Combat

| Field | Default | Range | What it does |
|---|---|---|---|
| `power` | `1.0` | 0.3 to 3.0 | Multiplier on knockback this pen deals. |
| `resistance` | `1.0` | 0.3 to 3.0 | Divider on knockback this pen receives. 2.0 = takes half knockback. |
| `tip_bonus` | `1.25` | 1.0 to 3.0 | Extra knockback multiplier when this pen spears end-first (travelling along its own length). |
| `recoil_keep` | `0.35` | 0.0 to 1.0 | Fraction of its own speed the pen keeps after hitting another pen (0 = stops dead). |
| `spin_on_hit` | `1.0` | 0.0 to 3.0 | How much spin a hit from this pen adds to the victim. |

### PenDef: Glide

| Field | Default | Range | What it does |
|---|---|---|---|
| `linear_damp` | `1.6` | 0.2 to 6.0 | Higher = stops sooner after a launch. |
| `angular_damp` | `2.5` | 0.2 to 8.0 | Higher = stops spinning sooner. |
| `bounce` | `0.3` | 0.0 to 1.0 | Bounciness against props and other pens (0 = dead, 1 = super ball). |

### PenDef: Presentation

| Field | Default | Range | What it does |
|---|---|---|---|
| `model_scene_path` | `""` | file | Visual scene (see docs/kb/art-pipeline.md). A plain capsule is used if missing. |
| `default_skin` | `none` | SkinDef | Skin used when the player has not picked one. |
| `skins` | `[]` | Array[SkinDef] | Every skin offered for this pen. |
| `icon` | `none` | Texture2D | Optional picture for menus. |

### PenDef: Store

| Field | Default | Range | What it does |
|---|---|---|---|
| `unlocked_by_default` | `true` | on / off | On = everyone owns it from the start. |
| `price_coins` | `0` | int | Cost in soft currency (coins). 0 = no coin price. |
| `price_gems` | `0` | int | Cost in premium currency (gems). 0 = no gem price. |
| `rarity` | `0` | Common, Rare, Epic, Legendary | Tier label and colour. |

## SkinDef

A recolour for a pen. Lives in: `data/skins/`.

| Field | Default | Range | What it does |
|---|---|---|---|
| `id` | `&""` | id | Unique id, lowercase. |
| `display_name` | `"Skin"` | String | Name players see. |
| `primary` | `Style.PINK` | Color | Main body colour. |
| `secondary` | `Style.PAPER` | Color | Second colour (caps, grips). |
| `accent` | `Style.YELLOW` | Color | Small highlight colour. |
| `pattern` | `none` | Texture2D | Optional pattern laid over the primary colour (stripes, dots, graffiti...). |
| `bundled_cosmetics` | `[]` | Array[CosmeticDef] | Extras included with this skin (a trail, a hit effect...), at most one per slot. The pen uses them while it wears the skin, unless the player equips something else in that slot. |

### SkinDef: Store

| Field | Default | Range | What it does |
|---|---|---|---|
| `unlocked_by_default` | `true` | on / off | On = everyone owns it from the start. |
| `price_coins` | `0` | int | Cost in soft currency (coins). 0 = no coin price. |
| `price_gems` | `0` | int | Cost in premium currency (gems). 0 = no gem price. |
| `rarity` | `0` | Common, Rare, Epic, Legendary | Tier label and colour. |

## ArenaDef

One battlefield. Lives in: `data/arenas/`.


### ArenaDef: Identity

| Field | Default | Range | What it does |
|---|---|---|---|
| `id` | `&""` | id | Unique id, lowercase. |
| `display_name` | `"Arena"` | String | Name players see. |
| `description` | `""` | String | One or two lines of flavour shown on the card. |

### ArenaDef: Table

| Field | Default | Range | What it does |
|---|---|---|---|
| `table_shape` | `TableShape.RECT` | TableShape | Rectangle or circle. |
| `table_size` | `Vector2(7.0, 10.0)` | Vector2 | RECT: x = width, y = depth. ROUND: x = diameter (y ignored). |
| `table_thickness` | `0.4` | 0.1 to 2.0 | How thick the slab looks. |
| `glide_mult` | `1.0` | 0.3 to 3.0 | Multiplies every pen's glide damping. Below 1 = slippery, above 1 = sticky. |
| `fall_y` | `-2.5` | float | A pen below this height has fallen off. |

### ArenaDef: Spawns

| Field | Default | Range | What it does |
|---|---|---|---|
| `spawn_positions` | `[Vector2(0.0, 3.2), Vector2(0.0, -3.2)]` | Array[Vector2] | Table-space (x, z) start position for each player. |
| `spawn_yaws_deg` | `[0.0, 180.0]` | Array[float] | Facing in degrees for each player. 0 looks towards -Z, 180 towards +Z. |

### ArenaDef: Props

| Field | Default | Range | What it does |
|---|---|---|---|
| `obstacles` | `[]` | Array[ObstaclePlacement] | The props on this table, one entry each. |

### ArenaDef: Look

| Field | Default | Range | What it does |
|---|---|---|---|
| `table_color` | `Style.PAPER` | Color | Main colour of the table top. |
| `accent_color` | `Style.PURPLE` | Color | Colour of the edge stripes and emblem. |
| `backdrop_scene_path` | `"res://assets/environment/backdrop_default.tscn"` | file | Scene with lights, sky and scenery around the table. |
| `music_id` | `&""` | id | Music track id (see Audio). Empty = default battle track. |

### ArenaDef: Store

| Field | Default | Range | What it does |
|---|---|---|---|
| `unlocked_by_default` | `true` | on / off | On = everyone owns it from the start. |
| `price_coins` | `0` | int | Cost in soft currency (coins). 0 = no coin price. |

## ObstaclePlacement

One prop on a table. Lives in: `inside an arena file`.

| Field | Default | Range | What it does |
|---|---|---|---|
| `scene_path` | `""` | file | Prop scene from res://assets/props/. Root must be a RigidBody3D. |
| `position` | `Vector2.ZERO` | Vector2 | Table-space position (x, z). The prop sits on the table top. |
| `yaw_deg` | `0.0` | -180.0 to 180.0 | Turn of the prop in degrees. |
| `scale` | `1.0` | 0.25 to 4.0 | Size multiplier for the prop. |
| `pushable` | `false` | on / off | false = bolted down (a wall). true = can be knocked around and off the table. |
| `mass` | `3.0` | 0.2 to 20.0 | Mass when pushable. |

## MatchRules

Turn, reposition, sudden death and reward rules. Lives in: `data/rules/default_rules.tres`.


### MatchRules: Format

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `rounds_to_win` | `2` | 1 to 5 | Rounds needed to win the match (2 = best of 3). | default |
| `turn_time` | `20.0` | 0.0 to 60.0 | Seconds a player has to act. 0 = no timer. | default |
| `timeout_shot_power` | `0.15` | 0.0 to 1.0 | What happens when the timer runs out: the pen auto-fires a weak shot. | default |
| `intro_time` | `1.2` | 0.0 to 5.0 | Pause before each round's first turn ("ROUND 1 - FIGHT!"). | default |
| `round_end_delay` | `2.0` | 0.0 to 6.0 | Pause after a round is decided, before the next round or the results. | default |

### MatchRules: Opening Protection

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `no_knockout_turns` | `1` | 0 to 6 | Turns at the start of each round during which nobody can be knocked out. A pen that goes over the edge is put back just inside the edge where it left. 0 = no protection. | default |
| `no_knockout_edge_margin` | `0.6` | 0.0 to 2.0 | How far inside the edge a protected pen is put back. | default |

### MatchRules: Reposition

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `reposition_enabled` | `true` | on / off | Off = players can only attack. | default |
| `attacks_between_repositions` | `1` | 1 to 5 | Attack turns a player must take before repositioning again (1 = never twice in a row). | default |
| `reposition_edge_margin` | `0.3` | 0.0 to 2.0 | Minimum gap kept between a repositioned pen and the table edge. | default |
| `reposition_min_pen_gap` | `0.8` | 0.0 to 3.0 | Minimum gap kept between a repositioned pen and any other pen. | default |

### MatchRules: Resolve

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `settle_linear_speed` | `0.12` | 0.01 to 1.0 | Below this speed (units/s) a pen counts as stopped. | default |
| `settle_angular_speed` | `0.25` | 0.01 to 2.0 | Below this spin speed a pen counts as stopped. | default |
| `settle_hold_time` | `0.35` | 0.05 to 1.5 | Everything must stay stopped this long before the turn ends. | default |
| `max_resolve_time` | `8.0` | 2.0 to 20.0 | Hard cap on how long one shot may take to play out. | default |
| `fall_wait_time` | `2.5` | 0.0 to 6.0 | After a pen goes over the edge, wait at most this long for it to finish falling. | default |
| `max_unstick_passes` | `3` | 0 to 6 | How many times pens resting against each other may be nudged apart after one shot. | default |

### MatchRules: Sudden Death

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `sudden_death_turn` | `10` | 2 to 60 | From this turn onward knockback grows every turn so matches cannot stall. | default |
| `rage_per_turn` | `0.15` | 0.0 to 1.0 | Knockback added per turn once sudden death starts (0.15 = +15% per turn). | default |
| `rage_max` | `3.0` | 1.0 to 6.0 | Ceiling for the sudden-death knockback multiplier. | default |

### MatchRules: Rewards

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `coins_win` | `50` | int | Coins for winning a match. | default |
| `coins_loss` | `15` | int | Coins for losing a match. | default |
| `coins_per_ring_out` | `10` | int | Coins per opponent knocked off. | default |

## PhysicsTuning

Knockback and anti-stick, shared by all pens. Lives in: `data/physics/default_physics.tres`.


### PhysicsTuning: World

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `gravity` | `32.0` | 5.0 to 80.0 | Gravity in units/s^2. High on purpose: snappy falls. | default |

### PhysicsTuning: Knockback

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `knockback_bonus` | `1.4` | 0.0 to 5.0 | Extra shove added on top of the physics engine's own bounce. This is the "oomph". | default |
| `impact_speed_for_max` | `16.0` | 2.0 to 40.0 | Closing speed (units/s) that counts as a full-strength (1.0) impact. | `20.0` |
| `min_impact_speed` | `0.8` | 0.0 to 5.0 | Impacts slower than this are ignored (no bonus, no feel event). | default |
| `normal_vs_travel_blend` | `0.35` | 0.0 to 1.0 | 0 = victim flies along the attacker's travel direction, 1 = along the contact normal. | default |
| `tip_hit_alignment` | `0.8` | 0.0 to 1.0 | Spear hits only: how closely (dot product) a pen must travel along its own length to earn its tip_bonus. | default |
| `upward_pop` | `1.2` | 0.0 to 6.0 | Small hop given to the victim on big hits, purely for drama. | `3.0` |
| `max_pen_speed` | `34.0` | 5.0 to 80.0 | Cap on the speed any pen can reach after knockback. | default |

### PhysicsTuning: Anti-stick

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `min_separation_speed` | `2.2` | 0.0 to 8.0 | After a pen-pen hit both pens separate at least this fast. | default |
| `unstick_gap` | `0.18` | 0.0 to 1.0 | Pens resting closer than this (surface to surface) get nudged apart. | default |
| `unstick_push_speed` | `1.6` | 0.0 to 6.0 | Speed of that nudge. | default |

### PhysicsTuning: Ring Out

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `ring_out_on_center_exit` | `true` | on / off | true = a pen is out the moment its centre crosses the table edge (clear arcade rule). false = it must actually fall below the arena's fall height. | default |
| `ring_out_push` | `3.0` | 0.0 to 10.0 | Outward shove given to a pen that crossed the edge so it always tumbles off. | default |

### PhysicsTuning: Knockback Details

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `knockback_soft_cap` | `13.0` | 0.0 to 40.0 | Diminishing returns on huge hits: the launch speed an average victim approaches but never passes. Lower = longer matches, higher = one-hit knockouts. 0 = no limit. Power, weight and sudden death raise or lower it per hit. | `6.4` |
| `tip_zone` | `0.6` | 0.0 to 1.0 | Spear hits only: how close to its leading end the pen must connect (0 = anywhere in the front half, 1 = only the very point). | default |
| `spin_per_speed` | `1.2` | 0.0 to 4.0 | Spin (radians/s) given to a victim per unit of closing speed on a fully off-centre hit. | default |
| `attacker_spin_keep` | `0.4` | 0.0 to 1.0 | Fraction of its spin the attacker keeps after a hit (low = the flick is spent on the victim, high = keeps whirling). | default |
| `attacker_spin_reaction` | `0.5` | 0.0 to 2.0 | How strongly the hit twirls the attacker back (fraction of the victim-style spin). Sends BOTH pens whirling. | default |
| `max_spin` | `42.0` | 2.0 to 60.0 | Fastest any pen may spin (radians/s). | default |
| `pop_threshold` | `0.5` | 0.0 to 1.0 | Impact strength above which the victim gets the upward hop. | default |
| `hit_cooldown` | `0.12` | 0.02 to 0.5 | Seconds before the same two objects can trigger another impact. | default |
| `prop_shove_bonus` | `0.6` | 0.0 to 3.0 | Extra shove a pushable prop gets when a pen hits it (fraction of the hit's momentum). | default |

### PhysicsTuning: Glide

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `stop_brake` | `0.8` | 0.0 to 10.0 | Constant drag (units/s^2) on top of each pen's linear_damp. Makes pens stop crisply instead of creeping. | default |
| `spin_brake` | `2.0` | 0.0 to 20.0 | Same idea for spinning (radians/s^2). | default |
| `prop_friction` | `0.1` | 0.0 to 1.0 | Table grip on loose props (0 = ice). Pens ignore this and use their own glide numbers. | default |
| `prop_damp` | `2.0` | 0.1 to 8.0 | How quickly pushed props slide to a stop (higher = sooner). | default |

### PhysicsTuning: Ring Out Details

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `ring_out_tumble` | `6.0` | 0.0 to 20.0 | Tumbling speed (radians/s) given to a pen going over the edge. | default |
| `ring_out_ghost_delay` | `0.6` | 0.1 to 3.0 | A pen that is out but still caught on the edge drops through after this many seconds. | default |

### PhysicsTuning: Online Smoothing

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `puppet_smoothing` | `22.0` | 1.0 to 60.0 | How tightly an online client's pens follow the host (higher = tighter but jerkier). | default |
| `puppet_snap_distance` | `2.0` | 0.5 to 10.0 | Jumps longer than this teleport instead of sliding (e.g. repositioning). | default |

## FeelConfig

How big hits feel. Never changes who wins. Lives in: `data/feel/default_feel.tres`.


### FeelConfig: Hit Stop

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `hitstop_enabled` | `true` | on / off | Master switch for the freeze on hit. | default |
| `hitstop_min` | `0.03` | 0.0 to 0.3 | Freeze length at strength 0 and at strength 1 (seconds, real time). | `0.03` |
| `hitstop_max` | `0.16` | 0.0 to 0.5 | Freeze length for the strongest hit (seconds). | `0.17` |
| `hitstop_time_scale` | `0.03` | 0.0 to 1.0 | Game speed during the freeze (0.02 = almost frozen). | default |
| `hitstop_threshold` | `0.15` | 0.0 to 1.0 | Impacts weaker than this cause no freeze. | default |
| `tip_hitstop_bonus` | `1.3` | 1.0 to 3.0 | Tip-first hits freeze this much longer than a normal hit of the same strength. | default |
| `prop_hit_scale` | `0.45` | 0.0 to 1.0 | How much of the freeze, shake and camera punch a hit on an obstacle gets (pens = 1). | default |

### FeelConfig: Screen Shake

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `shake_enabled` | `true` | on / off | Master switch for screen shake. | default |
| `shake_intensity` | `1.0` | 0.0 to 3.0 | Global multiplier (also exposed to players as an accessibility setting). | default |
| `shake_max_offset` | `0.4` | 0.0 to 2.0 | Furthest the camera can shift. | `0.42` |
| `shake_max_roll_deg` | `3.5` | 0.0 to 15.0 | Furthest the camera can tilt, in degrees. | default |
| `shake_decay` | `5.5` | 0.5 to 20.0 | How fast shake dies down (higher = shorter). | default |
| `shake_frequency` | `28.0` | 5.0 to 60.0 | How fast it rattles. | default |
| `shake_direction_bias` | `0.8` | 0.0 to 2.0 | How much the shake is pushed along the hit direction (0 = pure random jitter). | default |
| `tip_shake_bonus` | `1.25` | 1.0 to 3.0 | Extra shake for tip-first hits. | default |
| `launch_shake` | `0.25` | 0.0 to 1.0 | Shake at a full-power launch (0..1, same scale as impact strength). | default |
| `ring_out_shake` | `1.0` | 0.0 to 1.0 | Shake when a pen goes over the edge. | default |
| `floor_crash_shake` | `0.6` | 0.0 to 1.0 | Shake when the fallen pen crashes on the floor. | default |

### FeelConfig: Impact Frames

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `impact_frames_enabled` | `true` | on / off | Master switch for the full-screen comic flash. | default |
| `impact_frame_threshold` | `0.5` | 0.0 to 1.0 | Minimum strength for the full-screen comic flash. | default |
| `impact_frame_duration` | `0.08` | 0.0 to 0.4 | How long the flash stays (seconds). | default |
| `impact_frame_tip_threshold` | `0.35` | 0.0 to 1.0 | Tip-first hits flash from this (usually lower) strength. | default |
| `impact_frame_min_gap` | `0.4` | 0.1 to 2.0 | Minimum seconds between two flashes, so chains of hits never strobe (photosensitivity). | default |
| `impact_frame_color_a` | `Style.PAPER` | Color | Light tone of the flash. | default |
| `impact_frame_color_b` | `Style.INK` | Color | Dark tone of the flash. | default |

### FeelConfig: Camera

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `fov_kick` | `9.0` | 0.0 to 30.0 | Field-of-view punch on impact, degrees at strength 1. | `9.0` |
| `fov_kick_recover` | `6.0` | 0.5 to 20.0 | How fast the zoom punch returns to normal (higher = faster). | default |
| `launch_fov_kick` | `5.0` | 0.0 to 30.0 | Field-of-view punch of a full-power launch (degrees). | default |
| `ring_out_fov_kick` | `-10.0` | -30.0 to 30.0 | Field-of-view punch on a ring-out (degrees; negative zooms in). | default |
| `ko_slowmo_scale` | `0.22` | 0.05 to 1.0 | Slow motion when a pen goes over the edge. | default |
| `ko_slowmo_duration` | `0.9` | 0.0 to 3.0 | How long the knock-out slow motion lasts (seconds). | default |

### FeelConfig: Popups & Particles

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `popups_enabled` | `true` | on / off | Master switch for comic words. | default |
| `popup_width_weak` | `0.35` | 0.1 to 1.0 | Widest a weak and a strong word (with its starburst) may get, as a share of screen width. | default |
| `popup_width_strong` | `0.7` | 0.1 to 1.0 | Widest a strong word may be, as a share of the screen width. | default |
| `popup_words_weak` | `["TIK!", "TAP!", "CLACK!"]` | PackedStringArray | Comic words by strength tier (weak to strong). | default |
| `popup_words_medium` | `["WHACK!", "SMACK!", "THWAP!", "BAM!"]` | PackedStringArray | Words for medium hits. | default |
| `popup_words_strong` | `["KABOOM!", "SMAAASH!", "KRAK-OW!"]` | PackedStringArray | Words for the strongest hits. | default |
| `popup_medium_threshold` | `0.35` | 0.0 to 1.0 | Hit strength where medium words begin. | default |
| `popup_strong_threshold` | `0.7` | 0.0 to 1.0 | Hit strength where strong words begin. | default |
| `popup_words_tip` | `["SHUNK!", "ZING!", "SKEWERED!"]` | PackedStringArray | Words for tip-first hits and for hits on obstacles. | default |
| `popup_words_prop` | `["BONK!", "DONK!", "CLONK!"]` | PackedStringArray | Words for hitting an object. | default |
| `popup_words_rescue` | `["NOPE!", "SAVED!", "TOO EARLY!"]` | PackedStringArray | Words when a pen is put back on the table (nobody can be knocked out on the opening turn). | default |
| `rescue_size` | `0.6` | 0.0 to 1.0 | Size of the rescue word and its puff, on the same 0..1 scale as a hit. | default |
| `popup_min_strength` | `0.1` | 0.0 to 1.0 | Hits weaker than this show no word. | default |
| `popup_min_gap` | `0.12` | 0.0 to 1.0 | Minimum seconds between two words. | default |
| `popup_duration` | `0.6` | 0.2 to 2.0 | How long a word stays on screen (seconds). | default |
| `popup_size_min` | `72` | 20 to 300 | Letter height of the weakest and strongest words (pixels on a 720 wide screen). | default |
| `popup_size_max` | `128` | 20 to 300 | Text size of the biggest word. | default |
| `ring_out_text` | `"RING OUT!"` | String | Text slammed across the screen when a pen goes over the edge. | default |
| `particles_at_max` | `27` | 0 to 200 | Stars and splats at full strength. | default |
| `particle_size` | `0.6` | 0.05 to 2.0 | Size of the biggest star/bolt/splat (world units, 1 = about 10 cm). | default |
| `shock_ring_radius` | `2.6` | 0.0 to 8.0 | Radius the table shock ring reaches at strength 1 (world units). | default |
| `shock_ring_duration` | `0.22` | 0.05 to 1.0 | How long the ring on the table lasts (seconds). | default |
| `trail_duration` | `0.3` | 0.0 to 1.0 | Coloured streak behind a launched pen: how long it lingers (seconds) and how wide it is. | default |
| `trail_width` | `0.14` | 0.0 to 1.0 | Width of the ribbon behind a flicked pen. | default |
| `speed_lines_enabled` | `true` | on / off | Speed lines on or off. | default |
| `speed_lines_min_power` | `0.4` | 0.0 to 1.0 | Launches weaker than this pull show no full-screen speed lines. | default |
| `speed_lines_duration` | `0.2` | 0.0 to 1.0 | How long speed lines stay (seconds). | default |

### FeelConfig: Audio

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `hit_pitch_weak` | `1.25` | 0.5 to 2.0 | Pitch range applied to hit sounds from weak to strong. | default |
| `hit_pitch_strong` | `0.8` | 0.5 to 2.0 | Pitch of the strongest hits (lower = heavier). | default |
| `pitch_jitter` | `0.06` | 0.0 to 0.5 | Random pitch variation so repeats do not sound identical. | default |
| `hit_volume_weak_db` | `-12.0` | -40.0 to 0.0 | Volume of the weakest hit in decibels (the strongest plays at 0). | default |
| `charge_pitch_min` | `0.8` | 0.5 to 3.0 | Pitch of the charging hum at no pull and at full pull. | default |
| `charge_pitch_max` | `2.0` | 0.5 to 3.0 | Pitch of the charging hum at full pull. | default |
| `charge_spin_wobble` | `0.08` | 0.0 to 0.5 | Pitch wobble of the charging hum when the shot has full spin (0 = none). | default |
| `charge_spin_wobble_rate` | `7.0` | 0.5 to 20.0 | Wobbles per second at full spin. | default |
| `charge_ticks` | `10` | 0 to 40 | Number of ratchet clicks over a full pull. | default |
| `sudden_death_music_pitch` | `1.12` | 1.0 to 1.5 | Music speed-up during sudden death (1 = none). | default |

### FeelConfig: Haptics

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `haptics_enabled` | `true` | on / off | Phone vibration on or off. | default |
| `haptic_ms_at_max` | `60` | 0 to 200 | Vibration length at full strength (milliseconds). | default |

## BotProfile

AI difficulty. Lives in: `data/bots/`.

| Field | Default | Range | What it does |
|---|---|---|---|
| `id` | `&""` | id | Unique id, lowercase. |
| `display_name` | `"Bot"` | String | Name players see. |
| `aim_error_deg` | `6.0` | 0.0 to 45.0 | Random aim error in degrees (0 = perfect). |
| `power_error` | `0.1` | 0.0 to 0.5 | Random power error as a fraction (0.1 = +/-10%). |
| `reposition_willingness` | `0.6` | 0.0 to 1.0 | 0 = never repositions, 1 = repositions whenever it thinks it helps. |
| `caution` | `0.7` | 0.0 to 1.0 | 0 = reckless (will fly off the table), 1 = always keeps a safe stopping distance. |
| `think_time_min` | `0.7` | float | Seconds the bot pretends to think (ignored by the simulator). |
| `think_time_max` | `1.6` | float | Longest pretend thinking time (seconds). |

### BotProfile: Search

| Field | Default | Range | What it does |
|---|---|---|---|
| `yaw_samples` | `21` | 5 to 91 | Aim directions considered per turn, fanned around the opponent. More = finds better shots, costs CPU. |
| `end_flick_taste` | `0.5` | 0.0 to 1.0 | Chance per turn (0..1) that the bot is in the mood for a helicopter: it then favours flicking its pen near an end over a slightly better plain shove. |
| `spin_samples` | `3` | 1 to 9 | Flick points along the pen considered per direction. 1 = middle only, 3 = tail/middle/tip, 5 = also halfway points. |
| `power_samples` | `6` | 2 to 12 | Pull amounts considered per direction. |
| `good_shot_score` | `0.6` | 0.0 to 1.0 | With a shot scoring at least this, the bot always attacks. Below it, it may reposition if that helps. A likely ring-out scores about 1, a glancing tap about 0.2. |

## GameModeDef

One way to play. Lives in: `data/modes/`.

| Field | Default | Range | What it does |
|---|---|---|---|
| `id` | `&"duel"` | id | Unique id, lowercase. |
| `display_name` | `"Duel"` | String | Name players see. |
| `description` | `""` | String | One or two lines of flavour shown on the card. |
| `script_path` | `"res://game/core/match/modes/duel_mode.gd"` | file | The GameMode script that decides who scores and when it is over. |

### GameModeDef: Rules

| Field | Default | Range | What it does |
|---|---|---|---|
| `rules_override` | `none` | MatchRules | Turn time, sudden death, rewards etc. for this mode only. Empty = the normal match rules. A filled-in copy replaces ALL normal rules, so later changes to those do not reach this mode. |

### GameModeDef: Timed Modes

| Field | Default | Range | What it does |
|---|---|---|---|
| `time_limit` | `0.0` | 0.0 to 600.0 | Seconds of play in one round, shared by both players. It runs while someone aims and while pens move, and stands still during intros. 0 = no clock. Only timed modes use it. |
| `max_turns` | `0` | 0 to 200 | Safety net: a timed round ends after this many turns, even with time left or a tie. 0 = no limit. Never leave both this and time_limit at 0 in a timed mode: the round would not end. |

### GameModeDef: Respawn

| Field | Default | Range | What it does |
|---|---|---|---|
| `respawn_delay` | `1.0` | 0.0 to 5.0 | Seconds between a pen going over the edge and it being put back, in modes where a knockout does not end the round. |

## CosmeticDef

One style item. The inspector shows only the settings of its slot. Lives in: `data/cosmetics/`.

| Field | Default | Range | What it does |
|---|---|---|---|
| `id` | `&""` | id | Unique id, lowercase, no spaces. Must not match any pen, skin or arena id either. Never change it after release: saves and purchases refer to it. |
| `display_name` | `"Cosmetic"` | String | Name players see. |
| `slot` | `Slot.TRAIL` | Slot | Which part of the show this item changes. A pen wears one item per slot. |

### CosmeticDef: Colour

| Field | Default | Range | What it does |
|---|---|---|---|
| `color_source` | `ColorSource.PLAYER` | ColorSource | Where the item's main colour comes from. Idle animations and victory poses have no colour. |
| `color_token` | `"YELLOW"` | INK, PAPER, YELLOW, PURPLE, PURPLE_DEEP, ORANGE, RED, GREEN | Palette colour for STYLE_TOKEN. The two player colours are left out on purpose, so an item can never make a pen look like the opponent's. |

### CosmeticDef: Trail

| Field | Default | Range | What it does |
|---|---|---|---|
| `trail_style` | `TrailStyle.RIBBON` | TrailStyle | RIBBON = solid streaks, DASHES = broken streaks, STARS / INK_DRIP = shapes left behind. |
| `trail_width` | `1.0` | 0.25 to 3.0 | Thickness compared with the standard trail (1 = the trail_width in the feel config). |
| `trail_length` | `1.0` | 0.25 to 3.0 | How long the trail stays compared with the standard one (1 = trail_duration in the feel config). |
| `trail_spacing` | `0.5` | 0.15 to 2.0 | Distance between two dashes, stars or drips in world units. RIBBON ignores it. |

### CosmeticDef: Hit effect

| Field | Default | Range | What it does |
|---|---|---|---|
| `hit_shape` | `HitShape.CLASSIC` | HitShape | What flies out of a hit. |
| `hit_words` | `[]` | PackedStringArray | Comic words shown on hits instead of the standard ones. Empty = standard words. |
| `hit_count` | `1.0` | 0.25 to 2.0 | How many shapes fly compared with the standard hit. |

### CosmeticDef: Idle animation

| Field | Default | Range | What it does |
|---|---|---|---|
| `idle_style` | `IdleStyle.NONE` | IdleStyle | BOB = hovers up and down, WOBBLE = rocks from side to side, SPIN_SHIMMER = rolls around itself now and then, BREATHE = grows and shrinks. The pen's aim line never moves. |
| `idle_speed` | `1.0` | 0.1 to 4.0 | Repeats per second. |
| `idle_amount` | `0.5` | 0.0 to 1.0 | How strong the movement is: 0 = invisible, 1 = as wild as the style allows. |

### CosmeticDef: Ring-out effect

| Field | Default | Range | What it does |
|---|---|---|---|
| `ring_out_style` | `RingOutStyle.POOF` | RingOutStyle | Shown when the pen wearing it goes over the edge. POOF = the standard dust puff. |
| `ring_out_size` | `1.0` | 0.5 to 2.0 | Size of the effect compared with the standard one. |

### CosmeticDef: Victory pose

| Field | Default | Range | What it does |
|---|---|---|---|
| `victory_style` | `VictoryStyle.NONE` | VictoryStyle | What the pen does when it wins the match. |
| `victory_speed` | `2.0` | 0.25 to 6.0 | Moves per second. |
| `victory_duration` | `2.0` | 0.5 to 5.0 | How long the pen celebrates (seconds). |

### CosmeticDef: Store

| Field | Default | Range | What it does |
|---|---|---|---|
| `unlocked_by_default` | `true` | on / off | On = everyone owns it from the start. |
| `price_coins` | `0` | int | Cost in soft currency (coins). 0 = no coin price. |
| `price_gems` | `0` | int | Cost in premium currency (gems). 0 = no gem price. |
| `rarity` | `0` | Common, Rare, Epic, Legendary | Tier label and colour. |

