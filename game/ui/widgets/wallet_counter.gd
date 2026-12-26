class_name WalletCounter
extends PanelContainer
## Coin and gem totals on a sticker. Updates itself and hops when the total changes.

const ICON_SIZE := 38.0
const FONT_SIZE := 36

var _coins: Label
var _gems: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := Style.box(Style.PURPLE_DEEP, Style.UI_SKEW, 5, Vector2(5, 5))
	box.set_content_margin_all(6)
	box.content_margin_left = 18
	box.content_margin_right = 18
	add_theme_stylebox_override(&"panel", box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	add_child(row)
	_coins = _add_entry(row, UiKit.draw_coin, 14.0)
	_gems = _add_entry(row, UiKit.draw_gem, 15.0)
	Events.coins_changed.connect(_on_changed)
	SaveGame.gems_changed.connect(_on_changed)
	_refresh()


func _add_entry(row: HBoxContainer, draw_icon: Callable, radius: float) -> Label:
	var icon := Control.new()
	icon.custom_minimum_size = Vector2.ONE * ICON_SIZE
	icon.draw.connect(func() -> void: draw_icon.call(icon, icon.size * 0.5, radius))
	row.add_child(icon)
	var amount := UiKit.label("", &"HeaderLabel", FONT_SIZE)
	row.add_child(amount)
	return amount


func _on_changed(_total: int) -> void:
	_refresh()
	pivot_offset = size * 0.5
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2.ONE * Style.POP_OVERSHOOT, 0.07)
	tween.tween_property(self, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _refresh() -> void:
	_coins.text = str(SaveGame.get_coins())
	_gems.text = str(SaveGame.get_gems())
