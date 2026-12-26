class_name CoachMarks
extends CanvasLayer
## The first-match tutorial: speech bubbles and a pointing hand over the real controls.
## The match view asks prepare() whether this match needs it. What to teach when is decided
## in tutorial_steps.gd; this script only listens and draws.
##
## Command line: --tutorial          always run it, and do not remember that it was seen
##               --tutorial=pull     the same, starting at that step (aim, point, pull, move)

## step -> [shouted line, explanation]. Keep each on one line: a taller bubble covers the
## opponent. All wording is here, ready to be translated.
const TEXTS: Dictionary[StringName, Array] = {
	TutorialSteps.AIM: ["DRAG TO AIM", "Swipe to turn. Your flick goes where you look."],
	TutorialSteps.POINT: ["PICK WHERE TO FLICK", "The middle slides, the ends spin."],
	TutorialSteps.PULL: ["PULL BACK AND LET GO", "Longer pull, harder flick."],
	TutorialSteps.WIN: ["KNOCK THEM OFF THE TABLE TO WIN", ""],
	TutorialSteps.MOVE: ["STUCK? TAP MOVE TO REPOSITION", "Not twice in a row!"],
	TutorialSteps.RESCUED: ["NO KNOCKOUTS ON THE FIRST TURN", "The pen goes back on the table."],
}
const SKIP_TEXT := "SKIP"
## SaveGame setting that remembers the tutorial was seen.
const DONE_SETTING := "tutorial_done"
const EASY_BOT := &"easy"
const FORCE_ARG := "tutorial"
## Automated runs that must not be disturbed.
const QUIET_ARGS: Array[String] = ["autoplay", "shot", "view-shot"]

## Seconds the bubble waits at the start of a turn, so the turn banner is gone.
@export_range(0.0, 3.0, 0.05) var banner_wait: float = 1.0
## Distance from the top of the safe area to the bubble: just below the pause button.
@export_range(0.0, 600.0, 1.0) var bubble_top: float = 246.0
@export var skip_size: Vector2 = Vector2(124, 88)
@export_range(0.0, 400.0, 1.0) var skip_top: float = 144.0

var steps := TutorialSteps.new()
## Where the "seen" flag goes. Tests use their own.
var save: Node = SaveGame
## Off when started with --tutorial, so checks never touch the real profile.
var remembers: bool = true

var _match: MatchController
var _hud: MatchHud
var _seat: int = 0
var _config: MatchConfig
var _own_bot: BotProfile
var _own_names: PackedStringArray
var _wait: float = 0.0
var _bubble := CoachBubble.new()
var _pointer := CoachPointer.new()
var _skip: Button


## Returns the tutorial for this match, or null when it should not run. Call it before the
## match is set up: the bot is swapped for the easy one.
static func prepare(config: MatchConfig) -> CoachMarks:
	var forced := Config.has_arg(FORCE_ARG)
	if not is_wanted(config, forced, SaveGame):
		return null
	var coach := CoachMarks.new()
	coach.remembers = not forced
	coach._calm_the_bot(config)
	return coach


## Only for one human against a bot who has not seen it. forced ignores the rest.
static func is_wanted(config: MatchConfig, forced: bool, profile: Node) -> bool:
	if config == null or config.mode != &"bot" or not config.authoritative:
		return false
	if config.controllers.count(MatchConfig.CONTROLLER_HUMAN) != 1 or not config.controllers.has(MatchConfig.CONTROLLER_BOT):
		return false
	if forced:
		return true
	if Config.is_headless() or QUIET_ARGS.any(Config.has_arg):
		return false
	return not bool(profile.call(&"get_setting", DONE_SETTING, false))


## Makes the next bot match teach again (settings screen).
static func forget(profile: Node) -> void:
	profile.call(&"set_setting", DONE_SETTING, false)
	profile.call(&"save")


## Starts listening. Call it before the match starts.
func begin(match_controller: MatchController, hud: MatchHud, seat: int) -> void:
	_match = match_controller
	_hud = hud
	_seat = seat
	_match.turn_timed_out.connect(func(_player: int) -> void: steps.on_timed_out())
	Events.turn_started.connect(_on_turn_started)
	Events.aim_changed.connect(_on_aim_changed)
	Events.pen_launched.connect(_on_pen_launched)
	Events.pen_repositioned.connect(_on_pen_repositioned)
	Events.impact.connect(_on_impact)
	Events.pen_rescued.connect(_on_pen_rescued)
	Events.match_ended.connect(_on_match_ended)
	steps.start_at(StringName(Config.get_arg(FORCE_ARG)))


func _ready() -> void:
	# Above the HUD, and awake in the pause menu so it can get out of the way.
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	_skip = HudKit.button(SKIP_TEXT, Style.PAPER, 34, skip_size)
	_skip.pressed.connect(steps.skip)
	for part: Control in [_pointer, _bubble, _skip]:
		add_child(part)
	_bubble.rotation_degrees = -Style.TILT_DEG * 0.4
	_bubble.hide()
	_pointer.hide()
	steps.changed.connect(_on_step_changed)
	steps.finished.connect(_on_finished)


func _exit_tree() -> void:
	# A rematch reuses the config: give the player the bot they picked.
	if _config:
		_config.bot_profile = _own_bot
		_config.player_names = _own_names


