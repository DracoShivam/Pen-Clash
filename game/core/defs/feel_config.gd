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

@export_group("Screen Shake")
@export var shake_enabled: bool = true
## Global multiplier (also exposed to players as an accessibility setting).
@export_range(0.0, 3.0, 0.05) var shake_intensity: float = 1.0
@export_range(0.0, 2.0, 0.01) var shake_max_offset: float = 0.4
@export_range(0.0, 15.0, 0.1) var shake_max_roll_deg: float = 3.5
## How fast shake dies down (higher = shorter).
@export_range(0.5, 20.0, 0.1) var shake_decay: float = 5.5
@export_range(5.0, 60.0, 1.0) var shake_frequency: float = 28.0

@export_group("Impact Frames")
@export var impact_frames_enabled: bool = true
## Minimum strength for the full-screen comic flash.
@export_range(0.0, 1.0, 0.01) var impact_frame_threshold: float = 0.5
@export_range(0.0, 0.4, 0.005) var impact_frame_duration: float = 0.08
@export var impact_frame_color_a: Color = Color.WHITE
@export var impact_frame_color_b: Color = Color.BLACK

@export_group("Camera")
## Field-of-view punch on impact, degrees at strength 1.
@export_range(0.0, 30.0, 0.5) var fov_kick: float = 9.0
@export_range(0.5, 20.0, 0.1) var fov_kick_recover: float = 6.0
## Slow motion when a pen goes over the edge.
@export_range(0.05, 1.0, 0.01) var ko_slowmo_scale: float = 0.22
@export_range(0.0, 3.0, 0.05) var ko_slowmo_duration: float = 0.9

@export_group("Popups & Particles")
@export var popups_enabled: bool = true
## Comic words by strength tier (weak to strong).
@export var popup_words_weak: PackedStringArray = ["TIK!", "TAP!", "CLACK!"]
@export var popup_words_medium: PackedStringArray = ["BAM!", "POW!", "WHAM!"]
@export var popup_words_strong: PackedStringArray = ["KABOOM!", "SMAAASH!", "KRAK-OW!"]
@export_range(0.0, 1.0, 0.01) var popup_medium_threshold: float = 0.35
@export_range(0.0, 1.0, 0.01) var popup_strong_threshold: float = 0.7
@export_range(0, 200, 1) var particles_at_max: int = 48
@export var speed_lines_enabled: bool = true

@export_group("Audio")
## Pitch range applied to hit sounds from weak to strong.
@export_range(0.5, 2.0, 0.01) var hit_pitch_weak: float = 1.25
@export_range(0.5, 2.0, 0.01) var hit_pitch_strong: float = 0.8
@export_range(0.0, 0.5, 0.01) var pitch_jitter: float = 0.06

@export_group("Haptics")
@export var haptics_enabled: bool = true
@export_range(0, 200, 1) var haptic_ms_at_max: int = 60
