shader_type canvas_item;
// Launch speed lines: flat wedges with an ink edge around the screen border.

#include "ink_lines.gdshaderinc"

uniform vec4 line_color : source_color;
uniform vec4 ink_color : source_color;
uniform vec2 focus = vec2(0.5);
uniform float aspect = 1.78;
uniform float inner = 0.4;
uniform float seed = 0.0;
uniform float line_count = 34.0;

void fragment() {
	vec2 p = (UV - focus) * vec2(1.0, aspect);
	float fill = ink_wedges(p, line_count, inner + 0.05, 0.32, seed);
	float ink = ink_wedges(p, line_count, inner, 0.52, seed);
	COLOR = vec4(mix(ink_color.rgb, line_color.rgb, fill), max(ink, fill));
}
