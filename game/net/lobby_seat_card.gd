class_name LobbySeatCard
extends PanelContainer
## One side of the versus screen: player name, spinning pen and a READY stamp, or a
## striped "WAITING..." card while the seat is empty.

const CARD_HEIGHT := 330.0
const STRIPE_STEP := 44.0
const STRIPE_WIDTH := 16.0
const WOBBLE_DEG := 3.0
const WOBBLE_SPEED := 4.0

var _seat_index: int = 0
var _is_taken: bool = false
var _is_ready: bool = false
var _name: Label
var _pen_name: Label
var _preview: PenPreview
var _waiting: Sticker
var _stamp: Sticker
var _column: VBoxContainer
var _time: float = 0.0


func _init(seat_index: int = 0) -> void:
	_seat_index = seat_index
	custom_minimum_size.y = CARD_HEIGHT
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = false


func _ready() -> void:
	_column = VBoxContainer.new()
	add_child(_column)
	_name = UiKit.label("", &"HeaderLabel", 42)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.clip_text = true
	_column.add_child(_name)
	_preview = PenPreview.new()
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(_preview)
	_pen_name = UiKit.label("", &"HeaderLabel", 32)
	_pen_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(_pen_name)
	_waiting = Sticker.create("WAITING...", Style.YELLOW, -Style.TILT_DEG, 36)
	_waiting.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_waiting.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_waiting)
	_stamp = Sticker.create("READY!", Style.GREEN, -8.0, 46)
	_stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stamp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_stamp)
	_refresh_box()
	_column.hide()
	_stamp.hide()


## Shows who sits here now.
func show_seat(seat: LobbyState.Seat, is_local: bool) -> void:
	var was_ready := _is_ready
	_is_taken = seat.is_taken
	_is_ready = seat.is_taken and seat.is_ready
	_column.visible = _is_taken
	_waiting.visible = not _is_taken
	_stamp.visible = _is_ready
	_refresh_box()
	if _is_ready and not was_ready:
		Events.ui_sound.emit(&"confirm")
		UiKit.pop(_stamp)
	if not _is_taken:
		return
	var pen: PenDef = Catalog.get_pen(StringName(seat.pen_id))
	if pen == null:
		pen = Catalog.default_pen()
	_name.text = ("YOU" if is_local else seat.player_name).to_upper()
	_pen_name.text = pen.display_name.to_upper()
	_preview.show_pen(pen, NetMatchSetup.find_skin(pen, seat.skin_id))


func _process(delta: float) -> void:
	if not _is_taken:
		_time += delta
		_waiting.tilt_deg = sin(_time * WOBBLE_SPEED) * WOBBLE_DEG


func _refresh_box() -> void:
	var fill := Style.player_color(_seat_index) if _is_taken else Style.PURPLE_DEEP
	var skew := UiKit.TALL_SKEW * (1.0 if _seat_index == 0 else -1.0)
	add_theme_stylebox_override(&"panel", Style.box(fill, skew))
	queue_redraw()


## Diagonal stripes on an empty seat.
func _draw() -> void:
	if _is_taken:
		return
	var inner := Rect2(Vector2.ZERO, size).grow(-Style.UI_OUTLINE * 2.0)
	var frame := PackedVector2Array([
		inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y),
	])
	var x := inner.position.x - inner.size.y
	while x < inner.end.x:
		var stripe := PackedVector2Array([
			Vector2(x, inner.end.y), Vector2(x + STRIPE_WIDTH, inner.end.y),
			Vector2(x + STRIPE_WIDTH + inner.size.y, inner.position.y), Vector2(x + inner.size.y, inner.position.y),
		])
		for piece in Geometry2D.intersect_polygons(stripe, frame):
			draw_colored_polygon(piece, Style.shade(Style.PURPLE, 0.55))
		x += STRIPE_STEP
