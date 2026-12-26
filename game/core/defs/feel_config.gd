class_name FeelConfig
extends Resource
## Game-feel knobs: everything that makes a hit FEEL big without changing who wins.
## Presentation only, so each device may use its own copy (e.g. reduced shake).
## "strength" below always means impact strength in 0..1.

@export_group("Hit Stop")
@export var hitstop_enabled: bool = true
## Freeze length at strength 0 and at strength 1 (seconds, real time).
@export_range(0.0, 0.3, 0.005) var hitstop_min: float = 0.03
@export_range(0.0, 0.5, 0.005) var hitstop_max: float = 0.16
## Game speed during the freeze (0.02 = almost frozen).
@export_range(0.0, 1.0, 0.01) var hitstop_time_scale: float = 0.03
## Impacts weaker than this cause no freeze.
@export_range(0.0, 1.0, 0.01) var hitstop_threshold: float = 0.15
## Tip-first hits freeze this much longer than a normal hit of the same strength.
@export_range(1.0, 3.0, 0.05) var tip_hitstop_bonus: float = 1.3
## How much of the freeze, shake and camera punch a hit on an obstacle gets (pens = 1).
@export_range(0.0, 1.0, 0.05) var prop_hit_scale: float = 0.45

@export_group("Screen Shake")
@export var shake_enabled: bool = true
## Global multiplier (also exposed to players as an accessibility setting).
@export_range(0.0, 3.0, 0.05) var shake_intensity: float = 1.0
@export_range(0.0, 2.0, 0.01) var shake_max_offset: float = 0.4
@export_range(0.0, 15.0, 0.1) var shake_max_roll_deg: float = 3.5
## How fast shake dies down (higher = shorter).
@export_range(0.5, 20.0, 0.1) var shake_decay: float = 5.5
@export_range(5.0, 60.0, 1.0) var shake_frequency: float = 28.0
## How much the shake is pushed along the hit direction (0 = pure random jitter).
@export_range(0.0, 2.0, 0.05) var shake_direction_bias: float = 0.8
## Extra shake for tip-first hits.
@export_range(1.0, 3.0, 0.05) var tip_shake_bonus: float = 1.25
## Shake at a full-power launch (0..1, same scale as impact strength).
@export_range(0.0, 1.0, 0.01) var launch_shake: float = 0.25
## Shake when a pen goes over the edge.
@export_range(0.0, 1.0, 0.01) var ring_out_shake: float = 1.0
## Shake when the fallen pen crashes on the floor.
@export_range(0.0, 1.0, 0.01) var floor_crash_shake: float = 0.6

@export_group("Impact Frames")
@export var impact_frames_enabled: bool = true
## Minimum strength for the full-screen comic flash.
@export_range(0.0, 1.0, 0.01) var impact_frame_threshold: float = 0.5
@export_range(0.0, 0.4, 0.005) var impact_frame_duration: float = 0.08
## Tip-first hits flash from this (usually lower) strength.
@export_range(0.0, 1.0, 0.01) var impact_frame_tip_threshold: float = 0.35
## Minimum seconds between two flashes, so chains of hits never strobe (photosensitivity).
@export_range(0.1, 2.0, 0.05) var impact_frame_min_gap: float = 0.4
@export var impact_frame_color_a: Color = Style.PAPER
@export var impact_frame_color_b: Color = Style.INK

@export_group("Camera")
## Field-of-view punch on impact, degrees at strength 1.
@export_range(0.0, 30.0, 0.5) var fov_kick: float = 9.0
@export_range(0.5, 20.0, 0.1) var fov_kick_recover: float = 6.0
## Field-of-view punch of a full-power launch (degrees).
@export_range(0.0, 30.0, 0.5) var launch_fov_kick: float = 5.0
## Field-of-view punch on a ring-out (degrees; negative zooms in).
@export_range(-30.0, 30.0, 0.5) var ring_out_fov_kick: float = -10.0
## Slow motion when a pen goes over the edge.
@export_range(0.05, 1.0, 0.01) var ko_slowmo_scale: float = 0.22
@export_range(0.0, 3.0, 0.05) var ko_slowmo_duration: float = 0.9

