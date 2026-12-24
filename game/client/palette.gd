class_name Palette
extends RefCounted
## Colours shared by the whole client.

## The colours of the four gangs, in the order of Animals.
const GANGS: Array[Color] = [
	Color("f28a1e"),  # orange, raccoons
	Color("2f9be0"),  # blue, crows
	Color("a65bd6"),  # purple, rats
	Color("7bc043"),  # green, opossums
]
const NEUTRAL := Color("e4dccb")
const INK := Color("2b2118")
const PAPER := Color("fff4dc")

## Sun and sky together on open ground, as Stage sets them.
const YARD_LIGHT := Vector3(2.14, 1.88, 1.57)

static var _paints: Array[Color] = []


## The colour of a gang of the match.
static func gang(id: int) -> Color:
	if id < 0 or id >= GANGS.size():
		return NEUTRAL
	return GANGS[Animals.of(id)]


## What the things of a gang are painted with, for the shaders that work out
## light. The curve that turns light into colours on the screen (yard_show
## in yard_light.gdshaderinc) pulls strong colours towards yellow and white:
## painted with the gang's colour itself, orange came out yellow. This paint
## comes out as the colour the display uses.
static func paint(id: int) -> Color:
	if id < 0 or id >= GANGS.size():
		return NEUTRAL
	if _paints.is_empty():
		for c in GANGS:
			_paints.append(_paint_for(c))
	return _paints[Animals.of(id)]


## No paint throws back more light than falls on it: where a colour would
## need that, it comes out a little darker instead of in another tone.
static func _paint_for(c: Color) -> Color:
	for step in 60:
		var level := 1.0 - 0.01 * float(step)
		var out := Color(_light_for(c.r * level) / YARD_LIGHT.x, _light_for(c.g * level) / YARD_LIGHT.y, _light_for(c.b * level) / YARD_LIGHT.z)
		if maxf(out.r, maxf(out.g, out.b)) <= 0.92:
			return out.linear_to_srgb()
	return c


## How much light shows as `y` on the screen: yard_show the other way round.
static func _light_for(y: float) -> float:
	var a := 6.2 * (1.0 - y)
	var b := 0.5 - 1.7 * y
	return ((sqrt(b * b + 0.24 * a * y) - b) / (2.0 * a) + 0.004) / 0.62
