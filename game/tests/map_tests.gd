extends RefCounted
## Checks on the maps the game ships: fair, connected and walkable.

var failures: Array[String] = []
var _current: String = ""


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


## Steps between two sectors along passages.
func steps_between(m: SimMapData, from: int, to: int) -> int:
	var dist := {from: 0}
	var queue: Array[int] = [from]
	var qi := 0
	while qi < queue.size():
		var s := queue[qi]
		qi += 1
		for n in m.sector_neighbors[s]:
			if not dist.has(n):
				dist[n] = int(dist[s]) + 1
				queue.append(n)
	return dist.get(to, 999)


func test_duel_map_layout() -> void:
	var m := TestMaps.duel()
	check(m != null, "map loads")
	if m == null:
		return
	check(m.sector_count() == 13, "13 sectors")
	check(m.gang_count == 2, "two gangs")
	var homes: Array[int] = [-1, -1]
	var per_type := {}
	for i in m.sector_count():
		if m.sector_home_of[i] >= 0:
			homes[m.sector_home_of[i]] = i
			check(m.sector_types[i] == SimDefs.SECTOR_HOME, "a headquarters stands in a home sector")
		else:
			per_type[m.sector_types[i]] = int(per_type.get(m.sector_types[i], 0)) + 1
	check(homes[0] >= 0 and homes[1] >= 0, "both gangs have a home")
	for d in SimDefs.DOCTRINE_COUNT:
		check(int(per_type.get(d, 0)) >= 2, "type %d appears at least twice" % d)
	check(int(per_type.get(SimDefs.SECTOR_MARKET, 0)) == 1, "one flea market")
	# Every type within two steps of each headquarters.
	for g in 2:
		for d in SimDefs.DOCTRINE_COUNT:
			var best := 999
			for i in m.sector_count():
				if m.sector_types[i] == d:
					best = mini(best, steps_between(m, homes[g], i))
			check(best <= 2, "gang %d reaches type %d in two steps (needs %d)" % [g, d, best])
	check(steps_between(m, homes[0], homes[1]) >= 4, "the headquarters are at least four steps apart")


func test_duel_map_is_fair() -> void:
	var m := TestMaps.duel()
	for i in m.sector_count():
		var j := m.sector_mirror[i]
		check(m.sector_mirror[j] == i, "mirror of mirror is the sector itself")
		check(m.sector_types[i] == m.sector_types[j], "sector %d and its mirror %d have one type" % [i, j])
		check(m.sector_flags[i].distance_to(-m.sector_flags[j]) < 0.01, "flags of %d and %d mirror each other" % [i, j])
		check(m.sector_spawns[i].distance_to(-m.sector_spawns[j]) < 0.01, "spawns of %d and %d mirror each other" % [i, j])
		var hi := m.sector_home_of[i]
		var hj := m.sector_home_of[j]
		check((hi < 0 and hj < 0) or (hi >= 0 and hj >= 0 and hi != hj), "homes mirror each other")
		for n in m.sector_neighbors[i]:
			check(m.sector_neighbors[j].has(m.sector_mirror[n]), "passage %d-%d has a mirror image" % [i, n])
			check(m.sector_neighbors[n].has(i), "passage %d-%d works both ways" % [i, n])
	# Walls and scenery: every blocker has a twin on the other side.
	for b in m.blockers:
		var c: Vector2 = ((b["a"] as Vector2) + (b["b"] as Vector2)) * 0.5 if b["shape"] == &"capsule" else b["c"]
		var twin := false
		for o in m.blockers:
			if o["shape"] != b["shape"]:
				continue
			var oc: Vector2 = ((o["a"] as Vector2) + (o["b"] as Vector2)) * 0.5 if o["shape"] == &"capsule" else o["c"]
			if oc.distance_to(-c) < 0.05:
				twin = true
				break
		check(twin, "blocker at %s has a twin" % c)
		if not twin:
			break


func test_duel_map_is_walkable() -> void:
	look_at_the_ways(TestMaps.duel())


