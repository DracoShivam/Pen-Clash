shader_type spatial;
render_mode ambient_light_disabled;
// Generic one-colour INK PUNK surface. Pair with outline.gdshader as next_pass.

uniform vec3 base_color : source_color = vec3(0.8667, 0.2157, 0.3961);
/** Optional hard rim on the silhouette. 0 = off. */
uniform float rim_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rim_color : source_color = vec3(0.9686, 0.9255, 0.8314);

#include "res://assets/shaders/toon_common.gdshaderinc"

void fragment() {
	float rim = step(1.0 - rim_amount * 0.5, 1.0 - max(dot(NORMAL, VIEW), 0.0)) * step(0.001, rim_amount);
	TOON_SURFACE(mix(base_color, rim_color, rim));
}
