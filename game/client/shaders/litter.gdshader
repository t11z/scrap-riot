shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled;
#include "yard_light.gdshaderinc"
// The loose things on the ground: pictures that lie flat on it and look
// from the game's camera as the things themselves would. Each brings along
// what it does to the light on the ground around it.
//
// COLOR: red how open it lies, green how much this corner sways in the
// wind, blue half its own brightness.

// Colour in even light, and in alpha where the thing is.
uniform sampler2D pieces_tex : filter_linear_mipmap, repeat_disable;
// Red: sunlight on the thing, or on the ground beside it, over SUN_RANGE.
// Green: how much light of the sky the ground beside it still gets.
uniform sampler2D light_tex : filter_linear_mipmap, repeat_disable;
uniform vec2 play_half = vec2(120.0, 80.0);
// Radius of a yard that is no rectangle, otherwise zero.
uniform float play_round = 0.0;

const float SUN_RANGE = 1.5;

varying vec3 v_pos;
varying vec3 v_soft;
varying float v_tone;

void vertex() {
	v_pos = VERTEX;
	float gust = sin(TIME * 1.7 + VERTEX.x * 0.35 + VERTEX.z * 0.22) + 0.5 * sin(TIME * 3.9 + VERTEX.x * 1.3);
	VERTEX.x += COLOR.g * 0.045 * gust;
	v_soft = yard_soft(v_pos, vec3(0.0, 1.0, 0.0)).rgb * mix(0.62, 1.0, COLOR.r);
	// What lies beyond the bank sinks into dusk, like the ground there.
	float outside = play_round > 0.0 ? length(VERTEX.xz) - play_round : max(abs(VERTEX.x) - play_half.x, abs(VERTEX.z) - play_half.y);
	v_tone = COLOR.b * 2.0 * mix(1.0, 0.25, smoothstep(14.0, 80.0, outside));
}

void fragment() {
	vec4 thing = texture(pieces_tex, UV);
	vec2 light = texture(light_tex, UV).rg;
	float lit = yard_sunlit(v_pos, vec3(0.0, 1.0, 0.0));
	vec3 sun = yard_sun * (light.r * SUN_RANGE * lit);
	// The colour goes to the screen as it is and only the ground is mixed in
	// by ALPHA, so it has to be weighed here. (This renderer does not know
	// PREMUL_ALPHA_FACTOR.) The engine darkens very dark colours on their way
	// out, which would show as a rim where a thing is thin: `even` undoes it.
	vec3 shown = yard_veil(yard_show(yard_to_linear(thing.rgb) * v_tone * (sun + v_soft)), v_pos, 0.0) * thing.a;
	vec3 even = max(shown, (sqrt(shown * 0.2112 + 0.000157) - 0.0125) * 0.733);
	ALBEDO = mix(even, shown, thing.a);
	// The ground beside it: what is left of its light, as it shows on the
	// screen.
	const vec3 weigh = vec3(0.3, 0.55, 0.15);
	float whole = dot(yard_sun, weigh) * yard_sun_dir.y * lit;
	float soft = dot(v_soft, weigh);
	float left = (dot(sun, weigh) + soft * light.g) / max(whole + soft, 0.001);
	ALPHA = 1.0 - (1.0 - thing.a) * pow(clamp(left, 0.0, 1.0), 0.6);
}
