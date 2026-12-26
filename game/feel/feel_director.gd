extends Node
## Autoload "Feel": turns gameplay events into oomph - hit-stop, shake, impact frames,
## comic words, particles, sound and vibration. Gameplay never calls this; it listens to
## Events. Every number comes from Config.feel (data/feel/default_feel.tres).
## Try changes in game/feel/feel_lab.tscn.

const MUSIC_MENU := &"music_menu"
const MUSIC_BATTLE := &"music_battle"
const CHARGE_LOOP := &"charge_loop"
## Pull below this counts as "not charging".
const CHARGE_MIN_POWER := 0.02
## Longest real frame time used for effects, so a loading hitch does not skip them (seconds).
const MAX_REAL_DELTA := 0.034
## How long each jingle keeps the next one waiting (seconds), so they never pile up.
const RING_OUT_JINGLE_HOLD := 0.9
const ROUND_JINGLE_HOLD := 0.8
const MATCH_JINGLE_HOLD := 2.4

## Tests set this to run the time and shake logic without a window.
var force_active: bool = false

var _dilator := TimeDilator.new()
var _shaker := ScreenShaker.new()
var _stage: VfxStage
var _match: MatchController
var _last_ticks_usec: int = 0
var _now: float = 0.0
var _next_popup_at: float = 0.0
var _next_frame_at: float = 0.0
var _jingles_free_at: float = 0.0
## Changes with every match opened or closed, so late jingles of an old match are dropped.
var _match_serial: int = 0
## What each player's pen wears in this match, by player index.
var _loadouts: Array[Loadout] = []
var _charge_tick: int = 0
var _charge_power: float = 0.0
var _charge_spin: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_ticks_usec = Time.get_ticks_usec()
	if not Config.is_headless():
		_stage = VfxStage.new()
		add_child(_stage)
	Events.impact.connect(play_impact)
	Events.aim_changed.connect(_on_aim_changed)
	Events.pen_launched.connect(_on_pen_launched)
	Events.pen_repositioned.connect(_on_pen_repositioned)
	Events.pen_ring_out.connect(_on_pen_ring_out)
	Events.pen_fell.connect(_on_pen_fell)
	Events.pen_rescued.connect(_on_pen_rescued)
	Events.match_started.connect(_on_match_started)
	Events.round_started.connect(_on_round_started)
	Events.turn_started.connect(_on_turn_started)
	Events.round_ended.connect(_on_round_ended)
	Events.match_ended.connect(_on_match_ended)
	Events.sudden_death_started.connect(_on_sudden_death_started)
	get_tree().scene_changed.connect(reset)


func _exit_tree() -> void:
	_dilator.cancel()


func _process(_delta: float) -> void:
	var ticks := Time.get_ticks_usec()
	var real_delta := (ticks - _last_ticks_usec) / 1_000_000.0
	_last_ticks_usec = ticks
	_now += real_delta
	_dilator.tick(real_delta)
	var effect_delta := minf(real_delta, MAX_REAL_DELTA)
	if _charge_power > 0.0:
		_update_charge_loop()
	_shaker.tick(effect_delta, Config.feel, _player_setting("shake", 1.0))
	if _stage != null:
		_stage.tick(effect_delta)


## World-space offset the camera adds to its position every frame.
func get_shake_offset() -> Vector3:
	return _shaker.offset


## Camera roll to add, in radians.
func get_shake_roll() -> float:
	return _shaker.roll


## Degrees to add to the camera field of view.
func get_fov_kick() -> float:
	return _shaker.fov


## Plays the full reaction to one hit. Called for every Events.impact; tools may call it too.
func play_impact(info: ImpactInfo) -> void:
	if not _is_active():
		return
	var feel := Config.feel
	var is_pen_hit := info.kind == &"pen"
	var weight := info.strength * (1.0 if is_pen_hit else feel.prop_hit_scale)
	_hit_stop(info, weight)
	_shaker.kick(weight * (feel.tip_shake_bonus if info.is_tip_hit else 1.0), info.direction)
	_shaker.kick_fov(feel.fov_kick * weight)
	_vibrate(weight)
	_play_hit_sound(info)
	if _stage != null:
		_show_impact(info, is_pen_hit)


## Stops every running effect and restores normal game speed.
func reset() -> void:
	_dilator.cancel()
	_shaker.reset()
	_stop_charge()
	if _stage != null:
		_stage.clear()


# --- Hits ------------------------------------------------------------------------

