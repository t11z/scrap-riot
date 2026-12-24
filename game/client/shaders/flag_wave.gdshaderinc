// How the cloth of a flag moves in the wind.

// How hard it blows: 1 a breeze, 2 a gust. Only how far the cloth swings
// hangs on it, not how fast, so that a change does not make it jump.
uniform float wind = 1.0;
uniform float phase = 0.0;
// Length along and down, in metres.
uniform vec2 cloth_size = vec2(3.8, 2.75);

// Where a spot of the cloth is, seen from its upper corner at the pole.
// `spot` runs from there to the free end (x) and down (y), 0 to 1.
vec3 flag_place(vec2 spot, float time) {
	float free = clamp(spot.x, 0.0, 1.0);
	float s = spot.x * 6.4 - time * 5.2 + phase;
	// The folds lean: what hangs lower comes later.
	float lean = spot.y * 1.5;
	float swing = smoothstep(0.0, 0.7, free) * (0.55 + 0.45 * wind);
	vec3 p = vec3(spot.x * cloth_size.x, -spot.y * cloth_size.y, 0.0);
	p.z += (sin(s - lean) * 0.30 + sin(s * 1.83 - lean * 1.7 + 1.3) * 0.10) * swing;
	// Folds take up length, and the free end hangs down when the wind is low.
	p.x -= free * free * (0.10 + 0.05 * sin(s * 0.5)) * cloth_size.x;
	p.y -= free * free * 0.42 / (0.5 + 0.5 * wind);
	p.y += sin(s * 0.9 + 0.7) * 0.10 * free;
	// Between its two rings the edge at the pole sags inwards.
	p.x += sin(spot.y * 3.14159) * 0.10 * (1.0 - free);
	return p;
}