@export_group("Popups & Particles")
@export var popups_enabled: bool = true
## Widest a weak and a strong word (with its starburst) may get, as a share of screen width.
@export_range(0.1, 1.0, 0.01) var popup_width_weak: float = 0.35
@export_range(0.1, 1.0, 0.01) var popup_width_strong: float = 0.7
## Comic words by strength tier (weak to strong).
@export var popup_words_weak: PackedStringArray = ["TIK!", "TAP!", "CLACK!"]
@export var popup_words_medium: PackedStringArray = ["WHACK!", "SMACK!", "THWAP!", "BAM!"]
@export var popup_words_strong: PackedStringArray = ["KABOOM!", "SMAAASH!", "KRAK-OW!"]
@export_range(0.0, 1.0, 0.01) var popup_medium_threshold: float = 0.35
@export_range(0.0, 1.0, 0.01) var popup_strong_threshold: float = 0.7
## Words for tip-first hits and for hits on obstacles.
@export var popup_words_tip: PackedStringArray = ["SHUNK!", "ZING!", "SKEWERED!"]
@export var popup_words_prop: PackedStringArray = ["BONK!", "DONK!", "CLONK!"]
## Words when a pen is put back on the table (nobody can be knocked out on the opening turn).
@export var popup_words_rescue: PackedStringArray = ["NOPE!", "SAVED!", "TOO EARLY!"]
## Size of the rescue word and its puff, on the same 0..1 scale as a hit.
@export_range(0.0, 1.0, 0.01) var rescue_size: float = 0.6
## Hits weaker than this show no word.
@export_range(0.0, 1.0, 0.01) var popup_min_strength: float = 0.1
## Minimum seconds between two words.
@export_range(0.0, 1.0, 0.01) var popup_min_gap: float = 0.12
## How long a word stays on screen (seconds).
@export_range(0.2, 2.0, 0.05) var popup_duration: float = 0.6
## Letter height of the weakest and strongest words (pixels on a 720 wide screen).
@export_range(20, 300, 1) var popup_size_min: int = 72
@export_range(20, 300, 1) var popup_size_max: int = 128
## Text slammed across the screen when a pen goes over the edge.
@export var ring_out_text: String = "RING OUT!"
@export_range(0, 200, 1) var particles_at_max: int = 27
## Size of the biggest star/bolt/splat (world units, 1 = about 10 cm).
@export_range(0.05, 2.0, 0.05) var particle_size: float = 0.6
## Radius the table shock ring reaches at strength 1 (world units).
@export_range(0.0, 8.0, 0.1) var shock_ring_radius: float = 2.6
@export_range(0.05, 1.0, 0.01) var shock_ring_duration: float = 0.22
## Coloured streak behind a launched pen: how long it lingers (seconds) and how wide it is.
@export_range(0.0, 1.0, 0.01) var trail_duration: float = 0.3
@export_range(0.0, 1.0, 0.01) var trail_width: float = 0.14
@export var speed_lines_enabled: bool = true
## Launches weaker than this pull show no full-screen speed lines.
@export_range(0.0, 1.0, 0.01) var speed_lines_min_power: float = 0.4
@export_range(0.0, 1.0, 0.01) var speed_lines_duration: float = 0.2

@export_group("Audio")
## Pitch range applied to hit sounds from weak to strong.
@export_range(0.5, 2.0, 0.01) var hit_pitch_weak: float = 1.25
@export_range(0.5, 2.0, 0.01) var hit_pitch_strong: float = 0.8
@export_range(0.0, 0.5, 0.01) var pitch_jitter: float = 0.06
## Volume of the weakest hit in decibels (the strongest plays at 0).
@export_range(-40.0, 0.0, 0.5) var hit_volume_weak_db: float = -12.0
## Pitch of the charging hum at no pull and at full pull.
@export_range(0.5, 3.0, 0.01) var charge_pitch_min: float = 0.8
@export_range(0.5, 3.0, 0.01) var charge_pitch_max: float = 2.0
## Pitch wobble of the charging hum when the shot has full spin (0 = none).
@export_range(0.0, 0.5, 0.01) var charge_spin_wobble: float = 0.08
## Wobbles per second at full spin.
@export_range(0.5, 20.0, 0.5) var charge_spin_wobble_rate: float = 7.0
## Number of ratchet clicks over a full pull.
@export_range(0, 40, 1) var charge_ticks: int = 10
## Music speed-up during sudden death (1 = none).
@export_range(1.0, 1.5, 0.01) var sudden_death_music_pitch: float = 1.12

@export_group("Haptics")
@export var haptics_enabled: bool = true
@export_range(0, 200, 1) var haptic_ms_at_max: int = 60
