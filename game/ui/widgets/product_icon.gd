class_name ProductIcon
extends Control
## Picture for a real-money product: a pile of coins and gems that grows with what it grants.

const COINS_PER_ICON := 500
const MAX_ICONS := 9

var _product: ProductDef


static func create(product: ProductDef) -> ProductIcon:
	var icon := ProductIcon.new()
	icon._product = product
	return icon


func _draw() -> void:
	var center := size * 0.5
	if _product.grants_coins == 0 and _product.grants_gems == 0:
		UiKit.draw_inked_polygon(self, UiKit.burst(center, Vector2(34, 30), Vector2(56, 50), 10), Style.PINK)
		draw_line(center + Vector2(-18, -18), center + Vector2(18, 18), Style.PAPER, 12.0)
		draw_line(center + Vector2(18, -18), center + Vector2(-18, 18), Style.PAPER, 12.0)
		return
	var count := clampi(ceili(float(_product.grants_coins) / COINS_PER_ICON), 1, MAX_ICONS)
	for i in count:
		var column := i % 3 - (mini(count, 3) - 1) * 0.5
		UiKit.draw_coin(self, center + Vector2(column * 36.0 + (i / 3) * 6.0, 24.0 - (i / 3) * 22.0), 18.0)
	if _product.grants_gems > 0:
		UiKit.draw_gem(self, center + Vector2(44, -26), 20.0)