func _hit_stop(info: ImpactInfo, weight: float) -> void:
	var feel := Config.feel
	if not feel.hitstop_enabled or weight < feel.hitstop_threshold:
		return
	var seconds := lerpf(feel.hitstop_min, feel.hitstop_max, weight)
	if info.is_tip_hit:
		seconds *= feel.tip_hitstop_bonus
	_dilator.freeze(feel.hitstop_time_scale, seconds)


func _play_hit_sound(info: ImpactInfo) -> void:
	var feel := Config.feel
	var id := &"hit_prop"
	if info.kind == &"pen":
		id = [&"hit_light", &"hit_medium", &"hit_heavy"][_tier(info.strength)]
	var pitch := lerpf(feel.hit_pitch_weak, feel.hit_pitch_strong, info.strength)
	pitch *= 1.0 + randf_range(-feel.pitch_jitter, feel.pitch_jitter)
	var volume := lerpf(feel.hit_volume_weak_db, 0.0, sqrt(info.strength))
	Audio.play_sfx(id, volume, pitch)
	if info.is_tip_hit:
		Audio.play_sfx(&"hit_tip", volume)


func _show_impact(info: ImpactInfo, is_pen_hit: bool) -> void:
	var feel := Config.feel
	var player_color := Style.player_color(info.attacker_index) if info.attacker_index >= 0 else Style.PAPER
	if info.kind == &"land":
		_stage.dust(info.position, info.strength)
		return
	var cosmetic := _get_cosmetic(info.attacker_index, CosmeticDef.Slot.HIT_EFFECT)
	var spark_color := _cosmetic_color(cosmetic, info.attacker_index, Style.YELLOW)
	var colors: Array[Color] = [player_color, spark_color, Style.PAPER]
	_stage.impact_burst(info, colors, cosmetic)
	var frame_threshold := feel.impact_frame_tip_threshold if info.is_tip_hit else feel.impact_frame_threshold
	if is_pen_hit and info.strength >= frame_threshold:
		_impact_frame(info.position, player_color if info.is_tip_hit else feel.impact_frame_color_a)
	if feel.popups_enabled and info.strength >= feel.popup_min_strength and _now >= _next_popup_at:
		_next_popup_at = _now + feel.popup_min_gap
		_popup(info, player_color, is_pen_hit, cosmetic)


func _popup(info: ImpactInfo, player_color: Color, is_pen_hit: bool, cosmetic: CosmeticDef) -> void:
	var feel := Config.feel
	var tier := _tier(info.strength)
	var words: PackedStringArray = [feel.popup_words_weak, feel.popup_words_medium, feel.popup_words_strong][tier]
	if not is_pen_hit:
		words = feel.popup_words_prop
	elif cosmetic != null and not cosmetic.hit_words.is_empty():
		words = cosmetic.hit_words
	elif info.is_tip_hit:
		words = feel.popup_words_tip
	if words.is_empty():
		return
	var burst: Color = [Style.PAPER, Style.YELLOW, Style.ORANGE][tier]
	var burst_inner: Color = Style.YELLOW if tier == 0 else Style.PAPER
	var size := info.strength * (1.0 if is_pen_hit else feel.prop_hit_scale)
	_stage.popup(words[randi() % words.size()], info.position, size, player_color, burst, burst_inner)


func _impact_frame(at: Vector3, light: Color) -> void:
	var feel := Config.feel
	if not feel.impact_frames_enabled or _now < _next_frame_at:
		return
	_next_frame_at = _now + feel.impact_frame_min_gap
	_stage.impact_frame(at, light, feel.impact_frame_color_b, feel.impact_frame_duration)


## 0 weak, 1 medium, 2 strong.
func _tier(strength: float) -> int:
	if strength >= Config.feel.popup_strong_threshold:
		return 2
	return 1 if strength >= Config.feel.popup_medium_threshold else 0


# --- Turns -----------------------------------------------------------------------

func _on_aim_changed(_player_index: int, _yaw: float, power01: float, spin: float) -> void:
	if power01 < CHARGE_MIN_POWER:
		_stop_charge()
		return
	_charge_power = power01
	_charge_spin = clampf(absf(spin), 0.0, 1.0)
	_update_charge_loop()
	var tick := floori(power01 * Config.feel.charge_ticks)
	if tick != _charge_tick:
		_charge_tick = tick
		Audio.play_sfx(&"charge_tick", 0.0, _charge_pitch())


## Runs every frame so the spin wobble continues while the finger holds still.
func _update_charge_loop() -> void:
	var feel := Config.feel
	var wobble := sin(_now * TAU * feel.charge_spin_wobble_rate) * feel.charge_spin_wobble * _charge_spin
	Audio.set_loop(CHARGE_LOOP, _charge_pitch() * (1.0 + wobble))


