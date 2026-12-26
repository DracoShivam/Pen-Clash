class_name LobbySeatCard
extends PanelContainer
## One side of the versus screen: a dark card with a strip in the player's colour, their
## name and spinning pen. Fills with the player colour and gets a stamp once they are
## READY. Striped with a "WAITING..." sticker while the seat is empty.

const MIN_HEIGHT := 330.0
const STRIP_HEIGHT := 18.0
const STAMP_TILT := -8.0

var _seat_index: int = 0
var _is_ready: bool = false
var _name: Label
var _pen_name: Label
var _preview: PenPreview
var _empty: StripedSlot
var _stamp: Sticker
var _column: VBoxContainer


func _init(seat_index: int = 0) -> void:
	_seat_index = seat_index
	custom_minimum_size.y = MIN_HEIGHT
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_empty = StripedSlot.create("WAITING...", false)
	add_child(_empty)
	_column = VBoxContainer.new()
	add_child(_column)
	var strip := ColorRect.new()
	strip.color = Style.player_color(_seat_index)
	strip.custom_minimum_size.y = STRIP_HEIGHT
	_column.add_child(strip)
	_name = _centered_label(42)
	_name.clip_text = true
	_column.add_child(_name)
	_preview = PenPreview.new()
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(_preview)
	_pen_name = _centered_label(32)
	_column.add_child(_pen_name)
	_stamp = Sticker.create("READY!", Style.GREEN, STAMP_TILT, 46)
	_stamp.custom_minimum_size.y = 84
	_column.add_child(_stamp)
	_column.hide()
	_stamp.modulate.a = 0.0
	_refresh_box()


## Shows who sits here now.
func show_seat(seat: LobbyState.Seat, is_local: bool) -> void:
	var was_ready := _is_ready
	_is_ready = seat.is_taken and seat.is_ready
	_column.visible = seat.is_taken
	_empty.visible = not seat.is_taken
	_refresh_box()
	if not _is_ready:
		# Invisible rather than hidden, so the pen does not jump when the stamp lands.
		_stamp.modulate.a = 0.0
	elif not was_ready:
		Events.ui_sound.emit(&"confirm")
		UiKit.pop(_stamp)
	if not seat.is_taken:
		return
	var pen: PenDef = Catalog.get_pen(StringName(seat.pen_id))
	if pen == null:
		pen = Catalog.default_pen()
	_name.text = ("YOU" if is_local else seat.player_name).to_upper()
	_pen_name.text = pen.display_name.to_upper()
	_preview.show_pen(pen, NetMatchSetup.find_skin(pen, seat.skin_id))


func _centered_label(font_size: int) -> Label:
	var label := UiKit.label("", &"HeaderLabel", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _refresh_box() -> void:
	var fill := Style.player_color(_seat_index) if _is_ready else Style.PURPLE_DEEP
	var skew := UiKit.TALL_SKEW * (1.0 if _seat_index == 0 else -1.0)
	add_theme_stylebox_override(&"panel", Style.box(fill, skew))
