class_name TerrainView
extends MeshInstance3D
## The ground: a mesh built from the heights of the map, shaded from the two
## images the map tool baked for it and the ground textures.

## How far the level ground reaches beyond the map, so the picture never
## shows where the world ends.
const SKIRT := 700.0
## Edge of one paving slab, as in the shader.
const SLAB := 3.6
## The shader has room for so many circles.
const CIRCLES := 12

const LIGHTS := 3

enum { SIGHT, REACH, NOISE, SHOCK }

var map: SimMapData

var _material: ShaderMaterial
var _owner_image: Image
var _owner_texture: ImageTexture
var _flag_place := PackedVector4Array()
var _flag_take := PackedVector4Array()
var _take_dirty := false
var _circles := PackedVector4Array()
var _circle_count := 0
var _lights := PackedVector4Array()
var _light_count := 0


func setup(p_map: SimMapData) -> void:
	map = p_map
	mesh = _build_mesh()
	_material = ShaderMaterial.new()
	_material.shader = preload("res://client/shaders/terrain.gdshader")
	var base := "res://maps/%s" % map.map_name
	var sectors: Texture2D = load(base + "_sectors.png")
	_material.set_shader_parameter(&"control_map", load(base + "_ctrl.png"))
	_material.set_shader_parameter(&"sector_id_tex", sectors)
	_material.set_shader_parameter(&"sector_dist_tex", sectors)
	var detail := make_detail_texture()
	_material.set_shader_parameter(&"detail_tex", detail)
	Stage.share_dust(detail)
	var paints := PackedVector3Array()
	for i in 4:
		var c := Palette.gang(i)
		paints.append(Vector3(c.r, c.g, c.b))
	_material.set_shader_parameter(&"gang_paint", paints)
	_circles.resize(CIRCLES)
	_lights.resize(LIGHTS)
	_material.set_shader_parameter(&"map_size", map.size)
	_material.set_shader_parameter(&"play_half", map.play_half)
	_material.set_shader_parameter(&"play_round", map.round_edge())
	for layer: String in ["earth", "soil", "grass", "sand", "slabs"]:
		var uniform := &"slab_tex" if layer == "slabs" else StringName(layer + "_tex")
		_material.set_shader_parameter(uniform, Pictures.take("ground/" + layer))
	_owner_image = Image.create(SimMapData.MOST_SECTORS, 2, false, Image.FORMAT_RGBA8)
	_owner_image.fill(Color(1, 1, 1, 0))
	_owner_texture = ImageTexture.create_from_image(_owner_image)
	_material.set_shader_parameter(&"owner_tex", _owner_texture)
	_flag_place.resize(SimMapData.MOST_SECTORS)
	_flag_take.resize(SimMapData.MOST_SECTORS)
	for i in map.sector_count():
		_flag_place[i] = Vector4(map.sector_flags[i].x, map.sector_flags[i].y, SimDefs.CAPTURE_RADIUS, 0.0)
	_material.set_shader_parameter(&"flag_place", _flag_place)
	_material.set_shader_parameter(&"flag_take", _flag_take)
	# Drawn after everything solid that stands on it: what is hidden under
	# scrap and buildings need not be worked out.
	_material.render_priority = 1
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A number between 0 and 1 for every slab, by which the shader decides
## whether it is there and which one it is.
static func cell_noise(cell: Vector2i) -> float:
	const ALL := 0xFFFFFFFF
	var h := ((cell.x & ALL) * 374761393 + (cell.y & ALL) * 668265263) & ALL
	h = ((h ^ (h >> 13)) * 1274126177) & ALL
	return float((h ^ (h >> 16)) & 65535) / 65536.0


## Shows a gang taking a flag: `part` runs from 0 (nobody) to 1 (taken).
func set_capture(sector: int, gang: int, part: float) -> void:
	var c := Palette.paint(gang)
	var v := Vector4(c.r, c.g, c.b, clampf(part, 0.0, 1.0) if gang >= 0 else 0.0)
	if not _flag_take[sector].is_equal_approx(v):
		_flag_take[sector] = v
		_take_dirty = true


## Sectors that light up: call this, then `light` for each one, and in the
## end `show_circles`. `bright` goes from 0 to 1.
func clear_lights() -> void:
	_light_count = 0


func light(sector: int, gang: int, bright: float) -> void:
	if _light_count < LIGHTS and bright > 0.0:
		var c := Palette.gang(gang).lightened(0.3)
		_lights[_light_count] = Vector4(c.r, c.g, c.b, float(sector) + minf(bright, 0.99))
		_light_count += 1