func _charge_pitch() -> float:
	return lerpf(Config.feel.charge_pitch_min, Config.feel.charge_pitch_max, _charge_power)


func _stop_charge() -> void:
	_charge_power = 0.0
	_charge_tick = 0
	Audio.stop_loop(CHARGE_LOOP)


func _on_pen_launched(player_index: int, power01: float) -> void:
	if not _is_active():
		return
	var feel := Config.feel
	_stop_charge()
	_shaker.kick(feel.launch_shake * power01)
	_shaker.kick_fov(feel.launch_fov_kick * power01)
	Audio.play_sfx(&"launch_whoosh", lerpf(-10.0, 0.0, power01), lerpf(0.85, 1.2, power01))
	var pen := _get_pen(player_index)
	if _stage == null or pen == null:
		return
	if feel.trail_duration > 0.0:
		var cosmetic := _get_cosmetic(player_index, CosmeticDef.Slot.TRAIL)
		_stage.trail(pen, player_index, cosmetic, _cosmetic_color(cosmetic, player_index, Style.player_color(player_index)))
	if feel.speed_lines_enabled and power01 >= feel.speed_lines_min_power:
		_stage.speed_lines(power01, Style.player_color(player_index), feel.speed_lines_duration)


func _on_pen_repositioned(_player_index: int, position: Vector3) -> void:
	Audio.play_sfx(&"reposition_drop")
	if _stage != null:
		_stage.dust(position, 0.4)


func _on_turn_started(player_index: int, _turn_number: int) -> void:
	_stop_charge()
	Audio.play_sfx(&"turn_start", 0.0, 1.0 if player_index == 0 else 0.84)


# --- Ring-out --------------------------------------------------------------------

func _on_pen_ring_out(player_index: int, position: Vector3) -> void:
	if not _is_active():
		return
	var feel := Config.feel
	_dilator.slow(feel.ko_slowmo_scale, feel.ko_slowmo_duration)
	_shaker.kick(feel.ring_out_shake)
	_shaker.kick_fov(feel.ring_out_fov_kick)
	_vibrate(1.0)
	_play_jingle(&"ring_out_stinger", RING_OUT_JINGLE_HOLD)
	Audio.play_sfx(&"fall_whistle")
	if _stage != null:
		_impact_frame(position, Style.YELLOW)
		_show_ring_out_cosmetic(player_index, position)
		if feel.popups_enabled:
			_stage.ring_out_banner(feel.ring_out_text, Style.player_color(1 - player_index), feel.ko_slowmo_duration)


## The pen is put back on the table: call off the knock-out drama and boing instead.
func _on_pen_rescued(player_index: int, position: Vector3) -> void:
	_dilator.cancel()
	_shaker.reset()
	_jingles_free_at = _now
	Audio.stop_sfx(&"ring_out_stinger")
	Audio.stop_sfx(&"fall_whistle")
	Audio.play_sfx(&"rescue_boing")
	if _stage == null:
		return
	var feel := Config.feel
	_stage.cancel_ring_out()
	_stage.dust(position, feel.rescue_size)
	if feel.popups_enabled and not feel.popup_words_rescue.is_empty():
		var word := feel.popup_words_rescue[randi() % feel.popup_words_rescue.size()]
		_stage.popup(word, position, feel.rescue_size, Style.player_color(player_index), Style.YELLOW, Style.PAPER)


func _on_pen_fell(player_index: int) -> void:
	if not _is_active():
		return
	_shaker.kick(Config.feel.floor_crash_shake)
	Audio.play_sfx(&"floor_crash")
	var pen := _get_pen(player_index)
	if _stage != null and pen != null:
		var cosmetic := _get_cosmetic(player_index, CosmeticDef.Slot.RING_OUT_EFFECT)
		_stage.dust(pen.global_position, cosmetic.ring_out_size if cosmetic != null else 1.0)


## The pen that goes over the edge shows its own effect.
func _show_ring_out_cosmetic(player_index: int, position: Vector3) -> void:
	var cosmetic := _get_cosmetic(player_index, CosmeticDef.Slot.RING_OUT_EFFECT)
	if cosmetic == null:
		return
	var color := _cosmetic_color(cosmetic, player_index, Style.PAPER)
	var colors: Array[Color] = [color, Style.player_color(player_index), Style.PAPER]
	_stage.ring_out_burst(position, cosmetic, colors)


