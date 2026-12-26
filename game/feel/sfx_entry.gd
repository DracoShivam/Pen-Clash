class_name SfxEntry
extends Resource
## One named sound. Give it several streams and a random one plays each time.

## Name used in code, e.g. &"hit_heavy".
@export var id: StringName = &""
## Drop one or more wav/ogg files here. Several = random variation.
@export var streams: Array[AudioStream] = []
## Loudness of this sound (0 = as recorded, -6 = half as loud).
@export_range(-40.0, 12.0, 0.5) var volume_db: float = 0.0
## Random pitch wobble per play (0.05 = up to 5% higher or lower).
@export_range(0.0, 0.5, 0.01) var pitch_jitter: float = 0.0
## Repeat forever (music, charging hum).
@export var loop: bool = false


## A random stream from the list, or null when the list is empty. Applies the loop flag.
func pick_stream() -> AudioStream:
	if streams.is_empty():
		return null
	var stream: AudioStream = streams.pick_random()
	if loop:
		_make_loop(stream)
	return stream


static func _make_loop(stream: AudioStream) -> void:
	var wav := stream as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
	elif stream != null and "loop" in stream:
		stream.set("loop", true)
