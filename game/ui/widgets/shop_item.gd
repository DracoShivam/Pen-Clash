class_name ShopItem
extends PanelContainer
## One row in the shop: picture, name, text and a buy button (or an OWNED sticker).

const PICTURE_SIZE := Vector2(150, 110)
const BUY_WIDTH := 170.0

var _button_slot: CenterContainer


## picture is any Control. badge is the small sticker text (may be empty).
static func create(picture: Control, title: String, description: String, badge: String, badge_color: Color) -> ShopItem:
	var item := ShopItem.new()
	item._fill(picture, title, description, badge, badge_color)
	return item


func _init() -> void:
	var box := Style.box(Style.PURPLE_DEEP, 0.08)
	box.set_content_margin_all(14)
	box.content_margin_left = 22
	box.content_margin_right = 22
	add_theme_stylebox_override(&"panel", box)


## Shows this button on the right.
func set_buy_button(button: PunkButton) -> void:
	UiKit.clear(_button_slot)
	button.custom_minimum_size = Vector2(BUY_WIDTH, UiKit.MIN_TOUCH)
	button.pop_delay = -1.0
	_button_slot.add_child(button)


## Replaces the button with an OWNED sticker.
func set_owned() -> void:
	UiKit.clear(_button_slot)
	_button_slot.add_child(Sticker.create("OWNED", Style.GREEN, -4.0, 32))


func _fill(picture: Control, title: String, description: String, badge: String, badge_color: Color) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	picture.custom_minimum_size = PICTURE_SIZE
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picture)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override(&"separation", 2)
	row.add_child(texts)
	var heading := UiKit.label(title.to_upper(), &"HeaderLabel", 36)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_constant_override(&"line_spacing", -8)
	texts.add_child(heading)
	if badge != "":
		var sticker := Sticker.create(badge, badge_color, -2.0, 20)
		sticker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		texts.add_child(sticker)
	if description != "":
		texts.add_child(UiKit.paragraph(description, 20))
	_button_slot = CenterContainer.new()
	_button_slot.custom_minimum_size.x = BUY_WIDTH
	row.add_child(_button_slot)