## A way leads from every flag to every other one, and open ground is open.
func look_at_the_ways(m: SimMapData) -> void:
	var nav := SimNav.new()
	nav.setup(m.navmesh)
	check(nav.is_ready(), "navigation mesh loads")
	for i in m.sector_count():
		check(nav.snap(m.sector_spawns[i]).distance_to(m.sector_spawns[i]) < 2.6, "spawn of sector %d is on walkable ground" % i)
		check(nav.snap(m.sector_flags[i]).distance_to(m.sector_flags[i]) < 2.6, "flag of sector %d can be reached" % i)
		for j in m.sector_count():
			if j <= i:
				continue
			var path := nav.find_path(m.sector_flags[i], m.sector_flags[j])
			var ok := path.size() >= 2
			if ok:
				var last := path[path.size() - 1]
				ok = Vector2(last.x, last.z).distance_to(m.sector_flags[j]) < 2.6
			check(ok, "a path leads from flag %d to flag %d" % [i, j])
	# Where the map says a body may stand without asking, the navigation
	# mesh agrees.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var open := 0
	var off := 0
	for k in 4000:
		var p := Vector2(rng.randf_range(-m.play_half.x, m.play_half.x), rng.randf_range(-m.play_half.y, m.play_half.y))
		if m.is_open(p):
			check(m.outside(p) < 0.0, "no open ground beyond the edge of the yard")
			open += 1
			if nav.snap(p).distance_to(p) > 0.3:
				off += 1
	check(open > 1500, "most of the yard is open ground (%d of 4000)" % open)
	check(off == 0, "open ground lies on the navigation mesh (%d points off)" % off)
	nav.free_rids()


func test_duel_map_match_runs() -> void:
	var m := TestMaps.duel()
	var hashes: Array[int] = []
	for run in 2:
		var w := TestMaps.world(m, 42)
		check(w.bodies.size() == 6, "three troops each at the start")
		for g in 2:
			var ids := PackedInt32Array()
			for b in w.bodies:
				if b.gang == g:
					ids.append(b.id)
			w.cmd_move(g, ids, m.sector_flags[6], true)
		var captured := false
		for i in 900:
			w.step()
			for e: Array in w.events:
				if e[0] == SimWorld.EV_HIT:
					captured = true
		check(captured, "the gangs meet and fight at the centre")
		hashes.append(w.state_hash())
	check(hashes[0] == hashes[1], "the same seed and orders give the same match")


func three() -> SimMapData:
	return load("res://maps/tri_yard.res")


func centre_of(b: Dictionary) -> Vector2:
	return ((b["a"] as Vector2) + (b["b"] as Vector2)) * 0.5 if b["shape"] == &"capsule" else b["c"]


func test_yard_for_three_layout() -> void:
	var m := three()
	check(m.sector_count() == 19 and m.gang_count == 3, "19 sectors for three gangs")
	var per_type := {}
	for type in m.sector_types:
		per_type[type] = int(per_type.get(type, 0)) + 1
	for d in SimDefs.DOCTRINE_COUNT:
		check(per_type.get(d, 0) == 3, "one sector of type %d for each gang" % d)
	check(per_type.get(SimDefs.SECTOR_MARKET, 0) == 1, "one flea market")
	for g in 3:
		var home := m.sector_home_of.find(g)
		for d in SimDefs.DOCTRINE_COUNT:
			var best := 999
			for i in m.sector_count():
				if m.sector_types[i] == d:
					best = mini(best, steps_between(m, home, i))
			check(best <= 2, "gang %d reaches type %d in two steps (needs %d)" % [g, d, best])
		check(steps_between(m, home, m.sector_home_of.find((g + 1) % 3)) == 4, "four steps to the neighbour")


