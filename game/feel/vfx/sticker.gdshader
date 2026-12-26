shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Flat inked sticker that always faces the camera (stars, bolts, splats, puffs).
// UV.x = 1 on the coloured fill and 0 on the ink border; particle colour tints the fill.

uniform vec3 ink_color : source_color;
/** Stickers closer to the camera than this shrink, so none ever fills the screen. */
uniform float full_size_distance : hint_range(0.5, 20.0) = 5.0;

varying vec3 fill_color;

void vertex() {
	float s = sin(INSTANCE_CUSTOM.x);
	float c = cos(INSTANCE_CUSTOM.x);
	vec2 turned = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	vec4 centre = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float closeness = clamp(-centre.z / full_size_distance, 0.0, 1.0);
	VERTEX = centre.xyz + vec3(turned * length(MODEL_MATRIX[0].xyz) * closeness * closeness, VERTEX.z);
	MODELVIEW_MATRIX = mat4(1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	fill_color = COLOR.rgb; // this renderer (web builds) expects sRGB
#else
	vec3 low = COLOR.rgb / 12.92;
	vec3 high = pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4));
	fill_color = mix(high, low, lessThan(COLOR.rgb, vec3(0.04045))); // sRGB to linear
#endif
}

void fragment() {
	ALBEDO = mix(ink_color, fill_color, step(0.5, UV.x));
}
