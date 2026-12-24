shader_type spatial;
render_mode cull_back, unshaded;
#include "yard_light.gdshaderinc"
// One colour under the light of the yard: the ground of the model viewer.

uniform vec3 colour = vec3(0.7);

varying vec3 v_pos;

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = yard_show(yard_matt(yard_to_linear(colour), v_pos, normalize(NORMAL) * mat3(VIEW_MATRIX), 1.0));
}
