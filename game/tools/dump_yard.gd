extends SceneTree
## Writes down what stands where in a yard, for the tool that works out its
## light (tools/light/bake_light.py).
##
##   godot --headless --path game --quit-after 3 --script res://tools/dump_yard.gd [-- MAP]
##
## Writes to build/light/MAP: yard.json with the places of all pieces and
## buildings, one file of corners and triangles per model, and the heights
## of the ground.

const OUT := "../build/light/"

var _failed := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var map_name := args[0] if args.size() > 0 else "duel_yard"
	var map: SimMapData = load("res://maps/%s.res" % map_name)
	var dir := ProjectSettings.globalize_path("res://").path_join(OUT).path_join(map_name)
	DirAccess.make_dir_recursive_absolute(dir)
	var places := []
	var models := {}
	for p in map.props:
		places.append(_place(String(p["kind"]), PropsView.placement(map, p)))
		models[String(p["kind"])] = true
	for i in map.sector_count():
		var model: String = BuildingView.MODELS.get(map.sector_types[i], "b_hq")
		places.append(_place(model, BuildingView.placement(map, i)))
		models[model] = true
	for model: String in models:
		_write_model(dir, model)
	var f := FileAccess.open(dir.path_join("heights.bin"), FileAccess.WRITE)
	f.store_buffer(map.heights.to_byte_array())
	f.close()
	var sun := -Stage.sun_direction()
	var out := {
		"map": map_name,
		"size": [map.size.x, map.size.y],
		"play_half": [map.play_half.x, map.play_half.y],
		"grid": [map.grid.x, map.grid.y],
		"cell": map.cell,
		"to_sun": [sun.x, sun.y, sun.z],
		"models": models.keys(),
		"places": places,
	}
	f = FileAccess.open(dir.path_join("yard.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("%s: %d places, %d models" % [map_name, places.size(), models.size()])
	print("RESULT: %s" % ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


func _place(model: String, t: Transform3D) -> Dictionary:
	return {"model": model, "at": [
		t.basis.x.x, t.basis.x.y, t.basis.x.z,
		t.basis.y.x, t.basis.y.y, t.basis.y.z,
		t.basis.z.x, t.basis.z.y, t.basis.z.z,
		t.origin.x, t.origin.y, t.origin.z]}


func _write_model(dir: String, model: String) -> void:
	var mesh := MeshKit.model_mesh(model)
	if mesh == null:
		print("ERROR: no model %s" % model)
		_failed = true
		return
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var f := FileAccess.open(dir.path_join(model + ".bin"), FileAccess.WRITE)
	f.store_32(verts.size())
	f.store_32(indices.size())
	f.store_buffer(verts.to_byte_array())
	f.store_buffer(uvs.to_byte_array())
	f.store_buffer(indices.to_byte_array())
	f.close()
