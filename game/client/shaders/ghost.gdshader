shader_type spatial;
render_mode cull_back, unshaded, depth_draw_always;
#include "yard_light.gdshaderinc"
// A building that is not there yet (see SiteView): the real thing in one
// colour, hatched like a plan on paper. The gaps are holes, so nothing
// behind it shines through twice.

uniform sampler2D albedo_tex : filter_linear_mipmap, repeat_disable;
// Colour as shown, and how much of the hatching there is.
uniform vec4 tint = vec4(0.5, 1.0, 0.6, 0.7);

varying vec3 v_way;

void vertex() {
	v_way = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	// Slanting lines that wander, about nine points apart.
	float line = fract((FRAGCOORD.x + FRAGCOORD.y) / 9.0 - TIME * 1.1);
	if (line > tint.a) {
		discard;
	}
	vec3 tex = texture(albedo_tex, UV).rgb;
	float grey = dot(tex, vec3(0.3, 0.55, 0.15));
	vec3 n = normalize(v_way);
	float light = 0.62 + 0.38 * max(dot(n, yard_sun_dir), 0.0);
	float rim = 1.0 - clamp(dot(n, normalize(VIEW * mat3(VIEW_MATRIX))), 0.0, 1.0);
	vec3 col = tint.rgb * (0.40 + 0.95 * grey) * light;
	ALBEDO = mix(col, vec3(1.0), 0.65 * rim * rim * rim);
	ALPHA = 1.0;
}
