extends SceneTree
## Lets the armies of the five doctrines fight each other at equal cost and
## prints how far each one comes out ahead, in hundredths of what it cost.
## On the counter wheel every doctrine has to beat the next two.
##
##   godot --headless --path game --quit-after 3 --script res://tools/wheel.gd
##
##   --cost=3,6          build cycles each side has spent
##   --level=1,2         highest level of the doctrines
##   --base=0,0.34       part of each army that is Rabauken
##   --fights=8          fights for each scene, half of them with sides swapped
##   --pairs=masse:mobil only these, the one that should win first
##   --set=buggy.hp=90   another value for a kind, any number of them
##   --short             only one line for each pair
##   --armies            who fights in each of them


func _initialize() -> void:
	var costs: Array[int] = [3, 6]
	var levels: Array[int] = [2]
	var bases: Array[float] = [0.0, 0.34]
	var fights := 8
	var pairs: Array[Vector2i] = []
	var short := false
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--cost="):
			costs.assign(Array(v.split(",")).map(func(x: String) -> int: return int(x)))
		elif a.begins_with("--level="):
			levels.assign(Array(v.split(",")).map(func(x: String) -> int: return int(x)))
		elif a.begins_with("--base="):
			bases.assign(Array(v.split(",")).map(func(x: String) -> float: return float(x)))
		elif a.begins_with("--fights="):
			fights = int(v)
		elif a.begins_with("--pairs="):
			for p in v.split(","):
				pairs.append(Vector2i(SimDefs.DOCTRINE_KEYS.find(StringName(p.get_slice(":", 0))), SimDefs.DOCTRINE_KEYS.find(StringName(p.get_slice(":", 1)))))
		elif a.begins_with("--set="):
			var kind := SimDefs.UNIT_KEYS.find(StringName(v.get_slice(".", 0)))
			if kind < 0 or not SimDefs.unit(kind).change(v.substr(v.find(".") + 1), a.get_slice("=", 2)):
				print("unknown: ", a)
				quit(1)
				return
		elif a == "--short":
			short = true
		elif a == "--armies":
			for level in levels:
				for base in bases:
					for cost in costs:
						for d in SimDefs.DOCTRINE_COUNT:
							print("level %d, cost %d, base %.2f: %s" % [level, cost, base, Wheel.army(d, cost, level, base).map(func(k: int) -> String: return SimDefs.UNIT_KEYS[k])])
	if pairs.is_empty():
		for d in SimDefs.DOCTRINE_COUNT:
			for step in [1, 2]:
				pairs.append(Vector2i(d, (d + step) % SimDefs.DOCTRINE_COUNT))
	var wheel := Wheel.new()
	for p in pairs:
		var sum := 0.0
		var wins := 0.0
		var n := 0
		var parts := ""
		for level in levels:
			for base in bases:
				for cost in costs:
					var line := ""
					for scene in Wheel.SCENES:
						# A fortress stays where it is.
						if (p.x == SimDefs.DOCTRINE_FESTUNG and scene != &"defend") or (p.y == SimDefs.DOCTRINE_FESTUNG and scene != &"attack"):
							continue
						var r := wheel.series(scene, Wheel.army(p.x, cost, level, base), Wheel.army(p.y, cost, level, base), cost, fights, p)
						sum += r[0]
						wins += r[1]
						n += 1
						line += "  %s %+4.0f (%3.0f %%, %2.0f s)" % [scene, r[0] * 100.0, r[1] * 100.0, r[2]]
					parts += "    level %d, cost %d, %2.0f %% Rabauken:%s\n" % [level, cost, base * 100.0, line]
		print("%-8s > %-8s %+4.0f   wins %3.0f %%" % [SimDefs.DOCTRINE_KEYS[p.x], SimDefs.DOCTRINE_KEYS[p.y], sum / float(n) * 100.0, wins / float(n) * 100.0])
		if not short:
			print(parts.trim_suffix("\n"))
	wheel.finish()
	print("RESULT: OK")
	quit()
