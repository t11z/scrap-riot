extends SceneTree
## Turns the generated models into what the game loads: for each model one
## mesh with lighter versions of itself for the distance, and three
## textures, scaled to game size, standing on the ground with its front
## along +X.
##
##   blender -b --python-exit-code 1 -P tools/assets/bake_maps.py -- NAME ...
##   godot --headless --path game --quit-after 3 --script res://tools/bake_models.gd [-- [--shapes] NAME ...]
##
## The first command works the maps out of the generated ones (see there),
## the second packs them. Without names every model in the table is packed.
## With --shapes only the meshes are made and the textures stay as they are.
##
## The textures are kept in the formats graphics chips read directly, so
## they cost a quarter of the memory of plain pictures and need no
## unpacking: colour as BC7, relief as BC5, the rest as BC1.

const SRC := "../assets/meshy/"
const MAPS := "../build/bake/"
const OUT := "res://assets/models"

## For each model:
##   src      folder below assets/meshy that holds model.glb
##   yaw      turn about the vertical axis in degrees. The files come with
##            the front of the thing along +Z; the game wants it along +X.
##   long     "x" or "z": turn a quarter more if the long side lies on the
##            other axis (for wall pieces, whose front is anybody's guess)
##   fit      box the model is scaled into, evenly on all axes: x along the
##            front, y up, z across; 0 leaves an axis free
##   stretch  extra scale per axis after the fit
##   raise    plain stretches of a tall thing that are drawn out to make it
##            taller: [from what height, to what height, by how much], in
##            metres after the fit, the lowest first
##   picture  true: there is no mesh, only its colour is packed
##   plain    true: of its textures only the colour is packed (figures are
##            lit without the others)
##   thin     how many times the finest shape is halved before anything else.
##            Walls and mountains come with more triangles than the game's
##            camera has pixels for them, even at its closest on a large
##            screen; the relief in the texture keeps what they showed.
##   islands  loose bits with fewer triangles than this are dropped
##   parts    what moves, told by where it is in the finished model, and the
##            channel of the corner colour that says how far a corner goes
##            along (see scenery.gdshader). "cut": the triangles whose middle
##            lies in the box come loose from their neighbours. "fade": the
##            corners in the box go along wholly at the height `full` and not
##            at all at `none`, so that what lies between stretches or
##            twists; with "axis" 0 it is the way along x instead.
##   plates   flat pieces added to close what a moving part laid open: the
##            lower corner, the ways to the two corners next to it, and the
##            part of the texture that covers it. Seen from both sides.
const MODELS := {
	"b_hq": {"src": "b_hq", "yaw": 90.0, "fit": Vector3(15.0, 0, 16.0)},
	"b_press": {"src": "b_press", "yaw": 90.0, "fit": Vector3(12.5, 0, 13.0), "parts": [
		# The press head.
		{"channel": 0, "mode": "cut", "box": AABB(Vector3(-3.58, 5.5, -1.76), Vector3(3.96, 1.24, 3.56))},
		# Its three pistons, and the two pipes that hang on to it.
		{"channel": 0, "mode": "fade", "box": AABB(Vector3(-2.1, 6.5, -1.6), Vector3(1.3, 0.7, 1.1)), "full": 6.95, "none": 7.2},
		{"channel": 0, "mode": "fade", "box": AABB(Vector3(-2.1, 6.5, -0.45), Vector3(1.3, 1.0, 0.95)), "full": 6.98, "none": 7.5},
		{"channel": 0, "mode": "fade", "box": AABB(Vector3(-2.1, 6.5, 0.55), Vector3(1.3, 0.7, 1.1)), "full": 6.95, "none": 7.2},
		{"channel": 0, "mode": "fade", "box": AABB(Vector3(-3.35, 6.5, -1.4), Vector3(0.85, 1.5, 0.9)), "full": 6.9, "none": 8.0},
		{"channel": 0, "mode": "fade", "box": AABB(Vector3(-3.35, 6.5, 0.6), Vector3(0.85, 1.5, 0.9)), "full": 6.9, "none": 8.0},
		# The little car under the head.
		{"channel": 2, "mode": "cut", "box": AABB(Vector3(-2.15, 1.26, -1.05), Vector3(2.55, 1.46, 2.47))},
	], "plates": [
		# The back wall, which ends where the head hides it.
		[Vector3(-3.62, 5.0, 2.1), Vector3(0, 0, -4.15), Vector3(0, 1.72, 0), Rect2(0.060, 0.617, 0.131, 0.070)],
	]},
	"b_garage": {"src": "b_garage", "yaw": 90.0, "fit": Vector3(12.5, 0, 13.0)},
	"b_workshop": {"src": "b_workshop", "yaw": 90.0, "fit": Vector3(12.5, 0, 13.0)},
	"b_dish": {"src": "b_dish", "yaw": 90.0, "fit": Vector3(9.0, 13.5, 9.0), "parts": [
		# The dish with its joint and hose, from the upper end of the mast.
		{"channel": 1, "mode": "fade", "box": AABB(Vector3(-1.3, 8.8, -2.7), Vector3(4.8, 5.0, 5.0)), "full": 9.25, "none": 8.8},
		# The wires from the joint to the aerial beside it.
		{"channel": 1, "mode": "fade", "box": AABB(Vector3(-1.3, 8.5, -2.7), Vector3(0.6, 5.0, 5.0)), "axis": 0, "full": -0.7, "none": -1.3},
	]},
	"b_fort": {"src": "b_fort", "yaw": 90.0, "fit": Vector3(12.5, 0, 13.0)},
	# Only half as deep as its ground: drawn out, and moved to the front of it.
	# Nobody sees what lies behind.
	"b_market": {"src": "b_market", "yaw": 90.0, "fit": Vector3(12.5, 0, 13.4), "stretch": Vector3(1.4, 1, 1), "shift": Vector3(2.0, 0, 0), "parts": [
		# The star on the pole turns.
		{"mode": "cut", "channel": 1, "box": AABB(Vector3(1.2, 6.96, -1.1), Vector3(0.9, 2.4, 2.7))},
	]},
	"press_yard": {"src": "press_yard", "thin": 1, "yaw": 90.0, "fit": Vector3(12.5, 0, 12.5)},
	"wall_car": {"src": "wall_car", "thin": 1, "long": "x", "fit": Vector3(11.0, 0, 0), "stretch": Vector3(1, 1.1, 1.25)},
	"wall_cubes": {"src": "wall_cubes", "long": "x", "fit": Vector3(5.7, 0, 0), "stretch": Vector3(1, 1, 1.2)},
	"wall_tires": {"src": "wall_tires", "thin": 1, "long": "x", "fit": Vector3(4.7, 0, 0), "stretch": Vector3(1, 1, 1.2)},
	"wall_fridges": {"src": "wall_fridges", "long": "x", "fit": Vector3(5.1, 0, 0), "stretch": Vector3(1, 1, 1.2)},
	"wall_drums": {"src": "wall_drums", "long": "x", "fit": Vector3(3.9, 0, 0), "stretch": Vector3(1, 1, 1.2)},
	"pillar": {"src": "pillar", "fit": Vector3(5.0, 7.2, 5.0)},
	"gate_post": {"src": "gate_post", "fit": Vector3(2.0, 3.6, 2.0)},
	# Over the front of a building nobody can use in this match.
	"boards": {"src": "boards", "yaw": 90.0, "fit": Vector3(0, 0, 6.4)},
	"car": {"src": "car", "long": "x", "fit": Vector3(8.4, 0, 4.2)},
	"tire_pile": {"src": "tire_pile", "fit": Vector3(4.8, 0, 4.8)},
	"cubes": {"src": "cubes", "fit": Vector3(4.8, 4.6, 4.8)},
	"drums": {"src": "drums", "fit": Vector3(3.5, 0, 3.5)},
	"fridge": {"src": "fridge", "long": "z", "fit": Vector3(2.8, 0, 4.5)},
	"heap_a": {"src": "heap_a", "thin": 1, "long": "x", "fit": Vector3(34.0, 0, 0), "stretch": Vector3(1, 1.6, 1)},
	"heap_b": {"src": "heap_b", "thin": 1, "long": "x", "fit": Vector3(34.0, 0, 0), "stretch": Vector3(1, 1.6, 1)},
	"cart": {"src": "cart", "yaw": 180.0, "fit": Vector3(2.7, 0, 0), "plain": true},
	"buggy": {"src": "buggy", "yaw": 180.0, "fit": Vector3(3.6, 0, 0), "plain": true},
	"jammer": {"src": "jammer", "yaw": 180.0, "fit": Vector3(3.4, 0, 0), "plain": true},
	"crane": {"src": "crane", "yaw": 180.0, "fit": Vector3(6.2, 0, 0), "plain": true},
	"drone": {"src": "drone", "yaw": 90.0, "fit": Vector3(0, 0, 2.6), "plain": true},
	"catapult": {"src": "catapult", "yaw": 180.0, "fit": Vector3(3.8, 0, 0), "plain": true},
	"toaster": {"src": "toaster", "yaw": 180.0, "fit": Vector3(2.3, 0, 0), "plain": true},
	"tower": {"src": "tower", "yaw": 90.0, "fit": Vector3(3.9, 0, 3.9), "plain": true},
	"barricade": {"src": "barricade", "yaw": 90.0, "fit": Vector3(0, 0, 5.0), "plain": true},
	# The two halves of the pipe, between tyre, clamp and pulley.
	"flag_pole": {"src": "flag_pole", "fit": Vector3(0, 5.9, 0), "raise": [[1.45, 2.65, 0.9], [3.3, 4.8, 1.1]]},
	"flag_cloth": {"picture": true},
}

