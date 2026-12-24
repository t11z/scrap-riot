shader_type spatial;
render_mode unshaded, blend_mul, cull_disabled, depth_draw_never;
stencil_mode read, write, compare_not_equal, 1;
#include "yard_light.gdshaderinc"
#include "flag_wave.gdshaderinc"
#include "flat_shadow.gdshaderinc"
// The shadow of a flag's cloth on the ground around its pole.

// The foot of the pole.
uniform vec3 foot = vec3(0.0);

varying vec3 v_pos;
varying vec3 v_shade;

void vertex() {
	v_pos = flat_spot((MODEL_MATRIX * vec4(flag_place(UV, TIME), 1.0)).xyz, foot, vec2(0.0));
	// A little of the sun comes through the cloth.
	v_shade = flat_shade(v_pos, vec2(0.0), 0.88);
	POSITION = flat_position(v_pos, CAMERA_POSITION_WORLD, VIEW_MATRIX, PROJECTION_MATRIX);
}

void fragment() {
	ALBEDO = flat_factor(v_pos, v_shade);
}
