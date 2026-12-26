class_name NetBanner
extends CanvasLayer
## Sticker at the top of a network match: connection trouble, and the ping when it is bad.

const LAYER := 60
const TOP := 330.0

## Show the ping once the round trip is at least this slow (milliseconds).
@export_range(0, 1000, 10) var show_ping_from_ms: int = 150

var _sticker: Sticker


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var row := CenterContainer.new()
	row.theme = UiKit.theme()
	row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = TOP
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_sticker = Sticker.create("", Style.ORANGE, -2.0, 34)
	row.add_child(_sticker)
	_sticker.hide()


## Shows a message; empty text falls back to the ping, or hides the banner.
func show_status(message: String, rtt_ms: int) -> void:
	var fill := Style.ORANGE
	if message == "" and rtt_ms >= show_ping_from_ms:
		message = "PING %d" % rtt_ms
		fill = Style.YELLOW
	if message != "" and not _sticker.visible:
		UiKit.pop(_sticker)
	_sticker.visible = message != ""
	if _sticker.visible and _sticker.text != message:
		_sticker.fill = fill
		_sticker.text = message
