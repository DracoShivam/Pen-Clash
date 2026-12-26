class_name BotProfile
extends Resource
## AI difficulty. Also used by the headless simulator for balance runs.

@export var id: StringName = &""
@export var display_name: String = "Bot"
## Random aim error in degrees (0 = perfect).
@export_range(0.0, 45.0, 0.5) var aim_error_deg: float = 6.0
## Random power error as a fraction (0.1 = +/-10%).
@export_range(0.0, 0.5, 0.01) var power_error: float = 0.1
## 0 = never repositions, 1 = repositions whenever it thinks it helps.
@export_range(0.0, 1.0, 0.05) var reposition_willingness: float = 0.6
## 0 = reckless (will fly off the table), 1 = always keeps a safe stopping distance.
@export_range(0.0, 1.0, 0.05) var caution: float = 0.7
## Seconds the bot pretends to think (ignored by the simulator).
@export var think_time_min: float = 0.7
@export var think_time_max: float = 1.6

@export_group("Search")
## Aim directions considered per turn, fanned around the opponent. More = finds better shots, costs CPU.
@export_range(5, 91, 2) var yaw_samples: int = 21
## Chance per turn (0..1) that the bot is in the mood for a helicopter: it then favours
## flicking its pen near an end over a slightly better plain shove.
@export_range(0.0, 1.0, 0.05) var end_flick_taste: float = 0.5
## Flick points along the pen considered per direction. 1 = middle only,
## 3 = tail/middle/tip, 5 = also halfway points.
@export_range(1, 9, 2) var spin_samples: int = 3
## Pull amounts considered per direction.
@export_range(2, 12, 1) var power_samples: int = 6
## With a shot scoring at least this, the bot always attacks. Below it, it may reposition
## if that helps. A likely ring-out scores about 1, a glancing tap about 0.2.
@export_range(0.0, 1.0, 0.05) var good_shot_score: float = 0.6
