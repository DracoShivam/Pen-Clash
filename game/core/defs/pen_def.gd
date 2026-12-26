class_name PenDef
extends Resource
## One pen class. Designers: duplicate an existing file in res://data/pens/, change
## the numbers, and it shows up in the game automatically (see docs/kb/designer-guide.md).

@export_group("Identity")
## Unique id, lowercase, no spaces. Used by saves, network and the simulator.
@export var id: StringName = &""
@export var display_name: String = "Pen"
## Short class label shown on the card, e.g. "Tank", "Speedster".
@export var archetype: String = "Balanced"
@export_multiline var description: String = ""

@export_group("Body")
## Tip-to-tail length in world units (1 unit is roughly 10 cm).
@export_range(0.6, 2.5, 0.05) var length: float = 1.5
## Barrel radius. Fatter pens are easier to hit and harder to slip past.
@export_range(0.04, 0.4, 0.01) var radius: float = 0.1
## Heavier pens shove lighter pens further in a collision.
@export_range(0.2, 6.0, 0.05) var mass: float = 1.0

@export_group("Launch")
## Speed (units/second) at 100% pull.
@export_range(4.0, 40.0, 0.5) var max_launch_speed: float = 18.0
## Speed at the weakest allowed pull.
@export_range(0.5, 10.0, 0.5) var min_launch_speed: float = 3.0
## Spin (radians/second) from a full-power flick on the very end of the pen, square to
## it. About 6.3 = one turn per second. Pens should SPIN: this is the look of pen fight.
@export_range(0.0, 60.0, 0.5) var flick_spin: float = 24.0
## Fraction of launch speed lost at full spin (an off-centre flick trades distance for spin).
@export_range(0.0, 0.8, 0.05) var spin_speed_cost: float = 0.35

@export_group("Combat")
## Multiplier on knockback this pen deals.
@export_range(0.3, 3.0, 0.05) var power: float = 1.0
## Divider on knockback this pen receives. 2.0 = takes half knockback.
@export_range(0.3, 3.0, 0.05) var resistance: float = 1.0
## Extra knockback multiplier when this pen spears end-first (travelling along its own length).
@export_range(1.0, 3.0, 0.05) var tip_bonus: float = 1.25
## Fraction of its own speed the pen keeps after hitting another pen (0 = stops dead).
@export_range(0.0, 1.0, 0.05) var recoil_keep: float = 0.35
## How much spin a hit from this pen adds to the victim.
@export_range(0.0, 3.0, 0.05) var spin_on_hit: float = 1.0

@export_group("Glide")
## Higher = stops sooner after a launch.
@export_range(0.2, 6.0, 0.05) var linear_damp: float = 1.6
## Higher = stops spinning sooner.
@export_range(0.2, 8.0, 0.05) var angular_damp: float = 2.5
## Bounciness against props and other pens (0 = dead, 1 = super ball).
@export_range(0.0, 1.0, 0.05) var bounce: float = 0.3

@export_group("Presentation")
## Visual scene (see docs/kb/art-pipeline.md). A plain capsule is used if missing.
@export_file("*.tscn") var model_scene_path: String = ""
@export var default_skin: SkinDef
@export var skins: Array[SkinDef] = []
@export var icon: Texture2D

@export_group("Store")
@export var unlocked_by_default: bool = true
@export var price_coins: int = 0
@export var price_gems: int = 0
@export_enum("Common", "Rare", "Epic", "Legendary") var rarity: int = 0


## Launch speed for a pull amount in 0..1. `lever` (0..1) is how off-centre the flick
## is (|flick point| x how square the flick is to the pen): spin costs distance.
func launch_speed(power01: float, lever: float = 0.0) -> float:
	var straight := lerpf(min_launch_speed, max_launch_speed, clampf(power01, 0.0, 1.0))
	return straight * (1.0 - spin_speed_cost * clampf(absf(lever), 0.0, 1.0))


## Spin speed (radians/second, positive = counter-clockwise seen from above) for a flick.
## `signed_lever` in -1..1 = flick point x sine of the angle from the pen's facing to the
## flick direction (the physics owner computes it from the real geometry).
func launch_spin(power01: float, signed_lever: float) -> float:
	return flick_spin * clampf(signed_lever, -1.0, 1.0) * lerpf(0.5, 1.0, clampf(power01, 0.0, 1.0))
