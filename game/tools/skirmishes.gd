extends SceneTree
## Lets troops fight as they do in a match (see Skirmish), without graphics,
## and prints how much each side has left. tools/duels.gd shows the same for
## open ground; a kind of troop is only good against another when it holds
## up here, too.
##
##   godot --headless --path game --quit-after 3 --script res://tools/skirmishes.gd
##
##   --pairs=1:0,2:1     kinds that ram or advance and kinds they meet
##   --costs=2:2,4:4     build cycles of both sides
##   --scenes=far,walk   which of them (all of them otherwise)
##   --fights=6          fights for each number
##   --set=1:plate:0.5   other values for a kind, several with commas
##
## Each number is what is left of the first side minus what is left of the
## second, in hundredths of what the first side has spent.


func _initialize() -> void:
	var pairs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 1), Vector2i(0, 2)]
	var costs: Array[Vector2i] = [Vector2i(1, 1), Vector2i(3, 3), Vector2i(6, 6), Vector2i(2, 3)]
	var scenes := Skirmish.SCENES.duplicate()
	var fights := 6
	for a in OS.get_cmdline_user_args():
		var value := a.get_slice("=", 1)
		if a.begins_with("--pairs="):
			pairs = _pairs(value)
		elif a.begins_with("--costs="):
			costs = _pairs(value)
		elif a.begins_with("--scenes="):
			scenes.clear()
			for s in value.split(",", false):
				scenes.append(StringName(s))
		elif a.begins_with("--fights="):
			fights = int(value)
		elif a.begins_with("--set="):
			for part in value.split(",", false):
				var bits := part.split(":")
				if not SimDefs.unit(int(bits[0])).change(bits[1], bits[2]):
					printerr("no such value: ", bits[1])
					quit(1)
					return
	var skirmish := Skirmish.new()
	var head := "%-26s" % ""
	for s in scenes:
		head += "%9s" % s
	print(head)
	for p in pairs:
		for c in costs:
			var line := "%-26s" % ("%d %s : %d %s" % [c.x, SimDefs.UNIT_KEYS[p.x].left(6), c.y, SimDefs.UNIT_KEYS[p.y].left(6)])
			for s in scenes:
				var r := skirmish.series(s, Skirmish.of(p.x, c.x), Skirmish.of(p.y, c.y), fights)
				line += "%+9.0f" % (100.0 * (r[0] - r[1]) / float(fights) / float(c.x))
			print(line)
	skirmish.finish()
	print("RESULT: OK")
	quit()


func _pairs(text: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for part in text.split(",", false):
		out.append(Vector2i(int(part.get_slice(":", 0)), int(part.get_slice(":", 1))))
	return out