var _failed := false
var _shapes_only := false


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var names := OS.get_cmdline_user_args()
	if names.has("--shapes"):
		_shapes_only = true
		names.remove_at(names.find("--shapes"))
	if names.is_empty():
		names = PackedStringArray(MODELS.keys())
	for model_name in names:
		if not MODELS.has(model_name):
			_fail("no model called %s" % model_name)
			continue
		_bake(model_name, MODELS[model_name])
	print("RESULT: %s" % ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


func _fail(what: String) -> void:
	print("ERROR: ", what)
	_failed = true


func _bake(model_name: String, spec: Dictionary) -> void:
	if spec.has("picture"):
		print("%s: a picture %d wide" % [model_name, _pack(model_name, "color")])
		return
	var path := ProjectSettings.globalize_path("res://").path_join(SRC).path_join(String(spec["src"])).path_join("model.glb")
	if not FileAccess.file_exists(path):
		print("skipped %s: %s is not there yet" % [model_name, path])
		return
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		_fail("cannot read %s" % path)
		return
	var root := doc.generate_scene(state)

	# Everything in the file as one list of corners.
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for mi in _mesh_nodes(root):
		var xf := _to_root(mi, root)
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var base := verts.size()
			var n: Variant = arrays[Mesh.ARRAY_NORMAL]
			var t: Variant = arrays[Mesh.ARRAY_TANGENT]
			var uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			if n == null or t == null or uv == null:
				_fail("%s has no normals, tangents or texture places" % model_name)
				root.free()
				return
			var tf: PackedFloat32Array = t
			for i in v.size():
				verts.append(xf * v[i])
				normals.append((xf.basis * (n as PackedVector3Array)[i]).normalized())
				var tan := (xf.basis * Vector3(tf[i * 4], tf[i * 4 + 1], tf[i * 4 + 2])).normalized()
				tangents.append_array(PackedFloat32Array([tan.x, tan.y, tan.z, tf[i * 4 + 3]]))
				uvs.append((uv as PackedVector2Array)[i])
			if idx != null:
				for i in (idx as PackedInt32Array):
					indices.append(base + i)
			else:
				for i in v.size():
					indices.append(base + i)
	root.free()
	if verts.is_empty():
		_fail("%s has no mesh" % model_name)
		return

	var before := indices.size() / 3
	var min_island := int(spec.get("islands", 0))
	indices = _drop_islands(model_name, verts, indices, min_island)
	var dropped := before - indices.size() / 3

	# Turn, scale, and stand it on the ground over the origin.
	var yaw := deg_to_rad(float(spec.get("yaw", 0.0)))
	var turn := Basis(Vector3.UP, yaw)
	var box := _bounds(verts, indices, turn)
	var long_axis := String(spec.get("long", ""))
	if (long_axis == "x" and box.size.z > box.size.x) or (long_axis == "z" and box.size.x > box.size.z):
		turn = Basis(Vector3.UP, PI * 0.5) * turn
		box = _bounds(verts, indices, turn)
	var fit: Vector3 = spec["fit"]
	var scale := INF
	for axis in 3:
		if fit[axis] > 0.0:
			scale = minf(scale, fit[axis] / box.size[axis])
	var stretch: Vector3 = spec.get("stretch", Vector3.ONE)
	var size := Vector3(scale, scale, scale) * stretch
	var centre := box.position + box.size * 0.5
	var offset := Vector3(centre.x, box.position.y, centre.z)
	# Metres it stands away from the origin, for one that does not fill its ground.
	var shift: Vector3 = spec.get("shift", Vector3.ZERO)
	# Normals of a stretched model lean the other way.
	var normal_scale := Vector3(1.0 / stretch.x, 1.0 / stretch.y, 1.0 / stretch.z)
	for i in verts.size():
		verts[i] = (turn * verts[i] - offset) * size + shift
		normals[i] = ((turn * normals[i]) * normal_scale).normalized()
		var tan := ((turn * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])) * stretch).normalized()
		tangents[i * 4] = tan.x
		tangents[i * 4 + 1] = tan.y
		tangents[i * 4 + 2] = tan.z

	for span: Array in spec.get("raise", []):
		_draw_out(verts, normals, tangents, span)
	var colors := PackedColorArray()
	if spec.has("parts"):
		colors = _mark_parts(model_name, verts, normals, tangents, uvs, indices, spec["parts"])

	for plate: Array in spec.get("plates", []):
		_add_plate(verts, normals, tangents, uvs, indices, colors, plate)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	if spec.has("parts"):
		arrays[Mesh.ARRAY_COLOR] = colors
	# The engine works out the lighter versions: the same corners, joined
	# to fewer and fewer triangles. It picks one by how large the thing
	# shows in the picture.
	var maker := _with_lighter(arrays)
	var thin := int(spec.get("thin", 0))
	if thin > 0:
		arrays = _only_used(arrays, maker.get_surface_lod_indices(0, thin - 1))
		verts = arrays[Mesh.ARRAY_VERTEX]
		indices = arrays[Mesh.ARRAY_INDEX]
		maker = _with_lighter(arrays)
	var mesh := maker.get_mesh()
	if ResourceSaver.save(mesh, "%s/%s.res" % [OUT, model_name], ResourceSaver.FLAG_COMPRESS) != OK:
		_fail("cannot save the mesh of %s" % model_name)
	var lighter := PackedInt32Array()
	for i in maker.get_surface_lod_count(0):
		lighter.append(maker.get_surface_lod_indices(0, i).size() / 3)

	var edge := 0
	if not _shapes_only:
		for map: String in (["color"] if spec.has("plain") else ["color", "normal", "orm"]):
			edge = maxi(edge, _pack(model_name, map))

	var out_size := mesh.get_aabb().size
	print("%s: %d triangles (%d dropped, lighter: %s), %d corners, %.1f long, %.1f high, %.1f wide, texture %d" % [
		model_name, indices.size() / 3, dropped, str(lighter), verts.size(), out_size.x, out_size.y, out_size.z, edge])


