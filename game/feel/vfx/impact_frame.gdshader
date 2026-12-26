shader_type canvas_item;
// One comic panel: the screen crushed to two flat colours, with speed lines at the hit.

#include "ink_lines.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 color_light : source_color;
uniform vec4 color_dark : source_color;
uniform vec2 focus = vec2(0.5);
uniform float aspect = 1.78;
uniform float invert = 0.0;
uniform float seed = 0.0;
uniform float threshold = 0.42;
uniform float line_count = 44.0;

float light_at(vec2 uv) {
	return dot(textureLod(screen_texture, uv, 0.0).rgb, vec3(0.35, 0.5, 0.15));
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 2.5;
	float centre = light_at(SCREEN_UV);
	float edge = abs(centre - light_at(SCREEN_UV + vec2(px.x, 0.0))) + abs(centre - light_at(SCREEN_UV + vec2(0.0, px.y)));
	float tone = step(threshold, centre);
	tone = mix(tone, 1.0 - tone, step(0.22, edge));
	vec2 p = (UV - focus) * vec2(1.0, aspect);
	float wedges = ink_wedges(p, line_count, 0.16, 0.95, seed);
	tone = mix(tone, 1.0 - tone, wedges); // always contrasts with what is behind it
	tone = mix(tone, 1.0 - tone, invert);
	COLOR = vec4(mix(color_dark.rgb, color_light.rgb, tone), 1.0);
}
