class_name PriceButton
extends PunkButton
## BUY button showing a coin or gem price.

const ICON_RADIUS := 15.0


## Makes a buy button. Set gems for a premium price.
static func create_price(coins: int, gems: int, on_pressed: Callable, font_size: int = 40) -> PriceButton:
	var button := PriceButton.new()
	button.theme_type_variation = &"BuyButton"
	button.add_theme_font_size_override(&"font_size", font_size)
	# Leading spaces leave room for the drawn currency icon.
	button.text = "       %d" % (gems if gems > 0 else coins)
	button.sound = &"tick"
	button.set_meta(&"gems", gems > 0)
	if on_pressed.is_valid():
		button.pressed.connect(on_pressed)
	return button


func _draw() -> void:
	var font := get_theme_font(&"font")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size(&"font_size")).x
	var at := Vector2((size.x - width) * 0.5 + ICON_RADIUS + 4.0, size.y * 0.5)
	if get_meta(&"gems", false):
		UiKit.draw_gem(self, at, ICON_RADIUS)
	else:
		UiKit.draw_coin(self, at, ICON_RADIUS)
