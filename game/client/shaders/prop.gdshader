shader_type spatial;
render_mode cull_back, unshaded;
#include "yard_light.gdshaderinc"
// Scrap, walls and buildings. Colour comes from the corners of the mesh.
// The alpha of a corner says what kind of paint it is:
//   1.0  fixed colour
//   0.5  paint that takes the tint of the instance (car bodies, drums)
//   0.0  paint in the colour of the gang that holds the place

uniform vec3 team_color : source_color = vec3(0.89, 0.86, 0.80);
uniform float lift = 0.0;

varying vec3 v_tint;
varying vec3 v_pos;

void vertex() {
	// Zero custom data (a plain mesh, not an instance) leaves the paint as it is.
	v_tint = mix(vec3(1.0), INSTANCE_CUSTOM.rgb, INSTANCE_CUSTOM.a);
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float team = 1.0 - smoothstep(0.15, 0.35, COLOR.a);
	float tinted = (1.0 - smoothstep(0.65, 0.85, COLOR.a)) * (1.0 - team);
	float shade = max(max(col.r, col.g), col.b);
	col = mix(col, col * v_tint, tinted);
	col = mix(col, team_color * (0.30 + 0.80 * shade), team);
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (n.z < 0.0) {
		n = -n;
	}
	vec3 nw = n * mat3(VIEW_MATRIX);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_pos);
	ALBEDO = yard_show(yard_shine(yard_to_linear(col + lift), 0.6, 0.0, 1.0, v_pos, nw, v, yard_sunlit(v_pos, nw)));
}
