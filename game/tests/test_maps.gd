class_name TestMaps
extends RefCounted
## Small flat maps for rule tests. They need no baked assets.


## Five sectors in a row: home of gang 0, three scrap presses, home of gang 1.
static func line() -> SimMapData:
	var m := SimMapData.new()
	m.map_name = &"test_line"
	m.size = Vector2(240, 60)
	m.play_half = m.size * 0.5
	m.gang_count = 2
	m.navmesh = SimNav.make_flat(m.size)
	var xs: Array[float] = [-96.0, -48.0, 0.0, 48.0, 96.0]
	var types: Array[int] = [
		SimDefs.SECTOR_HOME, SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MASSE,
		SimDefs.DOCTRINE_MASSE, SimDefs.SECTOR_HOME,
	]
	var homes: Array[int] = [0, -1, -1, -1, 1]
	for i in xs.size():
		m.sector_types.append(types[i])
		m.sector_seeds.append(Vector2(xs[i], 0))
		m.sector_flags.append(Vector2(xs[i], 0))
		m.sector_spawns.append(Vector2(xs[i], 5))
		m.sector_buildings.append(Vector3(xs[i], -12, 0))
		m.sector_home_of.append(homes[i])
		var n := PackedInt32Array()
		if i > 0:
			n.append(i - 1)
		if i < xs.size() - 1:
			n.append(i + 1)
		m.sector_neighbors.append(n)
		m.sector_polygons.append(PackedVector2Array())
	return m


## The same row with other buildings between the two headquarters, and with a
## passage of 14 metres between every two sectors. Nothing stands beside the
## passages, they are only marked.
static func lane(types: Array[int]) -> SimMapData:
	var m := line()
	m.map_name = &"test_lane"
	for i in types.size():
		m.sector_types[i + 1] = types[i]
	for i in m.sector_count() - 1:
		m.links.append(i)
		m.links.append(i + 1)
		m.link_gates.append((m.sector_seeds[i] + m.sector_seeds[i + 1]) * 0.5)
		m.link_widths.append(14.0)
	return m


## Nine sectors in a square: a headquarters in each corner, five scrap
## presses between them. Gang 0 sits at the top left, then on along the rows.
static func four() -> SimMapData:
	var m := SimMapData.new()
	m.map_name = &"test_four"
	m.size = Vector2(180, 180)
	m.play_half = m.size * 0.5
	m.gang_count = 4
	m.navmesh = SimNav.make_flat(m.size)
	var homes := {0: 0, 2: 1, 6: 2, 8: 3}
	for i in 9:
		var column := i % 3
		var row := i / 3
		var at := Vector2(float(column - 1) * 60.0, float(row - 1) * 60.0)
		m.sector_types.append(SimDefs.SECTOR_HOME if homes.has(i) else SimDefs.DOCTRINE_MASSE)
		m.sector_seeds.append(at)
		m.sector_flags.append(at)
		m.sector_spawns.append(at + Vector2(0, 5))
		m.sector_buildings.append(Vector3(at.x, at.y - 12.0, 0))
		m.sector_home_of.append(homes.get(i, SimDefs.NEUTRAL))
		var n := PackedInt32Array()
		if column > 0:
			n.append(i - 1)
		if column < 2:
			n.append(i + 1)
		if row > 0:
			n.append(i - 3)
		if row < 2:
			n.append(i + 3)
		m.sector_neighbors.append(n)
		m.sector_polygons.append(PackedVector2Array())
	return m


## Seven sectors: a headquarters at every second corner of a hexagon, a scrap
## press at each of the others and one in the middle.
static func three() -> SimMapData:
	var m := SimMapData.new()
	m.map_name = &"test_three"
	m.size = Vector2(180, 180)
	m.play_half = m.size * 0.5
	m.gang_count = 3
	m.navmesh = SimNav.make_flat(m.size)
	for i in 7:
		var home := i / 2 if i % 2 == 0 and i < 6 else SimDefs.NEUTRAL
		var at := Vector2.from_angle(TAU * float(i) / 6.0) * 60.0 if i < 6 else Vector2.ZERO
		m.sector_types.append(SimDefs.SECTOR_HOME if home != SimDefs.NEUTRAL else SimDefs.DOCTRINE_MASSE)
		m.sector_seeds.append(at)
		m.sector_flags.append(at)
		m.sector_spawns.append(at + Vector2(0, 5))
		m.sector_buildings.append(Vector3(at.x, at.y - 12.0, 0))
		m.sector_home_of.append(home)
		m.sector_neighbors.append(PackedInt32Array([(i + 1) % 6, (i + 5) % 6, 6] if i < 6 else [0, 1, 2, 3, 4, 5]))
		m.sector_polygons.append(PackedVector2Array())
	return m


## The duel map as the game ships it.
static func duel() -> SimMapData:
	return load("res://maps/duel_yard.res")


static var _navs: Array[SimNav] = []


static func world(map: SimMapData, world_seed: int = 1, teams: PackedInt32Array = PackedInt32Array()) -> SimWorld:
	var nav := SimNav.new()
	nav.setup(map.navmesh)
	_navs.append(nav)
	var w := SimWorld.new()
	# Tests about fog switch it on themselves.
	w.fog = false
	w.setup(map, nav, world_seed, teams)
	return w


## Release the navigation maps of all test worlds.
static func cleanup() -> void:
	for nav in _navs:
		nav.free_rids()
	_navs.clear()
