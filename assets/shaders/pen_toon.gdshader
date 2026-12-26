shader_type spatial;
render_mode ambient_light_disabled;
// INK PUNK surface for models painted with vertex-colour masks (all pens and props):
// red = primary, green = secondary, blue = accent, black = ink trim, white = paper trim.
// Skins only change the three colours (and the optional pattern on primary).

uniform vec3 primary : source_color = vec3(0.8667, 0.2157, 0.3961);
uniform vec3 secondary : source_color = vec3(0.2784, 0.3098, 0.6588);
uniform vec3 accent : source_color = vec3(0.9725, 0.7765, 0.1882);
uniform vec3 ink : source_color = vec3(0.1294, 0.102, 0.149);
uniform vec3 paper : source_color = vec3(0.9686, 0.9255, 0.8314);
/** Painted over the primary colour using the texture's alpha. Tiles along the model. */
uniform sampler2D pattern : source_color, hint_default_transparent, filter_linear_mipmap, repeat_enable;
/** Pattern tiles per world unit. */
uniform float pattern_scale : hint_range(0.2, 10.0) = 2.0;

#include "res://assets/shaders/toon_common.gdshaderinc"

varying vec3 model_position;

void vertex() {
	model_position = VERTEX;
}

void fragment() {
	vec3 mask = COLOR.rgb;
	float hi = max(mask.r, max(mask.g, mask.b));
	float lo = min(mask.r, min(mask.g, mask.b));
	// Wrap around the barrel (the pen's long axis is Z) so patterns do not smear.
	vec2 pattern_uv = vec2(model_position.x + model_position.y, model_position.z) * pattern_scale;
	vec4 overlay = texture(pattern, pattern_uv);
	vec3 colour = ink;
	if (lo > 0.5) {
		colour = paper;
	} else if (hi > 0.5) {
		if (mask.r > 0.5) {
			colour = mix(primary, overlay.rgb, overlay.a);
		} else if (mask.g > 0.5) {
			colour = secondary;
		} else {
			colour = accent;
		}
	}
	TOON_SURFACE(colour);
}
