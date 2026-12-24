// Where the corners of a figure are: animation read from images that hold
// one row of places per frame, so a whole army costs one draw call per kind
// of figure and no skeleton work.
//
// Per instance (INSTANCE_CUSTOM). The engine keeps these as half floats,
// which hold about three digits: nothing that grows with the length of the
// match may go in here.
//   x  the row of the images the figure comes from
//   y  the row it is on its way to
//   z  how far it is, from 0 to 1
//   w  gang index, plus a white flash of 0 to 0.9 in the fraction
//
// Machines have no such images. Their wheels, drums and rotors are parts
// that turn around an axle, and x, y and z are the angles that drive them.

uniform sampler2D vat_tex : filter_nearest, repeat_disable;
uniform bool vat_enabled = false;

const int PARTS = 6;
// UV2.x is the number of the part (0 the body), UV2.y how open it lies.
uniform bool parts_enabled = false;
uniform vec3 part_pivot[PARTS];
uniform vec3 part_axis[PARTS];
// How much of each of the three angles goes into the part's own.
uniform vec3 part_drive[PARTS];

void part_turn(float number, vec4 custom, inout vec3 at, inout vec3 way) {
	int p = int(number + 0.5) - 1;
	if (p < 0) {
		return;
	}
	float angle = dot(custom.xyz, part_drive[p]);
	vec3 k = part_axis[p];
	float c = cos(angle);
	float s = sin(angle);
	vec3 v = at - part_pivot[p];
	at = part_pivot[p] + v * c + cross(k, v) * s + k * dot(k, v) * (1.0 - c);
	way = way * c + cross(k, way) * s + k * dot(k, way) * (1.0 - c);
}

vec4 pose_read(sampler2D tex, float column, vec4 custom) {
	int col = int(column + 0.5);
	return mix(texelFetch(tex, ivec2(col, int(custom.x + 0.5)), 0), texelFetch(tex, ivec2(col, int(custom.y + 0.5)), 0), custom.z);
}
