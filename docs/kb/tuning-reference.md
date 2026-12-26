# Tuning reference

Every field a designer can edit, read directly from the scripts in `game/core/defs/`. "Default" is the value a brand-new file gets.
A `.tres` file only stores fields that differ from the default; the "Shipped" column shows such values where one shared file exists.

Jump to: [PenDef](#pendef), [SkinDef](#skindef), [ArenaDef](#arenadef), [ObstaclePlacement](#obstacleplacement), [MatchRules](#matchrules), [PhysicsTuning](#physicstuning), [FeelConfig](#feelconfig), [BotProfile](#botprofile)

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
| `turn_arc_deg` | `60.0` | 10.0 to 180.0 | How far the pen may swing left OR right from its current facing in one turn (degrees). |

### PenDef: Combat

| Field | Default | Range | What it does |
|---|---|---|---|
| `power` | `1.0` | 0.3 to 3.0 | Multiplier on knockback this pen deals. |
| `resistance` | `1.0` | 0.3 to 3.0 | Divider on knockback this pen receives. 2.0 = takes half knockback. |
| `tip_bonus` | `1.25` | 1.0 to 3.0 | Extra knockback multiplier when this pen hits tip-first. |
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
| `primary` | `Color("ff3b6b")` | Color | Main body colour. |
| `secondary` | `Color("1b1b2f")` | Color | Second colour (caps, grips). |
| `accent` | `Color("ffe14d")` | Color | Small highlight colour. |
| `pattern` | `none` | Texture2D | Optional pattern laid over the primary colour (stripes, dots, graffiti...). |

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
| `table_color` | `Color("f4a259")` | Color | Main colour of the table top. |
| `accent_color` | `Color("2ec4b6")` | Color | Colour of the edge stripes and emblem. |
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
| `impact_speed_for_max` | `16.0` | 2.0 to 40.0 | Closing speed (units/s) that counts as a full-strength (1.0) impact. | default |
| `min_impact_speed` | `0.8` | 0.0 to 5.0 | Impacts slower than this are ignored (no bonus, no feel event). | default |
| `normal_vs_travel_blend` | `0.35` | 0.0 to 1.0 | 0 = victim flies along the attacker's travel direction, 1 = along the contact normal. | default |
| `tip_hit_alignment` | `0.8` | 0.0 to 1.0 | How aligned (dot product) the attacker's nose must be with its travel to count as a tip hit. | default |
| `upward_pop` | `1.2` | 0.0 to 6.0 | Small hop given to the victim on big hits, purely for drama. | default |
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

## FeelConfig

How big hits feel. Never changes who wins. Lives in: `data/feel/default_feel.tres`.


### FeelConfig: Hit Stop

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `hitstop_enabled` | `true` | on / off | Master switch for the freeze on hit. | default |
| `hitstop_min` | `0.03` | 0.0 to 0.3 | Freeze length at strength 0 and at strength 1 (seconds, real time). | default |
| `hitstop_max` | `0.16` | 0.0 to 0.5 | Freeze length for the strongest hit (seconds). | default |
| `hitstop_time_scale` | `0.03` | 0.0 to 1.0 | Game speed during the freeze (0.02 = almost frozen). | default |
| `hitstop_threshold` | `0.15` | 0.0 to 1.0 | Impacts weaker than this cause no freeze. | default |

### FeelConfig: Screen Shake

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `shake_enabled` | `true` | on / off | Master switch for screen shake. | default |
| `shake_intensity` | `1.0` | 0.0 to 3.0 | Global multiplier (also exposed to players as an accessibility setting). | default |
| `shake_max_offset` | `0.4` | 0.0 to 2.0 | Furthest the camera can shift. | default |
| `shake_max_roll_deg` | `3.5` | 0.0 to 15.0 | Furthest the camera can tilt, in degrees. | default |
| `shake_decay` | `5.5` | 0.5 to 20.0 | How fast shake dies down (higher = shorter). | default |
| `shake_frequency` | `28.0` | 5.0 to 60.0 | How fast it rattles. | default |

### FeelConfig: Impact Frames

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `impact_frames_enabled` | `true` | on / off | Master switch for the full-screen comic flash. | default |
| `impact_frame_threshold` | `0.5` | 0.0 to 1.0 | Minimum strength for the full-screen comic flash. | default |
| `impact_frame_duration` | `0.08` | 0.0 to 0.4 | How long the flash stays (seconds). | default |
| `impact_frame_color_a` | `Color.WHITE` | Color | Light tone of the flash. | default |
| `impact_frame_color_b` | `Color.BLACK` | Color | Dark tone of the flash. | default |

### FeelConfig: Camera

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `fov_kick` | `9.0` | 0.0 to 30.0 | Field-of-view punch on impact, degrees at strength 1. | default |
| `fov_kick_recover` | `6.0` | 0.5 to 20.0 | How fast the zoom punch returns to normal (higher = faster). | default |
| `ko_slowmo_scale` | `0.22` | 0.05 to 1.0 | Slow motion when a pen goes over the edge. | default |
| `ko_slowmo_duration` | `0.9` | 0.0 to 3.0 | How long the knock-out slow motion lasts (seconds). | default |

### FeelConfig: Popups & Particles

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `popups_enabled` | `true` | on / off | Master switch for comic words. | default |
| `popup_words_weak` | `["TIK!", "TAP!", "CLACK!"]` | PackedStringArray | Comic words by strength tier (weak to strong). | default |
| `popup_words_medium` | `["BAM!", "POW!", "WHAM!"]` | PackedStringArray | Words for medium hits. | default |
| `popup_words_strong` | `["KABOOM!", "SMAAASH!", "KRAK-OW!"]` | PackedStringArray | Words for the strongest hits. | default |
| `popup_medium_threshold` | `0.35` | 0.0 to 1.0 | Hit strength where medium words begin. | default |
| `popup_strong_threshold` | `0.7` | 0.0 to 1.0 | Hit strength where strong words begin. | default |
| `particles_at_max` | `48` | 0 to 200 | Stars and splats at full strength. | default |
| `speed_lines_enabled` | `true` | on / off | Speed lines on or off. | default |

### FeelConfig: Audio

| Field | Default | Range | What it does | Shipped |
|---|---|---|---|---|
| `hit_pitch_weak` | `1.25` | 0.5 to 2.0 | Pitch range applied to hit sounds from weak to strong. | default |
| `hit_pitch_strong` | `0.8` | 0.5 to 2.0 | Pitch of the strongest hits (lower = heavier). | default |
| `pitch_jitter` | `0.06` | 0.0 to 0.5 | Random pitch variation so repeats do not sound identical. | default |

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

