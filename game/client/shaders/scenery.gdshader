shader_type spatial;
render_mode cull_back, unshaded;
#include "yard_light.gdshaderinc"
// Buildings, walls and scrap: generated models with four maps in three
// textures (see tools/assets/bake_maps.py): painted colour, with paint of
// the gang that holds the place in alpha; relief; and how open a spot lies,
// how rough and how metal it is.
//
// Through a MultiMesh every instance can vary a little (INSTANCE_CUSTOM:
// x hue turn in radians, y brightness, w 1 when set).
//
// Parts that move are marked in the corner colours by the model tool:
//   red    follows the press head: sinks by `stamp_drop` times `stamp`
//   green  turns about the upright axis through `spin_centre` by `spin`
//   blue   is squashed flat by the press head as it comes down

uniform sampler2D colour_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D surface_tex : filter_linear_mipmap, repeat_disable;
uniform bool team_paint = false;
uniform vec3 team_color : source_color = vec3(0.80, 0.77, 0.70);
uniform bool has_parts = false;

uniform float stamp = 0.0;
uniform float stamp_drop = 0.0;
// Height of the underside of the press head at rest.
uniform float stamp_bottom = 0.0;
uniform float spin = 0.0;
uniform vec2 spin_centre = vec2(0.0);
// What gets squashed: its foot, its top and its middle on the ground.
uniform float squash_base = 0.0;
uniform float squash_top = 1.0;
uniform vec2 squash_centre = vec2(0.0);

varying vec3 v_vary;
varying vec3 v_pos;
varying vec3 v_normal;
varying vec3 v_tangent;
varying vec3 v_binormal;

void vertex() {
	vec3 t = TANGENT;
	vec3 b = BINORMAL;
	if (has_parts) {
		VERTEX.y -= stamp_drop * stamp * COLOR.r;
		if (COLOR.g > 0.0) {
			float c = cos(spin * COLOR.g);
			float s = sin(spin * COLOR.g);
			mat2 turn = mat2(vec2(c, s), vec2(-s, c));
			VERTEX.xz = spin_centre + turn * (VERTEX.xz - spin_centre);
			NORMAL.xz = turn * NORMAL.xz;
			t.xz = turn * t.xz;
			b.xz = turn * b.xz;
		}
		if (COLOR.b > 0.5) {
			float room = stamp_bottom - stamp_drop * stamp - squash_base;
			float k = clamp(room / (squash_top - squash_base), 0.12, 1.0);
			VERTEX.y = squash_base + (VERTEX.y - squash_base) * k;
			VERTEX.xz = squash_centre + (VERTEX.xz - squash_centre) * (1.0 + 0.45 * (1.0 - k));
		}
	}
	mat3 turned = mat3(MODEL_MATRIX);
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = turned * NORMAL;
	v_tangent = turned * t;
	v_binormal = turned * b;
	// Zero custom data (a single mesh, not an instance) changes nothing.
	v_vary = vec3(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x), mix(1.0, INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.w));
}

void fragment() {
	vec4 paint = texture(colour_tex, UV);
	vec3 col = paint.rgb;
	if (team_paint) {
		float top = max(max(col.r, col.g), col.b);
		col = mix(col, team_color * (0.25 + 0.85 * top), paint.a);
	}
	// Hue turn about the grey axis.
	const vec3 k = vec3(0.57735);
	col = col * v_vary.x + cross(k, col) * v_vary.y + k * dot(k, col) * (1.0 - v_vary.x);
	col = yard_to_linear(max(col * v_vary.z, vec3(0.0)));
	// Two of the three directions of the relief are stored.
	vec3 bump;
	bump.xy = texture(relief_tex, UV).rg * 2.0 - 1.0;
	bump.z = sqrt(max(1.0 - dot(bump.xy, bump.xy), 0.0));
	vec3 n = normalize(normalize(v_tangent) * bump.x + normalize(v_binormal) * bump.y + normalize(v_normal) * bump.z);
	vec3 surface = texture(surface_tex, UV).rgb;
	// Light that bounces about in corners reaches further than the rays
	// tell that worked out how open a spot lies.
	surface.r = mix(0.10, 1.0, surface.r * (1.4 - 0.4 * surface.r));
	if (team_paint) {
		// Dull, so that no glare of the sun hides whose it is.
		surface.g = mix(surface.g, 0.85, paint.a);
	}
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_pos);
	vec3 flat_n = normalize(v_normal);
	float lit = dot(flat_n, yard_sun_dir) > -0.2 ? yard_sunlit(v_pos, flat_n) : 0.0;
	ALBEDO = yard_veil(yard_show(yard_shine(col, surface.g, surface.b, surface.r, v_pos, n, v, lit)), v_pos, team_paint ? paint.a * 0.5 : 0.0);
}
