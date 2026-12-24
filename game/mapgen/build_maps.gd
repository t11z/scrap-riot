extends SceneTree
## Builds maps from their definitions and saves them for the game: all of
## them, or those that are named.
##
##   godot --headless --path game --script res://mapgen/build_maps.gd [-- quad_yard]
##
## Writes res://maps/<name>.res with its two images for the terrain shader
## (<name>_ctrl.png and <name>_sectors.png), and a picture
## for checking into build/maps/ next to the project.


func _initialize() -> void:
	var failed := false
	var wanted := OS.get_cmdline_user_args()
	for builder: MapBuilder in [MapDuelYard.define(), MapTriYard.define(), MapQuadYard.define()]:
		if not wanted.is_empty() and not wanted.has(String(builder.map_name)):
			continue
		var started := Time.get_ticks_msec()
		var map := builder.build()
		var base := "res://maps/%s" % builder.map_name
		var err := ResourceSaver.save(map, base + ".res")
		if err != OK:
			push_error("cannot save %s.res: %d" % [base, err])
			failed = true
		builder.control.save_png(base + "_ctrl.png")
		builder.sector_image.save_png(base + "_sectors.png")
		var out_dir := ProjectSettings.globalize_path("res://").path_join("../build/maps")
		DirAccess.make_dir_recursive_absolute(out_dir)
		builder.debug_image(map).save_png(out_dir.path_join("%s.png" % builder.map_name))
		print("%s: %d sectors, %d links, %d blockers, %d props, %.1f s" % [
			builder.map_name, map.sector_count(), map.links.size() / 2, map.blockers.size(),
			map.props.size(), float(Time.get_ticks_msec() - started) / 1000.0])
		for line in builder.report:
			print("  ", line)
			if line.begins_with("ERROR"):
				failed = true
	quit(1 if failed else 0)
