shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// Fat ink outline: the model again, inflated along its normals, inside out.
// Vertex alpha 0 = no outline (ink details drawn on a surface). Use as next_pass. Needs smooth normals (no hard edges) or the shell tears.

#include "res://assets/shaders/outline_common.gdshaderinc"
