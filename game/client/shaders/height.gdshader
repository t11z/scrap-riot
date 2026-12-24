shader_type spatial;
render_mode cull_disabled, unshaded;
#include "yard_light.gdshaderinc"
// Draws how high a surface stands instead of what it looks like, for the
// picture the shadows of the sun are read from (see SunShadow). The height
// is split over red and green, 256 steps each.

uniform vec2 height_span = vec2(0.0, 1.0);

varying float v_height;

void vertex() {
	v_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float h = floor(clamp((v_height - height_span.x) / height_span.y, 0.0, 1.0) * 65535.0 + 0.5);
	float high = floor(h / 256.0);
	vec3 shown = vec3(high, h - high * 256.0, 0.0) / 255.0;
	// The engine turns what it gets into light and that into what a screen
	// shows. Both undone, the bytes come out as they are meant.
	vec3 light = mix(pow((shown + 0.055) / 1.055, vec3(2.4)), shown / 12.92, lessThan(shown, vec3(0.04045)));
	ALBEDO = yard_from_linear(light);
}