## A third of a turn puts every gang in the place of the next one, and what
## each of them meets on its left it meets on its right as well.
func test_yard_for_three_is_fair() -> void:
	var m := three()
	var turn := TAU / 3.0
	for i in m.sector_count():
		var j := m.sector_mirror[i]
		check(m.sector_mirror[m.sector_mirror[j]] == i, "three turns lead back to sector %d" % i)
		check(m.sector_types[i] == m.sector_types[j], "sectors %d and %d have one type" % [i, j])
		for spots: PackedVector2Array in [m.sector_seeds, m.sector_flags, m.sector_spawns]:
			check(spots[i].rotated(turn).distance_to(spots[j]) < 0.01, "sector %d looks like sector %d" % [i, j])
		if m.sector_home_of[i] >= 0:
			check(m.sector_home_of[j] == (m.sector_home_of[i] + 1) % 3, "and so do the headquarters")
		for n in m.sector_neighbors[i]:
			check(m.sector_neighbors[j].has(m.sector_mirror[n]), "passage %d-%d has its images" % [i, n])
	for b in m.blockers:
		var c := centre_of(b)
		var turned := false
		var mirrored := false
		for o in m.blockers:
			if o["shape"] == b["shape"]:
				turned = turned or centre_of(o).distance_to(c.rotated(turn)) < 0.05
				mirrored = mirrored or centre_of(o).distance_to(Vector2(-c.x, c.y)) < 0.05
		check(turned and mirrored, "what stands at %s stands in all six places" % c)
	# The mesh is the same for everybody, to the last corner.
	var corners := {}
	for v in m.navmesh.get_vertices():
		corners[Vector2i(roundi(v.x * 20.0), roundi(v.z * 20.0))] = true
	var lonely := 0
	for v in m.navmesh.get_vertices():
		var p := Vector2(v.x, v.z).rotated(turn) * 20.0
		var found := false
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				found = found or corners.has(Vector2i(roundi(p.x) + dx, roundi(p.y) + dz))
		lonely += 0 if found else 1
	check(lonely == 0, "%d corners of the walkable ground have no image" % lonely)


func test_yard_for_three_is_walkable() -> void:
	look_at_the_ways(three())


## Whoever flies, points or looks beyond the edge is brought back to it.
func test_nothing_leaves_a_round_yard() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for m: SimMapData in [three(), TestMaps.duel()]:
		for inset: float in [0.0, 5.0]:
			for k in 400:
				var p := Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.6, 1.6)) * m.play_half
				var q := m.hold_in(p, inset)
				check(m.outside(q) < 0.001 - inset, "%s lies in the yard" % q)
				if m.outside(p) < -inset:
					check(q == p, "what is inside stays where it is")
				else:
					check(absf(m.outside(q) + inset) < 0.001, "what is outside goes to the edge and no further")
					check(q.distance_to(p) < m.outside(p) * 1.5 + inset * 1.5 + 0.01, "and to the near side of it")


## What people choose from has its yard, with a seat for every gang.
func test_every_lineup_has_its_yard() -> void:
	for which in Lineup.COUNT:
		var name := Lineup.yard(which)
		check(NetProtocol.yards().has(name), "%s is played on %s, and it is there" % [Lineup.KEYS[which], name])
		var m: SimMapData = load("res://maps/%s.res" % name)
		check(m.gang_count == Lineup.seats(which) and Lineup.sides(which).size() == m.gang_count, "%s: a seat and a side for each of its gangs" % Lineup.KEYS[which])
		for part: String in ["_light.res", "_litter.res", "_small.webp", "_ctrl.png", "_sectors.png"]:
			check(ResourceLoader.exists("res://maps/" + name + part), "%s has its %s" % [name, part])
		for lang in GameSettings.LANGUAGES:
			var texts := load("res://i18n/together.%s.translation" % lang) as Translation
			check(not String(texts.get_message(Lineup.text(which))).is_empty(), "%s has a name in %s" % [Lineup.KEYS[which], lang])
		check(Lineup.parse(Lineup.KEYS[which], -1) == which, "and its word leads to it")
	check(Lineup.parse("nonsense") == Lineup.DUEL, "any other word is a duel")


## The ground asks a picture which sector a spot belongs to. It is baked along
## with the map and has to be of the same day.
func test_sector_pictures_fit_the_maps() -> void:
	for name in NetProtocol.yards():
		var m: SimMapData = load("res://maps/%s.res" % name)
		check(m.sector_count() <= SimMapData.MOST_SECTORS, "%s: few enough sectors for the ground" % name)
		var path := ProjectSettings.globalize_path("res://maps/%s_sectors.png" % name)
		if FileAccess.get_file_as_bytes(path).slice(1, 4).get_string_from_ascii() != "PNG":
			print("  %s: no picture of the sectors in this copy, not checked" % name)
			continue
		var img := Image.load_from_file(path)
		for i in m.sector_count():
			var spot := Vector2i((m.sector_flags[i] / m.size + Vector2(0.5, 0.5)) * Vector2(img.get_size()))
			var told := roundi(img.get_pixelv(spot).r * 255.0) / 8
			check(told == i, "%s: the flag of sector %d stands in it, not in %d" % [name, i, told])