func _with_lighter(arrays: Array) -> ImporterMesh:
	var maker := ImporterMesh.new()
	maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	maker.generate_lods(60.0, 25.0, [])
	return maker


## The same surface with other triangles and only the corners they need.
func _only_used(arrays: Array, indices: PackedInt32Array) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var place := PackedInt32Array()
	place.resize(verts.size())
	place.fill(-1)
	var used := PackedInt32Array()
	var again := PackedInt32Array()
	for i in indices:
		if place[i] < 0:
			place[i] = used.size()
			used.append(i)
		again.append(place[i])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_INDEX] = again
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	for i in used:
		v.append(verts[i])
		n.append(normals[i])
		for part in 4:
			t.append(tangents[i * 4 + part])
		uv.append(uvs[i])
		if not colors.is_empty():
			c.append(colors[i])
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_TANGENT] = t
	out[Mesh.ARRAY_TEX_UV] = uv
	if not c.is_empty():
		out[Mesh.ARRAY_COLOR] = c
	return out


## Draws out what lies between two heights and lifts all above it. The
## packed arrays are handed over as they are and changed in place.
func _draw_out(verts: PackedVector3Array, normals: PackedVector3Array, tangents: PackedFloat32Array, span: Array) -> void:
	var from: float = span[0]
	var to: float = span[1]
	var by: float = span[2]
	var longer := 1.0 + by / (to - from)
	for i in verts.size():
		var y := verts[i].y
		verts[i].y = y + by * clampf((y - from) / (to - from), 0.0, 1.0)
		if y > from and y < to:
			normals[i] = Vector3(normals[i].x, normals[i].y / longer, normals[i].z).normalized()
			var tan := Vector3(tangents[i * 4], tangents[i * 4 + 1] * longer, tangents[i * 4 + 2]).normalized()
			tangents[i * 4] = tan.x
			tangents[i * 4 + 1] = tan.y
			tangents[i * 4 + 2] = tan.z


