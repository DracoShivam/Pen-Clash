extends TestCase
## The sound library is complete, and looping sounds really loop.

const REQUIRED: Array[StringName] = [
	&"hit_light", &"hit_medium", &"hit_heavy", &"hit_tip", &"hit_prop", &"launch_whoosh",
	&"charge_loop", &"charge_tick", &"reposition_pick", &"reposition_drop", &"ring_out_stinger",
	&"fall_whistle", &"rescue_boing", &"floor_crash", &"turn_start", &"round_start", &"round_win", &"match_win",
	&"match_lose", &"sudden_death_alarm", &"countdown_beep", &"ui_click", &"ui_confirm", &"ui_back",
	&"ui_error", &"ui_tick", &"coin", &"unlock", &"music_menu", &"music_battle"]


func test_every_sound_has_streams() -> void:
	var library := load("res://data/feel/sfx_library.tres") as SfxLibrary
	check(library != null, "library loads")
	if library == null:
		return
	for id in REQUIRED:
		check(library.find(id) != null, "missing entry %s" % id)
	for entry in library.entries:
		check(not entry.streams.is_empty(), "%s has no streams" % entry.id)
		for stream in entry.streams:
			check(stream != null and stream.get_length() > 0.0, "%s has a broken stream" % entry.id)


func test_music_loops() -> void:
	var library := load("res://data/feel/sfx_library.tres") as SfxLibrary
	for id: StringName in [&"music_menu", &"music_battle", &"charge_loop"]:
		var wav := library.find(id).pick_stream() as AudioStreamWAV
		check_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD, String(id))
		check_near(float(wav.loop_end) / wav.mix_rate, wav.get_length(), 0.01, "%s loop end" % id)


func test_buses_and_volume() -> void:
	for bus: StringName in [&"SFX", &"Music"]:
		check(AudioServer.get_bus_index(bus) != -1, "bus %s" % bus)
	Audio.set_bus_volume(&"SFX", 0.5)
	check_near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX")), linear_to_db(0.5), 0.01, "volume")
	Audio.set_bus_volume(&"SFX", 1.0)