func _calm_the_bot(config: MatchConfig) -> void:
	var easy := Catalog.get_bot(EASY_BOT)
	if easy == null or config.bot_profile == easy:
		return
	_config = config
	_own_bot = config.bot_profile
	_own_names = config.player_names.duplicate()
	config.bot_profile = easy
	var bot_seat := config.controllers.find(MatchConfig.CONTROLLER_BOT)
	if bot_seat < config.player_names.size():
		config.player_names[bot_seat] = "%s BOT" % easy.display_name.to_upper()


func _process(delta: float) -> void:
	if _hud == null or steps.is_finished:
		return
	_wait = maxf(_wait - delta, 0.0)
	var covered := _hud.is_overlay_open()
	_skip.visible = not covered
	var safe := _safe_rect()
	_skip.position = safe.position + Vector2(0.0, skip_top)
	var target := _find_control(steps.current)
	if _needs_control(steps.current) and target == null:
		steps.complete(steps.current)
		return
	# Controls are hidden while the player repositions; so are the hints about them.
	var is_showing := steps.current != TutorialSteps.NONE and _wait <= 0.0 and not covered \
		and (target == null or target.is_visible_in_tree())
	if is_showing and not _bubble.visible:
		_bubble.show()
		Style.pop_in(_bubble)
	_bubble.visible = is_showing
	_bubble.position = Vector2(safe.get_center().x - _bubble.size.x * 0.5, safe.position.y + bubble_top)
	_pointer.visible = is_showing and _aim_pointer(steps.current, target, safe)


## Points the hand at the control. Returns false when this step has nothing to point at.
func _aim_pointer(step: StringName, target: Control, safe: Rect2) -> bool:
	_pointer.show_path = step == TutorialSteps.AIM
	_pointer.both_ways = step != TutorialSteps.PULL
	if step == TutorialSteps.AIM:
		var y := target.global_position.y - 104.0 if target else safe.get_center().y + safe.size.y * 0.1
		_point(Vector2(safe.get_center().x - 170.0, y), Vector2(safe.get_center().x + 170.0, y), 0.0)
		return true
	if target == null:
		return false
	var rect := target.get_global_rect()
	match step:
		TutorialSteps.POINT:
			var reach := Vector2(rect.size.x * 0.3, 0.0)
			var top := Vector2(rect.get_center().x, rect.position.y - 2.0)
			_point(top - reach, top + reach, PI)
		TutorialSteps.PULL:
			var pull := target as PullHandle
			var knob := Vector2(rect.get_center().x + pull.knob_radius + 14.0, rect.position.y + PullHandle.KNOB_Y)
			_point(knob, knob + Vector2(0.0, pull.knob_travel), -PI * 0.5)
		TutorialSteps.MOVE:
			var above := Vector2(rect.get_center().x, rect.position.y - 6.0)
			_point(above, above - Vector2(0.0, 18.0), PI)
	return true


func _point(from: Vector2, to: Vector2, facing: float) -> void:
	_pointer.from = from
	_pointer.to = to
	_pointer.facing = facing


static func _needs_control(step: StringName) -> bool:
	return step in [TutorialSteps.POINT, TutorialSteps.PULL, TutorialSteps.MOVE]


## The control a step talks about, or null. Aiming happens just above the pen strip.
func _find_control(step: StringName) -> Control:
	match step:
		TutorialSteps.AIM, TutorialSteps.POINT:
			return _find_by_class("PenStrip")
		TutorialSteps.PULL:
			return _find_by_class("PullHandle")
		TutorialSteps.MOVE:
			return _hud.get(&"_move_button") as Control
	return null


func _find_by_class(type: String) -> Control:
	var found := _hud.find_children("*", type, true, false)
	return found[0] as Control if not found.is_empty() else null


## The HUD already keeps clear of notches: its controls hang in a container of that size.
func _safe_rect() -> Rect2:
	var handle := _find_by_class("PullHandle")
	if handle and handle.get_parent() is Control:
		return (handle.get_parent() as Control).get_global_rect()
	return get_viewport().get_visible_rect().grow(-_hud.edge_margin)


func _on_step_changed(step: StringName) -> void:
	_bubble.hide()
	_pointer.hide()
	if TEXTS.has(step):
		_bubble.say(TEXTS[step][0], TEXTS[step][1])


func _on_finished(skipped: bool) -> void:
	if remembers:
		save.call(&"set_setting", DONE_SETTING, true)
		save.call(&"save")
		Events.analytics_event.emit(&"tutorial_finished", {"skipped": skipped})
	_bubble.hide()
	_pointer.hide()
	queue_free()


func _on_turn_started(player_index: int, _turn_number: int) -> void:
	_wait = banner_wait
	steps.on_turn_started(player_index == _seat, _match.can_reposition(player_index))


func _on_aim_changed(player_index: int, yaw: float, _power01: float, spin: float) -> void:
	if player_index == _seat:
		steps.on_aim(yaw, spin)


func _on_pen_launched(player_index: int, _power01: float) -> void:
	steps.on_launched(player_index == _seat)


func _on_pen_repositioned(player_index: int, _position: Vector3) -> void:
	steps.on_repositioned(player_index == _seat)


func _on_impact(info: ImpactInfo) -> void:
	if info.kind == &"pen":
		steps.on_pen_hit()


func _on_pen_rescued(_player_index: int, _position: Vector3) -> void:
	steps.on_rescued()


func _on_match_ended(_winner_index: int, _scores: PackedInt32Array) -> void:
	steps.on_match_ended()
