class_name Stage
extends RefCounted
## Light and sky of the yard, shared by the match and the model viewer.
##
## The sun stands in the west, a little behind the yard as the camera sees
## it, so that shadows fall to the right and towards the viewer, where they
## show. All other light comes from the sky and from lit things around; it
## was worked out beforehand for every spot of the yard (see YardLight).
##
## The lights are no lamps of the engine: the shaders of the yard work the
## light out themselves from the values set here (see yard_light.gdshaderinc
## for why).
##
## Because of that the project turns the engine's own lighting down as far
## as it goes (project.godot: lighting worked out per corner point, and at
## most two lamps). Nothing in the game is lit by it, but the engine builds
## a drawing program for it every time it starts, and in the browser that
## program took 1.4 of the 2.1 seconds the engine needed to come up. With
## these settings it takes 0.15. A lamp of the engine added later would
## shine with them, only more coarsely.
##
## The project also switches off the engine's pass that draws everything
## once for its depth alone before the picture proper. It saves colouring
## hidden ground, but here little is hidden and the figures have many
## corner points: without it the fullest yard runs a third faster on
## graphics built into the processor (97 to 130 pictures a second in the
## browser), and the picture is the same.

## The way the sunlight travels: down, to the east and a little south.
const SUN_TILT := Vector3(-48.0, -110.0, 0.0)

## What the shaders read. The server only keeps a number for each.
static var _kept: Array[Texture] = []


## Adds the environment to `parent` and sets the light for every shader of
## the yard. Without a map, or before its light is baked (tools/light), the
## light is that of open ground.
static func build(parent: Node, map: SimMapData = null) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1c1612")
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var file := "res://maps/%s_light.res" % (map.map_name if map != null else "duel_yard")
	var baked := ResourceLoader.exists(file)
	var light: YardLight = load(file if baked else "res://maps/duel_yard_light.res")
	var around := light.around_texture()
	if map == null or not baked:
		light = open_ground(light.sun)
	var colour := light.light_texture()
	var way := light.way_texture()
	_share(&"yard_sun_dir", -sun_direction())
	_share(&"yard_sun", light.sun)
	_share(&"yard_air_light", colour)
	_share(&"yard_air_way", way)
	_share(&"yard_air_corner", light.origin)
	_share(&"yard_air_size", light.cell * Vector3(light.cells))
	_share(&"yard_around", around)
	_share(&"yard_shade_span", Vector2.ZERO)
	_share(&"yard_fog_scale", Vector2.ZERO)
	_kept = [colour, way, around]


## The noise in the dust that hangs over what nobody sees.
static func share_dust(noise: Texture) -> void:
	_share(&"yard_dust_tex", noise)
	_kept.append(noise)


## The light far from everything: the sky above, lit ground below.
static func open_ground(sun: Vector3) -> YardLight:
	var out := YardLight.new()
	out.sun = sun
	out.origin = Vector3(-500, -500, -500)
	out.cell = Vector3(1000, 1000, 1000)
	out.light = PackedByteArray([134, 134, 143, 255])
	out.way = PackedByteArray([128, 158, 128, 255])
	return out


## The direction the sunlight travels in.
static func sun_direction() -> Vector3:
	return -Basis.from_euler(Vector3(deg_to_rad(SUN_TILT.x), deg_to_rad(SUN_TILT.y), 0.0)).z


static func _share(what: StringName, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(what, value)