## Packs one map of a model and returns its edge in pixels, 0 if it fails.
func _pack(model_name: String, map: String) -> int:
	var path := ProjectSettings.globalize_path("res://").path_join(MAPS).path_join(model_name).path_join(map + ".png")
	var img := Image.load_from_file(path)
	if img == null:
		_fail("cannot read %s, run tools/assets/bake_maps.py first" % path)
		return 0
	match map:
		"color":
			img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_SRGB)
		"normal":
			# Only two of the three directions are kept, the shader works
			# out the third.
			img.convert(Image.FORMAT_RGB8)
			img.generate_mipmaps(true)
			img.convert(Image.FORMAT_RG8)
			img.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL)
		"orm":
			img.convert(Image.FORMAT_RGB8)
			img.generate_mipmaps()
			img.compress(Image.COMPRESS_S3TC)
	var tex := PortableCompressedTexture2D.new()
	# Outside the editor the packed picture is dropped after upload unless
	# asked for, and then there is nothing to save.
	tex.keep_compressed_buffer = true
	tex.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_BPTC if map == "color" else PortableCompressedTexture2D.COMPRESSION_MODE_S3TC)
	if ResourceSaver.save(tex, "%s/%s_%s.res" % [OUT, model_name, map], ResourceSaver.FLAG_COMPRESS) != OK:
		_fail("cannot save the %s texture of %s" % [map, model_name])
	return img.get_width()


