extends Node
## Autoload "Audio": plays every sound effect and song by name.
## Names, files and volumes live in data/feel/sfx_library.tres; no code needed to swap a sound.

const LIBRARY_PATH := "res://data/feel/sfx_library.tres"
## Master volume in the web build (decibels). Leaves room for several loud hits at once.
const WEB_HEADROOM_DB := -5.0
const BUS_SFX := &"SFX"
const BUS_MUSIC := &"Music"
## Most sounds that can play at once; the oldest is cut when exceeded.
const VOICES := 16
const MUSIC_FADE_TIME := 0.35
## Metadata key remembering which sound a player is on.
const VOICE_ID := &"sfx_id"
const SILENT_DB := -60.0

var library: SfxLibrary

var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _music: AudioStreamPlayer
var _music_id: StringName = &""
var _music_fade: Tween
var _loops: Dictionary[StringName, AudioStreamPlayer] = {}
var _known_coins: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(LIBRARY_PATH):
		library = load(LIBRARY_PATH) as SfxLibrary
	_ensure_bus(BUS_SFX)
	_ensure_bus(BUS_MUSIC)
	_ensure_master_limiter()
	if Config.is_headless():
		return
	for i in VOICES:
		_voices.append(_new_player(BUS_SFX))
	_music = _new_player(BUS_MUSIC)
	_apply_saved_volumes()
	Events.ui_sound.connect(_on_ui_sound)
	Events.item_unlocked.connect(func(_item_id: StringName) -> void: play_sfx(&"unlock"))
	_known_coins = SaveGame.get_coins()
	Events.coins_changed.connect(_on_coins_changed)


## Plays a sound once. volume_db is added to the library's volume, pitch multiplies.
func play_sfx(id: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if _voices.is_empty():
		return
	var entry := _find(id)
	if entry == null:
		return
	var player := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	_start(player, entry, volume_db, pitch)


## Cuts a sound short wherever it is playing.
func stop_sfx(id: StringName) -> void:
	for player in _voices:
		if player.playing and player.get_meta(VOICE_ID, &"") == id:
			player.stop()


## Starts a repeating sound, or just retunes its pitch if it is already playing.
func set_loop(id: StringName, pitch: float = 1.0) -> void:
	if _voices.is_empty():
		return
	var player: AudioStreamPlayer = _loops.get(id)
	if player == null:
		player = _new_player(BUS_SFX)
		_loops[id] = player
	if player.playing:
		player.pitch_scale = pitch
		return
	var entry := _find(id)
	if entry != null:
		_start(player, entry, 0.0, pitch)


func stop_loop(id: StringName) -> void:
	var player: AudioStreamPlayer = _loops.get(id)
	if player != null:
		player.stop()


## Switches to a song (fades the old one out). Does nothing if it is already playing.
func play_music(id: StringName) -> void:
	if _music == null or (id == _music_id and _music.playing):
		return
	var entry := _find(id)
	if entry == null:
		return
	_music_id = id
	_kill_music_fade()
	if not _music.playing:
		_start(_music, entry, 0.0, 1.0)
		return
	_music_fade = _fade_out_music()
	_music_fade.tween_callback(_start.bind(_music, entry, 0.0, 1.0))


func stop_music() -> void:
	_music_id = &""
	if _music == null or not _music.playing:
		return
	_kill_music_fade()
	_music_fade = _fade_out_music()
	_music_fade.tween_callback(_music.stop)


## Speeds the current song up or down (sudden death). Resets when the song changes.
func set_music_pitch(pitch: float) -> void:
	if _music != null:
		_music.pitch_scale = pitch


## Loudness of a bus (&"Master", &"SFX", &"Music"): 0 = silent, 1 = full.
func set_bus_volume(bus: StringName, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(index, linear <= 0.0)


func _find(id: StringName) -> SfxEntry:
	var entry: SfxEntry = library.find(id) if library != null else null
	if entry == null:
		push_warning("Audio: no sound called '%s' in %s" % [id, LIBRARY_PATH])
	return entry


func _start(player: AudioStreamPlayer, entry: SfxEntry, volume_db: float, pitch: float) -> void:
	player.stream = entry.pick_stream()
	player.volume_db = entry.volume_db + volume_db
	player.pitch_scale = maxf(0.05, pitch * (1.0 + randf_range(-entry.pitch_jitter, entry.pitch_jitter)))
	player.set_meta(VOICE_ID, entry.id)
	player.play()


func _new_player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


func _fade_out_music() -> Tween:
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_music, "volume_db", SILENT_DB, MUSIC_FADE_TIME)
	return tween


func _kill_music_fade() -> void:
	if _music_fade != null:
		_music_fade.kill()


func _apply_saved_volumes() -> void:
	if not SaveGame.has_method(&"get_setting"):
		return
	set_bus_volume(BUS_SFX, float(SaveGame.call(&"get_setting", "sfx_volume", 1.0)))
	set_bus_volume(BUS_MUSIC, float(SaveGame.call(&"get_setting", "music_volume", 1.0)))


## Coins going up jingle; spending already has its own button and unlock sounds.
func _on_coins_changed(total: int) -> void:
	if total > _known_coins:
		play_sfx(&"coin")
	_known_coins = total


func _on_ui_sound(kind: StringName) -> void:
	play_sfx(StringName("ui_" + kind))


static func _ensure_bus(bus: StringName) -> void:
	if AudioServer.get_bus_index(bus) != -1:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, &"Master")


## Keeps big pile-ups of hits loud without crackling on phone speakers.
## Browsers play sounds directly and skip bus effects, so the web build is turned down instead.
static func _ensure_master_limiter() -> void:
	if OS.has_feature("web"):
		AudioServer.set_bus_volume_db(0, WEB_HEADROOM_DB)
		return
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
