shader_type canvas_item;
render_mode unshaded;
// The dust on the minimap, over all that is dark in the picture of FogView.

void fragment() {
	float seen = smoothstep(0.28, 0.62, texture(TEXTURE, UV).r);
	COLOR = vec4(0.13, 0.10, 0.08, 0.50 * (1.0 - seen));
}