# --- Match flow --------------------------------------------------------------------

func _on_match_started(match_controller: MatchController) -> void:
	reset()
	_match = match_controller
	_read_loadouts(match_controller.config)
	_match_serial += 1
	_jingles_free_at = 0.0
	if not _match.tree_exiting.is_connected(_on_match_closed):
		_match.tree_exiting.connect(_on_match_closed.bind(_match))
	Audio.play_music(MUSIC_BATTLE)


func _on_match_closed(closed: MatchController) -> void:
	if closed != _match:
		return
	_match = null
	_loadouts.clear()
	_match_serial += 1
	_jingles_free_at = 0.0
	reset()
	Audio.play_music(MUSIC_MENU)


func _on_round_started(_round_index: int) -> void:
	Audio.set_music_pitch(1.0)
	_play_jingle(&"round_start", ROUND_JINGLE_HOLD)


func _on_sudden_death_started() -> void:
	Audio.play_sfx(&"sudden_death_alarm")
	Audio.set_music_pitch(Config.feel.sudden_death_music_pitch)


func _on_round_ended(winner_index: int, _scores: PackedInt32Array) -> void:
	_stop_charge()
	if winner_index >= 0:
		_play_jingle(&"round_win", ROUND_JINGLE_HOLD)


## Slow-mo is left to run out by itself, so the winning knock-out keeps its moment.
func _on_match_ended(winner_index: int, _scores: PackedInt32Array) -> void:
	_play_victory_pose(winner_index)
	Audio.stop_music()
	_play_jingle(&"match_lose" if _is_local_defeat(winner_index) else &"match_win", MATCH_JINGLE_HOLD)
	_after_jingles(func() -> void: Audio.play_music(MUSIC_MENU))


func _play_victory_pose(winner_index: int) -> void:
	var cosmetic := _get_cosmetic(winner_index, CosmeticDef.Slot.VICTORY_POSE)
	var pen := _get_pen(winner_index)
	if cosmetic != null and pen != null and pen.visual != null and pen.visual.has_method(&"play_victory"):
		pen.visual.call(&"play_victory", cosmetic)


## true when someone on this device played and none of them won.
func _is_local_defeat(winner_index: int) -> bool:
	if _match == null:
		return false
	var has_local_player := false
	for controller in _match.controllers:
		if controller != null and controller.is_local_human():
			has_local_player = true
			if controller.player_index == winner_index:
				return false
	return has_local_player


## Queues a jingle behind the ones already playing.
func _play_jingle(id: StringName, hold: float) -> void:
	if Config.is_headless():
		return
	_after_jingles(func() -> void: Audio.play_sfx(id))
	_jingles_free_at = maxf(_jingles_free_at, _now) + hold


## Runs an action once the queued jingles are done, unless the match is gone by then.
func _after_jingles(action: Callable) -> void:
	var delay := _jingles_free_at - _now
	if delay <= 0.0:
		action.call()
		return
	var serial := _match_serial
	var timer := get_tree().create_timer(delay, true, false, true)
	timer.timeout.connect(func() -> void:
		if serial == _match_serial:
			action.call())


# --- Helpers -----------------------------------------------------------------------

func _is_active() -> bool:
	return force_active or not Config.is_headless()


func _get_pen(player_index: int) -> PenBody:
	return _match.get_pen(player_index) if is_instance_valid(_match) else null


func _read_loadouts(config: MatchConfig) -> void:
	_loadouts.clear()
	if config != null:
		for player_index in config.pens.size():
			_loadouts.append(config.get_loadout(player_index))


## The item a player's pen wears in a slot, or null for the standard effect.
func _get_cosmetic(player_index: int, slot: CosmeticDef.Slot) -> CosmeticDef:
	if player_index < 0 or player_index >= _loadouts.size():
		return null
	return _loadouts[player_index].get_cosmetic(slot)


func _cosmetic_color(cosmetic: CosmeticDef, player_index: int, standard: Color) -> Color:
	return cosmetic.resolve_color(player_index, _loadouts[player_index].skin) if cosmetic != null else standard


func _vibrate(strength: float) -> void:
	var feel := Config.feel
	var milliseconds := roundi(feel.haptic_ms_at_max * strength)
	if feel.haptics_enabled and milliseconds > 0 and _player_setting("haptics", true):
		Input.vibrate_handheld(milliseconds)


func _player_setting(key: String, default_value: Variant) -> Variant:
	return SaveGame.call(&"get_setting", key, default_value) if SaveGame.has_method(&"get_setting") else default_value