## Box around the corners that triangles use, after a turn.
func _bounds(verts: PackedVector3Array, indices: PackedInt32Array, turn: Basis) -> AABB:
	var first := turn * verts[indices[0]]
	var box := AABB(first, Vector3.ZERO)
	for i in indices:
		box = box.expand(turn * verts[i])
	return box


## Leaves out loose bits of the mesh that are smaller than `min_tris`
## triangles: stray scraps the generator sometimes leaves in the air.
func _drop_islands(model_name: String, verts: PackedVector3Array, indices: PackedInt32Array, min_tris: int) -> PackedInt32Array:
	# Corners at the same place count as one, whatever their texture seam.
	var place := {}
	var of := PackedInt32Array()
	of.resize(verts.size())
	for i in verts.size():
		var key := Vector3i((verts[i] * 20000.0).round())
		if not place.has(key):
			place[key] = place.size()
		of[i] = place[key]
	var parent := PackedInt32Array()
	parent.resize(place.size())
	for i in parent.size():
		parent[i] = i
	for t in range(0, indices.size(), 3):
		var a := _root_of(parent, of[indices[t]])
		var b := _root_of(parent, of[indices[t + 1]])
		var c := _root_of(parent, of[indices[t + 2]])
		parent[b] = a
		parent[c] = a
	var count := {}
	for t in range(0, indices.size(), 3):
		var r := _root_of(parent, of[indices[t]])
		count[r] = int(count.get(r, 0)) + 1
	var sizes: Array = count.values()
	sizes.sort()
	sizes.reverse()
	if sizes.size() > 1:
		print("  %s: %d loose parts, triangles: %s" % [model_name, sizes.size(), str(sizes.slice(0, 12))])
	if min_tris <= 0:
		return indices
	var kept := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		if int(count[_root_of(parent, of[indices[t]])]) >= min_tris:
			kept.append(indices[t])
			kept.append(indices[t + 1])
			kept.append(indices[t + 2])
	return kept


