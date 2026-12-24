class_name YardLight
extends Resource
## The soft light of a yard, worked out beforehand with a path tracer (see
## tools/light/bake_light.py): what the sky and the lit things around send
## to every spot of the air, and what shiny things mirror. One file per map,
## packed by tools/pack_light.gd.

## How many cells the air is cut into, where they begin and how large each
## one is, in metres.
@export var cells := Vector3i.ONE
@export var origin := Vector3.ZERO
@export var cell := Vector3.ONE
## Light of the sun on a surface that faces it, linear.
@export var sun := Vector3.ONE
## Four bytes per cell, x running fastest, then z, then the layers from the
## ground up. First the colour of the light (the square root of it, see the
## shader) and how much open sky there is, then which way it comes from.
@export var light := PackedByteArray()
@export var way := PackedByteArray()
## The six sides of the surroundings, each with all its smaller versions,
## and the edge of the largest in pixels.
@export var around_edge := 1
@export var around := PackedByteArray()


func light_texture() -> ImageTexture3D:
	return _volume(light)


func way_texture() -> ImageTexture3D:
	return _volume(way)


func around_texture() -> Cubemap:
	var sides: Array[Image] = []
	var bytes := around.size() / 6
	for i in 6:
		sides.append(Image.create_from_data(around_edge, around_edge, true, Image.FORMAT_RGBA8, around.slice(i * bytes, (i + 1) * bytes)))
	var out := Cubemap.new()
	out.create_from_images(sides)
	return out


func _volume(bytes: PackedByteArray) -> ImageTexture3D:
	var layers: Array[Image] = []
	var per_layer := cells.x * cells.z * 4
	for y in cells.y:
		layers.append(Image.create_from_data(cells.x, cells.z, false, Image.FORMAT_RGBA8, bytes.slice(y * per_layer, (y + 1) * per_layer)))
	var out := ImageTexture3D.new()
	out.create(Image.FORMAT_RGBA8, cells.x, cells.z, cells.y, false, layers)
	return out
