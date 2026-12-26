class_name BotController
extends PlayerController
## Plays a seat with BotBrain. Pretends to think for a moment and swings its aim
## visibly (through Events.aim_changed) so people can read what is coming.

## Fraction of the think time spent idle before the bot starts to aim.
const AIM_STARTS_AT := 0.35
## How far off (radians) the aim starts before swinging onto the target.
const AIM_SWING := 0.7

var profile: BotProfile
## true = decide at once, no think time or aim animation (simulator).
var instant: bool = false
var rng := RandomNumberGenerator.new()

var _is_my_turn: bool = false
var _command: TurnCommand
var _think_total: float = 0.0
var _think_elapsed: float = 0.0


func _ready() -> void:
	# Godot switches _physics_process on when a node becomes ready; only think on our turn.
	set_physics_process(_is_my_turn)


func bind(p_match: MatchController, p_player_index: int) -> void:
	super(p_match, p_player_index)
	if profile == null:
		profile = Catalog.default_bot()
	if p_match.config and p_match.config.rng_seed != 0:
		rng.seed = hash([p_match.config.rng_seed, p_player_index])


func begin_turn() -> void:
	_is_my_turn = true
	_command = null
	_think_elapsed = 0.0
	_think_total = 0.0 if instant else rng.randf_range(profile.think_time_min, profile.think_time_max)
	set_physics_process(true)


func end_turn() -> void:
	_is_my_turn = false
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if _command == null:
		_command = BotBrain.decide(match_controller, player_index, profile, rng)
	_think_elapsed += delta
	if _think_elapsed < _think_total:
		_animate_aim()
		return
	set_physics_process(false)
	if not match_controller.submit_command(_command):
		# Only a reposition can be refused (spot no longer free): shoot instead.
		match_controller.submit_command(BotBrain.decide_attack(match_controller, player_index, profile, rng))


func _animate_aim() -> void:
	if _command.type != TurnCommand.Type.ATTACK:
		return
	var t := smoothstep(AIM_STARTS_AT, 1.0, _think_elapsed / _think_total)
	var yaw := _command.yaw + AIM_SWING * (1.0 - t)
	Events.aim_changed.emit(player_index, yaw, _command.power01 * t, _command.spin * t)