## Circles on the ground: call this, then `circle` for each one. Those of
## one kind flow together where they overlap.
func clear_circles() -> void:
	_circle_count = 0


## `kind` is SIGHT, REACH, NOISE or SHOCK.
func circle(at: Vector2, radius: float, kind: int, gang: int = 0) -> void:
	if _circle_count < CIRCLES and radius > 0.0:
		_circles[_circle_count] = Vector4(at.x, at.y, radius, float(kind + 4 * (gang % 4)))
		_circle_count += 1


func show_circles() -> void:
	if _circle_count > 0:
		_material.set_shader_parameter(&"circles", _circles)
	_material.set_shader_parameter(&"circle_count", _circle_count)
	if _light_count > 0:
		_material.set_shader_parameter(&"lights", _lights)
	_material.set_shader_parameter(&"light_count", _light_count)


func _process(_delta: float) -> void:
	if _take_dirty:
		_take_dirty = false
		_material.set_shader_parameter(&"flag_take", _flag_take)


## Shows who holds a sector. `supplied` false makes the colour flicker.
func set_sector_owner(sector: int, gang: int, supplied: bool) -> void:
	var c := Palette.paint(gang)
	c.a = 0.0 if gang < 0 else (1.0 if supplied else 0.5)
	_owner_image.set_pixel(sector, 0, c)
	_owner_image.set_pixel(sector, 1, Palette.gang(gang))
	_owner_texture.update(_owner_image)


func _build_mesh() -> ArrayMesh:
	var gx := map.grid.x
	var gz := map.grid.y
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(gx * gz)
	normals.resize(gx * gz)
	for iz in gz:
		var z := -map.size.y * 0.5 + float(iz) * map.cell
		for ix in gx:
			var x := -map.size.x * 0.5 + float(ix) * map.cell
			var i := iz * gx + ix
			verts[i] = Vector3(x, map.heights[i], z)
			var hl := map.heights[i - 1] if ix > 0 else map.heights[i]
			var hr := map.heights[i + 1] if ix < gx - 1 else map.heights[i]
			var hu := map.heights[i - gx] if iz > 0 else map.heights[i]
			var hd := map.heights[i + gx] if iz < gz - 1 else map.heights[i]
			normals[i] = Vector3(hl - hr, 2.0 * map.cell, hu - hd).normalized()
	var indices := PackedInt32Array()
	indices.resize((gx - 1) * (gz - 1) * 6)
	var k := 0
	for iz in gz - 1:
		for ix in gx - 1:
			var i00 := iz * gx + ix
			# Split along the same diagonal SimMapData.height_at uses.
			indices[k] = i00
			indices[k + 1] = i00 + 1
			indices[k + 2] = i00 + gx + 1
			indices[k + 3] = i00
			indices[k + 4] = i00 + gx + 1
			indices[k + 5] = i00 + gx
			k += 6
	# Level ground all around. The map's own edge lies at height zero, so
	# four big sheets meet it without a gap.
	var hx := map.size.x * 0.5
	var hz := map.size.y * 0.5
	for sheet: Rect2 in [
			Rect2(-SKIRT, -SKIRT, SKIRT * 2.0, SKIRT - hz), Rect2(-SKIRT, hz, SKIRT * 2.0, SKIRT - hz),
			Rect2(-SKIRT, -hz, SKIRT - hx, hz * 2.0), Rect2(hx, -hz, SKIRT - hx, hz * 2.0)]:
		var base := verts.size()
		verts.append(Vector3(sheet.position.x, 0.0, sheet.position.y))
		verts.append(Vector3(sheet.end.x, 0.0, sheet.position.y))
		verts.append(Vector3(sheet.end.x, 0.0, sheet.end.y))
		verts.append(Vector3(sheet.position.x, 0.0, sheet.end.y))
		for n in 4:
			normals.append(Vector3.UP)
		for o: int in [0, 1, 2, 0, 2, 3]:
			indices.append(base + o)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Three layers of tiling noise in one texture, for grain and blotches.
static func make_detail_texture() -> ImageTexture:
	var size := 256
	var layers: Array[Image] = []
	for i in 3:
		var noise := FastNoiseLite.new()
		noise.seed = 100 + i * 17
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH if i != 0 else FastNoiseLite.TYPE_CELLULAR
		noise.frequency = [0.06, 0.02, 0.035][i]
		noise.fractal_octaves = 3
		layers.append(noise.get_seamless_image(size, size))
	var img := Image.create(size, size, true, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			img.set_pixel(x, y, Color(layers[0].get_pixel(x, y).r, layers[1].get_pixel(x, y).r, layers[2].get_pixel(x, y).r))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
