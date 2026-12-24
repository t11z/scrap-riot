extends SceneTree
## Packs the soft light of a yard, worked out by tools/light/bake_light.py,
## into the file the game loads: game/maps/MAP_light.res.
##
##   godot --headless --path game --quit-after 3 --script res://tools/pack_light.gd [-- MAP]

const SRC := "../build/light/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var map_name := args[0] if args.size() > 0 else "duel_yard"
	var dir := ProjectSettings.globalize_path("res://").path_join(SRC).path_join(map_name)
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("light.json")))
	var out := YardLight.new()
	var cells := _vec(info["air_cells"])
	out.cells = Vector3i(cells)
	out.origin = _vec(info["air_origin"])
	out.cell = _vec(info["air_cell"])
	out.sun = _vec(info["sun"])
	out.light = FileAccess.get_file_as_bytes(dir.path_join("air_light.bin"))
	out.way = FileAccess.get_file_as_bytes(dir.path_join("air_way.bin"))
	out.around_edge = int(info["around_edge"])
	out.around = FileAccess.get_file_as_bytes(dir.path_join("around.bin"))
	var want := out.cells.x * out.cells.y * out.cells.z * 4
	var good := out.light.size() == want and out.way.size() == want and out.around.size() % 6 == 0
	var path := "res://maps/%s_light.res" % map_name
	good = good and ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS) == OK
	print("%s: %s cells of air, surroundings %d pixels, %d KB" % [path, str(out.cells), out.around_edge, FileAccess.get_file_as_bytes(path).size() / 1024])
	print("RESULT: %s" % ("OK" if good else "FAILED"))
	quit(0 if good else 1)


func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))
