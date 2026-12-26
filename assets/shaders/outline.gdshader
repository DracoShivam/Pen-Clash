shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// Fat ink outline: the model again, inflated along its normals, inside out.
// Vertex alpha 0 = no outline (ink details drawn on a surface). Use as next_pass. Needs smooth normals (no hard edges) or the shell tears.

uniform vec3 outline_color : source_color = vec3(0.078, 0.071, 0.122);
/** World-space width at reference_distance (Style.WORLD_OUTLINE). */
uniform float outline_width : hint_range(0.0, 0.3) = 0.035;
/** Camera distance at which outline_width is exact. Beyond it the line grows to stay bold. */
uniform float reference_distance : hint_range(1.0, 20.0) = 6.0;
/** Limits of that growth: x = thinnest (close up), y = fattest (far away). */
uniform vec2 distance_scale_limits = vec2(0.45, 4.0);
/** Nudges the shell towards the camera so small stuck-on details keep their line.
 * Negative pushes it back, so only the outer silhouette shows (used for the pen halo). */
uniform float depth_pull : hint_range(-0.2, 0.2) = 0.005;

void vertex() {
	vec3 view_position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 view_normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	float growth = clamp(length(view_position) / reference_distance, distance_scale_limits.x, distance_scale_limits.y);
	// The sun's shadow map is orthographic: no shell there, so cast shadows match the model.
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		// Inflate across the screen only. Pushing in depth would bury the shell in the table
		// and in neighbouring parts, which leaves gaps and scratches.
		view_position.xy += view_normal.xy * outline_width * growth * COLOR.a;
		view_position -= normalize(view_position) * depth_pull * COLOR.a;
	}
	POSITION = PROJECTION_MATRIX * vec4(view_position, 1.0);
}

void fragment() {
	ALBEDO = outline_color;
}
