shader_type canvas_item;
// Animated INK PUNK backdrop: hard halftone dots growing down the screen over
// diagonal stripes. Colours come from Style (set by halftone_background.gd).

uniform vec4 base_color : source_color;
uniform vec4 dot_color : source_color;
uniform vec4 stripe_color : source_color;
uniform vec2 rect_size = vec2(720.0, 1280.0);
uniform float dot_spacing = 34.0;
uniform float stripe_width = 110.0;
uniform vec2 scroll_speed = vec2(10.0, -14.0);
// 1 = dots big at the bottom, -1 = big at the top.
uniform float direction = 1.0;

void fragment() {
	vec2 px = UV * rect_size;
	float stripe = step(0.5, fract((px.x + px.y * 0.6 + TIME * 16.0) / (stripe_width * 2.0)));
	vec3 col = mix(base_color.rgb, stripe_color.rgb, stripe);

	vec2 p = px + TIME * scroll_speed;
	mat2 rot = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071));
	vec2 cell = fract(rot * p / dot_spacing) - 0.5;
	float v = direction > 0.0 ? UV.y : 1.0 - UV.y;
	float radius = smoothstep(0.25, 1.1, v) * 0.62;
	float edge = 1.2 / dot_spacing;
	float dots = 1.0 - smoothstep(radius - edge, radius + edge, length(cell));
	COLOR = vec4(mix(col, dot_color.rgb, dots * step(0.02, radius)), 1.0);
}