## Corner colours that say how far each corner goes along with a moving
## part: one part per channel. The arrays are changed in place.
func _mark_parts(model_name: String, verts: PackedVector3Array, normals: PackedVector3Array, tangents: PackedFloat32Array, uvs: PackedVector2Array, indices: PackedInt32Array, parts: Array) -> PackedColorArray:
	var colors := PackedColorArray()
	colors.resize(verts.size())
	colors.fill(Color(0, 0, 0, 1))
	for part: Dictionary in parts:
		if part["mode"] != "cut":
			continue
		var box: AABB = part["box"]
		var channel := int(part["channel"])
		var loose := PackedByteArray()
		loose.resize(indices.size() / 3)
		var held := PackedByteArray()
		held.resize(verts.size())
		var count := 0
		for t in loose.size():
			var mid := (verts[indices[t * 3]] + verts[indices[t * 3 + 1]] + verts[indices[t * 3 + 2]]) / 3.0
			if box.has_point(mid):
				loose[t] = 1
				count += 1
			else:
				for k in 3:
					held[indices[t * 3 + k]] = 1
		var twin := {}
		for t in loose.size():
			if loose[t] == 0:
				continue
			for k in range(t * 3, t * 3 + 3):
				var i := indices[k]
				if held[i] == 1:
					if not twin.has(i):
						twin[i] = verts.size()
						verts.append(verts[i])
						normals.append(normals[i])
						uvs.append(uvs[i])
						colors.append(colors[i])
						for m in 4:
							tangents.append(tangents[i * 4 + m])
					i = twin[i]
					indices[k] = i
				var c := colors[i]
				c[channel] = 1.0
				colors[i] = c
		if count == 0:
			_fail("%s: nothing lies in a part's box" % model_name)
		print("  %s: %d triangles come loose, %d corners doubled" % [model_name, count, twin.size()])
	var before := {}
	for part: Dictionary in parts:
		if part["mode"] != "fade":
			continue
		var box: AABB = part["box"]
		var channel := int(part["channel"])
		var axis := int(part.get("axis", 1))
		var full: float = part["full"]
		var none: float = part["none"]
		var count := 0
		for i in verts.size():
			if not box.has_point(verts[i]):
				continue
			# Where two boxes meet, both hold the corner back.
			var key := Vector2i(i, channel)
			var c := colors[i]
			c[channel] = clampf((verts[i][axis] - none) / (full - none), 0.0, 1.0) * (c[channel] if before.has(key) else 1.0)
			colors[i] = c
			before[key] = true
			count += 1
		if count == 0:
			_fail("%s: nothing lies in a part's box" % model_name)
		print("  %s: %d corners stretch or twist" % [model_name, count])
	return colors


## Adds a flat piece that shows on both sides.
func _add_plate(verts: PackedVector3Array, normals: PackedVector3Array, tangents: PackedFloat32Array, uvs: PackedVector2Array, indices: PackedInt32Array, colors: PackedColorArray, plate: Array) -> void:
	var at: Vector3 = plate[0]
	var right: Vector3 = plate[1]
	var up: Vector3 = plate[2]
	var look: Rect2 = plate[3]
	var n := right.cross(up).normalized()
	for side: float in [1.0, -1.0]:
		var first := verts.size()
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			verts.append(at + right * corner.x + up * corner.y)
			normals.append(n * side)
			uvs.append(look.position + look.size * Vector2(corner.x, 1.0 - corner.y))
			tangents.append_array(PackedFloat32Array([right.normalized().x, right.normalized().y, right.normalized().z, side]))
			colors.append(Color(0, 0, 0, 1))
		# The engine shows the side on which the corners run clockwise.
		indices.append_array(PackedInt32Array([first, first + 2, first + 1, first, first + 3, first + 2] if side > 0.0 else [first, first + 1, first + 2, first, first + 2, first + 3]))


func _root_of(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _mesh_nodes(node: Node, into: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		into.append(node)
	for child in node.get_children():
		_mesh_nodes(child, into)
	return into


func _to_root(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t
