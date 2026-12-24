extends SceneTree
## Plays matches of three or four computer players without graphics: whether
## every seat of a yard is worth the same, how long a match takes and how long
## somebody who is out has to watch.
##
##   godot --headless --path game --quit-after 3 --script res://tools/free_for_all.gd -- --from=1 --to=12
##
##   --map=quad_yard   a yard of the game, or the full path of a map file
##   --level=medium    how well they play: easy, medium, hard; several with
##                     commas give every seat its own
##   --teams           the first two against the others
##   --size=small      the little riot (see RiotSize)
##   --rows            one line for each match, to add up several runs
##   --mind=cut:0.3    other values for how the computers play, several with
##                     commas


func _initialize() -> void:
	var first := 1
	var last := 12
	var map_name := "quad_yard"
	var levels := PackedStringArray(["medium"])
	var teams := false
	var riot := RiotSize.BIG
	var rows := false
	var mind := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			first = int(a.substr(7))
		elif a.begins_with("--to="):
			last = int(a.substr(5))
		elif a.begins_with("--map="):
			map_name = a.substr(6)
		elif a.begins_with("--level="):
			levels = a.substr(8).split(",")
		elif a == "--teams":
			teams = true
		elif a.begins_with("--size="):
			riot = RiotSize.parse(a.substr(7))
		elif a == "--rows":
			rows = true
		elif a.begins_with("--mind="):
			mind = a.substr(7).split(",")
	var map: SimMapData = load(map_name if map_name.contains("/") else "res://maps/%s.res" % map_name)
	if map == null:
		printerr("no such map: ", map_name)
		quit(1)
		return
	var wins := PackedInt32Array()
	wins.resize(map.gang_count + 1)
	var lengths := PackedFloat32Array()
	var on_time := 0
	for match_seed in range(first, last + 1):
		var m := _play(map, match_seed, levels, teams, riot, mind)
		wins[m.winner if m.winner >= 0 else map.gang_count] += 1
		lengths.append(m.seconds)
		on_time += int(m.on_time)
		if rows:
			print("row %d %d %.0f %d %s %.0f %.0f %d %s %d %.0f %s" % [match_seed, m.winner, m.seconds, int(m.on_time), ",".join(m.out), m.lull, m.captures, m.most, ",".join(m.first), m.changes, m.last_change, ",".join(m.sectors)])
	lengths.sort()
	print("%d matches on %s: won by seat %s, nobody %d; ended on time %d; length %.0f to %.0f s, middle %.0f s" % [
		lengths.size(), map.map_name, str(Array(wins).slice(0, map.gang_count)), wins[map.gang_count], on_time,
		lengths[0], lengths[lengths.size() - 1], lengths[lengths.size() / 2]])
	quit()


func _play(map: SimMapData, match_seed: int, levels: PackedStringArray, teams: bool, riot: int, numbers: PackedStringArray) -> Dictionary:
	var nav := SimNav.new()
	nav.setup(map.navmesh)
	var w := SimWorld.new()
	RiotSize.apply(w, riot)
	var sides := PackedInt32Array()
	for i in map.gang_count:
		sides.append(i / 2 if teams else i)
	w.setup(map, nav, match_seed, sides)
	var minds: Array[GangAi] = []
	for i in map.gang_count:
		var mind := AiLevels.make(AiLevels.parse(levels[i % levels.size()]))
		mind.setup(i, match_seed)
		for number in numbers:
			mind.set(number.get_slice(":", 0), float(number.get_slice(":", 1)))
		minds.append(mind)
	var out := PackedStringArray()
	var first := PackedStringArray()
	var captures := 0
	var lull := 0.0
	var calm := 0.0
	var most := 0
	var ahead := -1
	var changes := 0
	var last_change := 0.0
	while w.phase != SimWorld.PHASE_ENDED and w.time < 1200.0:
		for mind in minds:
			mind.tick(w)
		w.step()
		for e: Array in w.events:
			match int(e[0]):
				SimWorld.EV_ELIMINATED:
					out.append("%d@%.0f" % [int(e[1]), w.time])
				SimWorld.EV_THROWN_OUT:
					first.append("%d@%.0f" % [int(e[1]), w.time])
				SimWorld.EV_CAPTURED:
					captures += 1
					calm = w.time
				SimWorld.EV_HIT, SimWorld.EV_DEFEATED:
					calm = w.time
		w.events.clear()
		lull = maxf(lull, w.time - calm)
		most = maxi(most, w.bodies.size())
		var now_ahead := w.leader()
		if now_ahead >= 0 and now_ahead != ahead:
			changes += int(ahead >= 0)
			last_change = w.time
			ahead = now_ahead
	nav.free_rids()
	var sectors := PackedStringArray()
	for g in w.gangs:
		sectors.append(str(g.supplied_count))
	return {"winner": w.winner, "seconds": w.time, "on_time": w.time >= SimDefs.MATCH_SECONDS, "out": out, "first": first,
		"lull": lull, "captures": captures, "most": most, "changes": changes, "last_change": last_change, "sectors": sectors}
