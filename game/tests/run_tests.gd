extends SceneTree
## Headless test runner:
##   godot --headless --path game --script res://tests/run_tests.gd
## Add `-- --bench` to also print the cost of a simulation step under load, or
## `-- --only=doctrine,team` to run the suites with such names alone.

const SUITES: Array[String] = [
	"res://tests/sim_rule_tests.gd",
	"res://tests/team_tests.gd",
	"res://tests/doctrine_tests.gd",
	"res://tests/riot_tests.gd",
	"res://tests/ai_tests.gd",
	"res://tests/tutorial_tests.gd",
	"res://tests/wheel_tests.gd",
	"res://tests/map_tests.gd",
	"res://tests/view_tests.gd",
	"res://tests/music_tests.gd",
	"res://tests/net_tests.gd",
	"res://tests/server_tests.gd",
	"res://tests/guide_tests.gd",
]


## A mistake in a script ends the test it happens in without a word to it.
class Mistakes extends Logger:
	var lines: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT and function != "GDScript::reload":
			lines.append("%s:%d, in %s: %s" % [file, line, function, rationale if rationale != "" else code])


func _initialize() -> void:
	var mistakes := Mistakes.new()
	OS.add_logger(mistakes)
	var total := 0
	var failed: Array[String] = []
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",", false)
	for path in SUITES:
		if not only.is_empty() and not Array(only).any(func(name: String) -> bool: return path.contains(name)):
			continue
		var script: GDScript = load(path)
		# A script with a mistake in it still loads, only without its tests.
		if script == null or not script.can_instantiate():
			failed.append("%s: cannot load" % path)
			continue
		var names: Array[String] = []
		for m in script.get_script_method_list():
			var n: String = m["name"]
			if n.begins_with("test_"):
				names.append(n)
		for n in names:
			var suite: Object = script.new()
			suite.set("_current", n)
			mistakes.lines.clear()
			suite.call(n)
			TestMaps.cleanup()
			total += 1
			var f: Array[String] = suite.get("failures")
			f.append_array(mistakes.lines)
			if f.is_empty():
				print("  ok    ", n)
			else:
				print("  FAIL  ", n)
				for line in f:
					print("        ", line)
				failed.append_array(f)
	print("")
	print("%d tests, %d failed checks" % [total, failed.size()])
	if OS.get_cmdline_user_args().has("--bench"):
		_bench(TestMaps.line(), Vector2(0, 0))
		_bench(TestMaps.duel(), Vector2(0, 5))
		TestMaps.cleanup()
	# A script error would leave the runner without a verdict. Callers look
	# for this line, not only at the exit code.
	print("RESULT: %s" % ("FAILED" if not failed.is_empty() else "OK"))
	quit(1 if not failed.is_empty() else 0)


## Cost of a step with the 48-troop load the game must carry.
func _bench(map: SimMapData, meet: Vector2) -> void:
	var w := TestMaps.world(map, 5)
	for g in w.gangs:
		g.slots[0] = SimDefs.DOCTRINE_MASSE
	# Fill up to 96 bodies: the worst case of 48 troop slots, all Masse.
	for g in w.gangs:
		while w.bodies.size() < 48 * (g.id + 1):
			var kind := SimDefs.UNIT_BLECHKARREN if w.bodies.size() % 2 == 0 else SimDefs.UNIT_DOSENWERFER
			var b := w._spawn(g, kind, g.home_sector, w.bodies.size() % 12, 12)
			b.hp = 100000.0
	var ids0 := PackedInt32Array()
	var ids1 := PackedInt32Array()
	for b in w.bodies:
		if b.gang == 0:
			ids0.append(b.id)
		else:
			ids1.append(b.id)
	w.cmd_move(0, ids0, meet, true)
	w.cmd_move(1, ids1, meet, true)
	var steps := 600
	var worst := 0
	var t0 := Time.get_ticks_usec()
	for i in steps:
		var s0 := Time.get_ticks_usec()
		w.step()
		worst = maxi(worst, Time.get_ticks_usec() - s0)
	var total_usec := Time.get_ticks_usec() - t0
	print("bench %s: %d bodies, %d steps, %.3f ms per step on average, %.3f ms worst" % [
		map.map_name, w.bodies.size(), steps, float(total_usec) / float(steps) / 1000.0, float(worst) / 1000.0])
