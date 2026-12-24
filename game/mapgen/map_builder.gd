class_name MapBuilder
extends RefCounted
## Turns a map definition into SimMapData: sector outlines, scrap walls with
## passages, scenery, terrain and the baked navigation mesh. Runs only in the
## map tool, never in the game.
##
## Maps repeat (see `symmetry`). The definition lists every sector; walls and
## scenery are generated for one part of the yard and copied into the others.

## A yard for two or four gangs: symmetric under both mirrors, x and z.
const QUARTERS := 0
## A yard for three gangs: symmetric under three mirrors through the centre,
## one of them x. So every gang has a third of it, and both halves of a third
## are mirror images of each other.
const SIXTHS := 1
const THIRD := TAU / 3.0
## The part that is generated: everything on the inner side of these normals,
## which belong to mirrors through the centre.
const PART_SIDES := [
	[Vector2(1, 0), Vector2(0, 1)],
	[Vector2(-1, 0), Vector2(0.5, 0.8660254)],
]

# Channels of the control image the terrain shader reads.
const CTRL_ROAD := 0
const CTRL_HARD := 1
const CTRL_GREEN := 2
const CTRL_SHADE := 3

const CTRL_PIXELS_PER_UNIT := 2

## Pieces a wall is made of: [kind, length along the wall, weight].
const WALL_PIECES := [
	[&"wall_car", 10.6, 3.0],
	[&"wall_cubes", 5.4, 2.0],
	[&"wall_tires", 4.4, 2.0],
	[&"wall_fridges", 4.8, 1.5],
	[&"wall_drums", 3.6, 1.5],
]

## How far outside the yard the ring of junk mountains stands, how far
## apart they are and how many loose pieces lie in front of them.
const BORDER_OUT := 10.5
const BORDER_STEP := 26.0
const BORDER_LOOSE := 54

## Height of the ridge of scrap under a wall.
const WALL_RIDGE := 0.9

## Wall pieces may grow by this factor to close the gaps between them.
const WALL_GROW := 1.16

## Loose scenery that blocks the way: [kind, shape, a, b, weight]. For a
## circle `a` is the radius, for a box `a` and `b` are the half extents, for a
## capsule `a` is half the inner length and `b` the radius.
const SCATTER := [
	[&"car", &"capsule", 3.3, 2.2, 3.0],
	[&"tire_pile", &"circle", 2.4, 0.0, 2.0],
	[&"cubes", &"box", 2.6, 2.6, 2.0],
	[&"drums", &"circle", 1.8, 0.0, 2.0],
	[&"fridge", &"box", 1.3, 2.2, 1.5],
]

var map_name: StringName = &"map"
var symmetry := QUARTERS
var play_half := Vector2(120, 80)
## Edge of the yard if it is no rectangle (see SimMapData.outline).
var outline := PackedVector2Array()
## Width of the scenery strip around the playable area.
var margin := 32.0
var cell := 2.0
var rng_seed := 1
var wall_radius := 2.3
var default_gate := 14.0
var road_half := 3.2
## One piece of loose scenery per this much sector area.
var scatter_area := 720.0

var seeds := PackedVector2Array()
var types := PackedInt32Array()
var home_of := PackedInt32Array()
var flags := PackedVector2Array()
var spawns := PackedVector2Array()
var buildings := PackedVector3Array()
var building_half: Array[Vector2] = []

## [a, b, width, has_pos, pos]
var _link_defs: Array = []
## [sector, inset_top, inset_bottom, height]
var _plateaus: Array = []
var _roads: Array[PackedVector2Array] = []
var _manual_road_sectors: Dictionary = {}
var _extra: Array = []  # [blocker, prop kind]

# Results of the build, kept for the images.
var edges: Array[Dictionary] = []
var vertices := PackedVector2Array()
var control: Image = null
var sector_image: Image = null
var report: Array[String] = []

var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _noise2 := FastNoiseLite.new()
var _wall_blockers: Array[Dictionary] = []
var _rim := PackedVector3Array()


# =============================================================================
# Definition
# =============================================================================

## Adds a sector. The building stands at `building` (x, z, and the way its
## front looks as an angle in the x/z plane) on a footprint of `half`. The
## camera looks north, so fronts look south or diagonally south; the flag and
## the point where troops appear are given on their own.
func add_sector(type: int, seed: Vector2, building: Vector3, half: Vector2, home: int, flag: Vector2, spawn: Vector2) -> int:
	seeds.append(seed)
	types.append(type)
	home_of.append(home)
	buildings.append(building)
	building_half.append(half)
	flags.append(flag)
	spawns.append(spawn)
	return seeds.size() - 1


## Joins two neighbouring sectors by a passage through their wall.
func add_link(a: int, b: int, width: float = -1.0, gate: Variant = null) -> void:
	_link_defs.append([a, b, width if width > 0.0 else default_gate, gate != null, gate if gate != null else Vector2.ZERO])


## Raises the ground of a sector: flat on top, sloping down towards its border.
func add_plateau(sector: int, inset_top: float, inset_bottom: float, height: float) -> void:
	_plateaus.append([sector, inset_top, inset_bottom, height])


## Adds a road by hand. It is copied into every part of the yard.
func add_road(points: PackedVector2Array) -> void:
	for t in _images():
		var road := PackedVector2Array()
		for p in points:
			road.append(_mirror_pos(p, t))
		var known := false
		for other in _roads:
			if other == road:
				known = true
		if not known:
			_roads.append(road)


## Sectors whose roads are all given by hand.
func manual_roads(sector: int) -> void:
	_manual_road_sectors[sector] = true


## Adds a blocker with its scenery, copied into every part of the yard.
func add_blocker(blocker: Dictionary, prop_kind: StringName) -> void:
	_extra.append([blocker, prop_kind])


# =============================================================================
# Build
# =============================================================================

func build() -> SimMapData:
	assert(seeds.size() <= SimMapData.MOST_SECTORS)
	_rng.seed = rng_seed
	_noise.seed = rng_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.035
	_noise.fractal_octaves = 3
	_noise2.seed = rng_seed + 77
	_noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise2.frequency = 0.11
	_noise2.fractal_octaves = 2
	_rim = SimMapData.sides_of(outline)

	var m := SimMapData.new()
	m.map_name = map_name
	m.play_half = play_half
	m.outline = outline
	m.size = (play_half + Vector2(margin, margin)) * 2.0
	m.cell = cell
	m.grid = Vector2i(int(round(m.size.x / cell)) + 1, int(round(m.size.y / cell)) + 1)
	m.sector_types = types
	m.sector_seeds = seeds
	m.sector_flags = flags
	m.sector_spawns = spawns
	m.sector_buildings = buildings
	m.sector_home_of = home_of
	var gangs := 0
	for h in home_of:
		gangs = maxi(gangs, h + 1)
	m.gang_count = gangs

	_sector_outlines(m)
	_find_edges(m)
	_apply_links(m)
	_build_walls(m)
	_add_fixed_blockers(m)
	_scatter(m)
	_border(m)
	_build_clearance(m)
	_build_roads(m)
	_build_heights(m)
	_bake_navmesh(m)
	_build_control(m)
	_build_sector_image(m)
	_verify(m)
	return m


# --- Symmetry ------------------------------------------------------------------

## How many times each point of the generated part lies in the yard.
func _images() -> int:
	return 4 if symmetry == QUARTERS else 6


## The images of a point, the first being itself. Quarters: mirrored in x, in
## z, and in both. Sixths: mirrored in x, and both turned by one and by two
## thirds.
func _mirror_pos(p: Vector2, t: int) -> Vector2:
	if symmetry == SIXTHS:
		return Vector2(-p.x if t & 1 else p.x, p.y).rotated(THIRD * float(t >> 1))
	return Vector2(-p.x if t & 1 else p.x, -p.y if t & 2 else p.y)


func _mirror_rot(rot: float, t: int) -> float:
	var r := rot
	if t & 1:
		r = PI - r
	if symmetry == SIXTHS:
		r += THIRD * float(t >> 1)
	elif t & 2:
		r = -r
	return wrapf(r, -PI, PI)


## True if this image is turned over: its corners run the other way round.
func _is_turned_over(t: int) -> bool:
	return t & 1 == 1 if symmetry == SIXTHS else t == 1 or t == 2


func _mirror_blocker(b: Dictionary, t: int) -> Dictionary:
	var out := b.duplicate()
	match b["shape"]:
		&"circle":
			out["c"] = _mirror_pos(b["c"], t)
		&"capsule":
			out["a"] = _mirror_pos(b["a"], t)
			out["b"] = _mirror_pos(b["b"], t)
		&"box":
			out["c"] = _mirror_pos(b["c"], t)
			out["rot"] = _mirror_rot(b["rot"], t)
	return out


static func _blocker_centre(b: Dictionary) -> Vector2:
	if b["shape"] == &"capsule":
		return ((b["a"] as Vector2) + (b["b"] as Vector2)) * 0.5
	return b["c"]


## True for points of the part that is generated.
func _in_part(p: Vector2) -> bool:
	for n: Vector2 in PART_SIDES[symmetry]:
		if p.dot(n) > 0.001:
			return false
	return true


## The image of a point that lies in the first part, or in the opposite one
## for quarters. Folds the noise, so that the ground repeats without a seam.
func _fold(p: Vector2) -> Vector2:
	if symmetry == QUARTERS:
		return p.abs()
	var q := Vector2(absf(p.x), p.y)
	var n: Vector2 = PART_SIDES[SIXTHS][1]
	q -= n * maxf(q.dot(n), 0.0) * 2.0
	return Vector2(absf(q.x), q.y)


## How far a point lies outside the yard; negative inside.
func _outside(p: Vector2) -> float:
	if _rim.is_empty():
		return maxf(absf(p.x) - play_half.x, absf(p.y) - play_half.y)
	var best := -INF
	for s in _rim:
		best = maxf(best, p.x * s.x + p.y * s.y - s.z)
	return best


func _add_blocker_sym(m: SimMapData, b: Dictionary) -> void:
	for t in _images():
		var img := _mirror_blocker(b, t)
		var c := _blocker_centre(img)
		var known := false
		for other in m.blockers:
			if other["shape"] == img["shape"] and other["kind"] == img["kind"] and _blocker_centre(other).distance_to(c) < 0.05:
				known = true
				break
		if not known:
			m.blockers.append(img)


func _add_prop_sym(m: SimMapData, kind: StringName, pos: Vector2, rot: float, scale: float, tint: int) -> void:
	for t in _images():
		var p := _mirror_pos(pos, t)
		var known := false
		for other in m.props:
			if other["kind"] == kind and (other["pos"] as Vector2).distance_to(p) < 0.05:
				known = true
				break
		if not known:
			m.props.append({"kind": kind, "pos": p, "rot": _mirror_rot(rot, t), "scale": scale, "tint": tint})


# --- Sector outlines --------------------------------------------------------------

func _sector_outlines(m: SimMapData) -> void:
	var n := seeds.size()
	m.sector_polygons.clear()
	m.sector_mirror.resize(n)
	for i in n:
		var poly := _whole_yard()
		for j in n:
			if j != i:
				poly = _clip(poly, (seeds[i] + seeds[j]) * 0.5, seeds[j] - seeds[i])
		m.sector_polygons.append(poly)
		m.sector_mirror[i] = -1
		for j in n:
			if seeds[j].distance_to(seeds[i].rotated(PI if symmetry == QUARTERS else THIRD)) < 0.01:
				m.sector_mirror[i] = j
		assert(m.sector_mirror[i] >= 0, "sector %d has no mirror image" % i)


func _whole_yard() -> PackedVector2Array:
	if not outline.is_empty():
		return outline.duplicate()
	return PackedVector2Array([
		Vector2(-play_half.x, -play_half.y), Vector2(play_half.x, -play_half.y),
		Vector2(play_half.x, play_half.y), Vector2(-play_half.x, play_half.y),
	])


## Keeps the part of a convex polygon on the near side of a line.
static func _clip(poly: PackedVector2Array, mid: Vector2, normal: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := poly.size()
	for i in count:
		var a := poly[i]
		var b := poly[(i + 1) % count]
		var da := (a - mid).dot(normal)
		var db := (b - mid).dot(normal)
		if da <= 0.0:
			out.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			out.append(a + (b - a) * (da / (da - db)))
	return out


## Borders shared by two sectors, and the corners where walls meet.
func _find_edges(m: SimMapData) -> void:
	edges.clear()
	vertices = PackedVector2Array()
	var n := seeds.size()
	for i in n:
		var poly := m.sector_polygons[i]
		for k in poly.size():
			var p := poly[k]
			var q := poly[(k + 1) % poly.size()]
			if p.distance_to(q) < 0.5:
				continue
			var mid := (p + q) * 0.5
			var own := mid.distance_to(seeds[i])
			for j in n:
				if j > i and absf(mid.distance_to(seeds[j]) - own) < 0.01:
					edges.append({"a": i, "b": j, "p": p, "q": q, "linked": false, "gate": mid, "width": 0.0})
					for v in [p, q]:
						var known := false
						for other in vertices:
							if other.distance_to(v) < 0.05:
								known = true
						if not known:
							vertices.append(v)


func _apply_links(m: SimMapData) -> void:
	m.sector_neighbors.clear()
	for i in seeds.size():
		m.sector_neighbors.append(PackedInt32Array())
	m.links = PackedInt32Array()
	m.link_gates = PackedVector2Array()
	m.link_widths = PackedFloat32Array()
	for def: Array in _link_defs:
		var a: int = mini(def[0], def[1])
		var b: int = maxi(def[0], def[1])
		var found := false
		for e in edges:
			if e["a"] == a and e["b"] == b:
				found = true
				e["linked"] = true
				e["width"] = float(def[2])
				if def[3]:
					# Project the wanted spot onto the border.
					var p: Vector2 = e["p"]
					var q: Vector2 = e["q"]
					var d := (q - p).normalized()
					e["gate"] = p + d * clampf(((def[4] as Vector2) - p).dot(d), 0.0, p.distance_to(q))
				m.links.append(a)
				m.links.append(b)
				m.link_gates.append(e["gate"])
				m.link_widths.append(e["width"])
				m.sector_neighbors[a].append(b)
				m.sector_neighbors[b].append(a)
		assert(found, "sectors %d and %d share no border" % [a, b])
	for i in seeds.size():
		var sorted := Array(m.sector_neighbors[i])
		sorted.sort()
		m.sector_neighbors[i] = PackedInt32Array(sorted)


# --- Walls ----------------------------------------------------------------------

func _build_walls(m: SimMapData) -> void:
	_wall_blockers.clear()
	for e in edges:
		var p: Vector2 = e["p"]
		var q: Vector2 = e["q"]
		var d := (q - p).normalized()
		var length := p.distance_to(q)
		var spans: Array[Vector2] = []
		if e["linked"]:
			var at := ((e["gate"] as Vector2) - p).dot(d)
			var half := float(e["width"]) * 0.5
			spans.append(Vector2(0.0, at - half))
			spans.append(Vector2(at + half, length))
		else:
			spans.append(Vector2(0.0, length))
		for span in spans:
			if span.y - span.x < 0.2:
				continue
			var s0 := p + d * span.x
			var s1 := p + d * span.y
			if not _in_part((s0 + s1) * 0.5):
				continue
			# A wall runs from a corner to a passage. Its round end reaches
			# exactly to the edge of the passage.
			var gate_at_start := span.x > 0.1
			var gate_at_end := span.y < length - 0.1
			var a := s0 + d * (wall_radius if gate_at_start else 0.0)
			var b := s1 - d * (wall_radius if gate_at_end else 0.0)
			if a.distance_to(b) < 0.3 or (b - a).dot(d) <= 0.0:
				_add_blocker_sym(m, {"shape": &"circle", "kind": &"wall", "c": (s0 + s1) * 0.5, "r": wall_radius})
			else:
				_add_blocker_sym(m, {"shape": &"capsule", "kind": &"wall", "a": a, "b": b, "r": wall_radius})
			_wall_props(m, s0, s1, gate_at_start, gate_at_end)
			if gate_at_start:
				_add_prop_sym(m, &"gate_post", s0 + d * 1.1, d.angle(), 1.0, 0)
			if gate_at_end:
				_add_prop_sym(m, &"gate_post", s1 - d * 1.1, (-d).angle(), 1.0, 0)
	for v in vertices:
		if not _in_part(v):
			continue
		_add_blocker_sym(m, {"shape": &"circle", "kind": &"wall", "c": v, "r": wall_radius + 0.5})
		_add_prop_sym(m, &"pillar", v, 0.0, 1.0, 0)
	for b in m.blockers:
		_wall_blockers.append(b)


## Fills a stretch of wall with scrap, piece by piece.
func _wall_props(m: SimMapData, s0: Vector2, s1: Vector2, post_at_start: bool, post_at_end: bool) -> void:
	var d := (s1 - s0).normalized()
	var from := 2.2 if post_at_start else wall_radius + 0.6
	var to := s0.distance_to(s1) - (2.2 if post_at_end else wall_radius + 0.6)
	var room := to - from
	if room < 3.0:
		return
	var picked: Array = []
	var used := 0.0
	var last: StringName = &""
	while true:
		var fits: Array = []
		var total := 0.0
		for piece: Array in WALL_PIECES:
			if float(piece[1]) <= room - used and piece[0] != last:
				fits.append(piece)
				total += float(piece[2])
		if fits.is_empty():
			break
		var roll := _rng.randf() * total
		var choice: Array = fits[0]
		for piece: Array in fits:
			roll -= float(piece[2])
			if roll <= 0.0:
				choice = piece
				break
		picked.append(choice)
		used += float(choice[1])
		last = choice[0]
	if picked.is_empty():
		return
	# The pieces grow a little to fill the stretch; what is still left over
	# is spread as gaps between them.
	var grow := minf(room / used, WALL_GROW)
	var gap := (room - used * grow) / float(picked.size())
	var at := from + gap * 0.5
	for piece: Array in picked:
		var length := float(piece[1]) * grow
		var mid := s0 + d * (at + length * 0.5)
		var rot := d.angle() if _rng.randf() < 0.5 else (-d).angle()
		_add_prop_sym(m, piece[0], mid, rot, grow, _rng.randi_range(0, 3))
		at += length + gap


func _add_fixed_blockers(m: SimMapData) -> void:
	for i in seeds.size():
		var b := buildings[i]
		m.blockers.append({"shape": &"box", "kind": &"building", "c": Vector2(b.x, b.y), "half": building_half[i], "rot": b.z})
	for entry: Array in _extra:
		var blocker: Dictionary = entry[0]
		var rot: float = blocker.get("rot", 0.0)
		for t in _images():
			var img := _mirror_blocker(blocker, t)
			var c := _blocker_centre(img)
			# A mirror image that lands on a building is the building itself:
			# the ground plan stays symmetric, only what stands there differs.
			var taken := false
			for other in m.blockers:
				if _blocker_centre(other).distance_to(c) < 0.5:
					taken = true
					break
			if taken:
				continue
			m.blockers.append(img)
			m.props.append({"kind": entry[1], "pos": c, "rot": _mirror_rot(rot, t), "scale": 1.0, "tint": 0})


# --- Loose scenery ------------------------------------------------------------------

func _scatter(m: SimMapData) -> void:
	var gate_spots: Array = []
	for e in edges:
		if e["linked"]:
			gate_spots.append([e["gate"], float(e["width"]) * 0.5 + 7.0])
	var road_lines := _all_roads(m)
	for i in seeds.size():
		var poly := m.sector_polygons[i]
		# Only what lies inside the part that is generated.
		var part := poly
		for n: Vector2 in PART_SIDES[symmetry]:
			part = _clip(part, Vector2.ZERO, n)
		if part.size() < 3:
			continue
		var area := _area(part)
		var wanted := int(floor(area / scatter_area))
		if _plateau_of(i) >= 0:
			wanted = 0
		var lo := part[0]
		var hi := part[0]
		for p in part:
			lo = lo.min(p)
			hi = hi.max(p)
		var placed := 0
		var tries := 0
		while placed < wanted and tries < 520:
			tries += 1
			var total := 0.0
			for s: Array in SCATTER:
				total += float(s[4])
			var roll := _rng.randf() * total
			var pick: Array = SCATTER[0]
			for s: Array in SCATTER:
				roll -= float(s[4])
				if roll <= 0.0:
					pick = s
					break
			# A wreck needs the most room, so it gets the first go.
			if placed == 0 and tries <= 120:
				pick = SCATTER[0]
			var pos := Vector2(_rng.randf_range(lo.x, hi.x), _rng.randf_range(lo.y, hi.y))
			var rot := _rng.randf_range(-PI, PI)
			var blocker := _scatter_blocker(pick, pos, rot)
			var reach := _blocker_reach(blocker)
			if not Geometry2D.is_point_in_polygon(pos, part):
				continue
			# Twins across a mirror line must leave room to walk between them.
			var ok := true
			for n: Vector2 in PART_SIDES[symmetry]:
				if absf(pos.dot(n)) < reach + 2.6:
					ok = false
			if not ok or -_outside(pos) < reach + 5.0:
				continue
			for other in m.blockers:
				var gap := SimMapData.blocker_distance(other, pos) - reach
				var need := 7.0 if other["kind"] == &"building" else 5.2
				if gap < need:
					ok = false
					break
			if not ok:
				continue
			for flag in flags:
				if pos.distance_to(flag) < reach + 11.0:
					ok = false
					break
			if not ok:
				continue
			for spot: Array in gate_spots:
				if pos.distance_to(spot[0]) < float(spot[1]) + reach:
					ok = false
					break
			if not ok:
				continue
			for sp in spawns:
				if pos.distance_to(sp) < reach + 7.0:
					ok = false
					break
			if not ok:
				continue
			for road in road_lines:
				if _polyline_distance(road, pos) < reach + road_half + 1.8:
					ok = false
					break
			if not ok:
				continue
			_add_blocker_sym(m, blocker)
			_add_prop_sym(m, pick[0], pos, rot, 1.0, _rng.randi_range(0, 3))
			placed += 1
		if placed < wanted:
			report.append("sector %d: placed %d of %d scenery pieces" % [i, placed, wanted])


## Rings the yard with mountains of junk and strews loose scrap over the
## bank in front of them. Nobody walks out there, so nothing here blocks
## and nothing has to mirror.
func _border(m: SimMapData) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed + 1000
	var along := Vector2(play_half.x + BORDER_OUT, play_half.y + BORDER_OUT)
	var spots: Array = _ring(rng) if not outline.is_empty() else _frame(rng, along)  # [pos, rot, on the camera's side]
	for spot: Array in spots:
		# The high heap would hide the yard's edge on the camera's side.
		var kind: StringName = &"heap_a" if spot[2] or rng.randf() < 0.45 else &"heap_b"
		m.props.append({"kind": kind, "pos": spot[0], "rot": wrapf(float(spot[1]), -PI, PI), "scale": rng.randf_range(0.92, 1.12), "tint": rng.randi_range(0, 3)})
	# Loose scrap on the slope between the yard and the heaps.
	var loose: Array[StringName] = [&"car", &"tire_pile", &"tire_pile", &"fridge", &"drums", &"drums", &"cubes"]
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < BORDER_LOOSE and tries < 6000:
		tries += 1
		var pos := Vector2(rng.randf_range(-along.x, along.x), rng.randf_range(-along.y, along.y))
		var out := _outside(pos)
		if out < 2.6 or out > 5.2:
			continue
		var ok := true
		for other in placed:
			if other.distance_to(pos) < 7.5:
				ok = false
				break
		if not ok:
			continue
		placed.append(pos)
		m.props.append({"kind": loose[rng.randi() % loose.size()], "pos": pos, "rot": rng.randf_range(-PI, PI), "scale": rng.randf_range(0.9, 1.1), "tint": rng.randi_range(0, 3)})


## Places for the heaps around a rectangle: corners first, then the four
## sides between them.
func _frame(rng: RandomNumberGenerator, along: Vector2) -> Array:
	var spots: Array = []
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			spots.append([Vector2(sx * (along.x - 4.0), sz * (along.y - 4.0)), Vector2(sx, -sz).angle(), sz > 0.0])
	for side in 4:
		var horizontal := side < 2
		var span := (along.x if horizontal else along.y) - 20.0
		var count := int(round(span * 2.0 / BORDER_STEP))
		for i in count:
			var t := -span + (float(i) + 0.5) * span * 2.0 / float(count) + rng.randf_range(-2.0, 2.0)
			var depth := rng.randf_range(-1.5, 2.5)
			var way := -1.0 if side % 2 == 0 else 1.0
			var pos := Vector2(t, way * (along.y + depth)) if horizontal else Vector2(way * (along.x + depth), t)
			var rot := (0.0 if horizontal else PI * 0.5) + rng.randf_range(-0.12, 0.12)
			if rng.randf() < 0.5:
				rot += PI
			spots.append([pos, rot, horizontal and way > 0.0])
	return spots


## Places for the heaps around a yard that is no rectangle, evenly along it.
func _ring(rng: RandomNumberGenerator) -> Array:
	var ring := PackedVector2Array()
	var whole := 0.0
	for i in _rim.size():
		# Where this side and the next one meet when both are moved out.
		var a := _rim[i]
		var b := _rim[(i + 1) % _rim.size()]
		var det := a.x * b.y - a.y * b.x
		var ca := a.z + BORDER_OUT
		var cb := b.z + BORDER_OUT
		ring.append(Vector2(ca * b.y - cb * a.y, a.x * cb - b.x * ca) / det)
	for i in ring.size():
		whole += ring[i].distance_to(ring[(i + 1) % ring.size()])
	var count := int(round(whole / BORDER_STEP))
	var spots: Array = []
	for k in count:
		var at := (float(k) + 0.5) * whole / float(count) + rng.randf_range(-2.0, 2.0)
		var depth := rng.randf_range(-1.5, 2.5)
		var i := 0
		while at > ring[i].distance_to(ring[(i + 1) % ring.size()]) and i < ring.size() - 1:
			at -= ring[i].distance_to(ring[i + 1])
			i += 1
		var side := _rim[(i + 1) % _rim.size()]
		var way := (ring[(i + 1) % ring.size()] - ring[i]).normalized()
		var rot := way.angle() + rng.randf_range(-0.12, 0.12)
		if rng.randf() < 0.5:
			rot += PI
		spots.append([ring[i] + way * at + Vector2(side.x, side.y) * depth, rot, side.y > 0.4])
	return spots


static func _scatter_blocker(pick: Array, pos: Vector2, rot: float) -> Dictionary:
	match pick[1]:
		&"capsule":
			var d := Vector2.from_angle(rot) * float(pick[2])
			return {"shape": &"capsule", "kind": pick[0], "a": pos - d, "b": pos + d, "r": float(pick[3])}
		&"box":
			return {"shape": &"box", "kind": pick[0], "c": pos, "half": Vector2(float(pick[2]), float(pick[3])), "rot": rot}
	return {"shape": &"circle", "kind": pick[0], "c": pos, "r": float(pick[2])}


## Largest distance from the centre of a blocker to its edge.
static func _blocker_reach(b: Dictionary) -> float:
	match b["shape"]:
		&"capsule":
			return (b["a"] as Vector2).distance_to(b["b"]) * 0.5 + float(b["r"])
		&"box":
			return (b["half"] as Vector2).length()
	return float(b["r"])


static func _area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	for i in poly.size():
		sum += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(sum) * 0.5


func _plateau_of(sector: int) -> int:
	for i in _plateaus.size():
		if int(_plateaus[i][0]) == sector:
			return i
	return -1


# --- Clearance ------------------------------------------------------------------------

func _build_clearance(m: SimMapData) -> void:
	var gx := int(round(m.size.x / SimMapData.CLEAR_CELL))
	var gz := int(round(m.size.y / SimMapData.CLEAR_CELL))
	m.clear_grid = Vector2i(gx, gz)
	m.clearance = PackedByteArray()
	m.clearance.resize(gx * gz)
	var cap := 255.0 / SimMapData.CLEAR_SCALE
	# Bounding boxes, so that far blockers cost four comparisons.
	var boxes: Array[Rect2] = []
	for b in m.blockers:
		var c := _blocker_centre(b)
		var reach := _blocker_reach(b) + cap
		boxes.append(Rect2(c - Vector2(reach, reach), Vector2(reach, reach) * 2.0))
	for cz in gz:
		var z := -m.size.y * 0.5 + (float(cz) + 0.5) * SimMapData.CLEAR_CELL
		for cx in gx:
			var x := -m.size.x * 0.5 + (float(cx) + 0.5) * SimMapData.CLEAR_CELL
			var p := Vector2(x, z)
			var d := minf(cap, -_outside(p))
			if d > 0.0:
				for i in boxes.size():
					if boxes[i].has_point(p):
						d = minf(d, SimMapData.blocker_distance(m.blockers[i], p))
						if d <= 0.0:
							break
			m.clearance[cz * gx + cx] = clampi(int(floor(maxf(d, 0.0) * SimMapData.CLEAR_SCALE)), 0, 255)


# --- Roads ----------------------------------------------------------------------------

func _build_roads(m: SimMapData) -> void:
	pass  # Roads are gathered on demand by _all_roads.


## Every road of the map as a polyline: the ones given by hand, and a straight
## one from each passage to the flags on both sides.
func _all_roads(m: SimMapData) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	out.append_array(_roads)
	for e in edges:
		if not e["linked"]:
			continue
		for side: int in [e["a"], e["b"]]:
			if not _manual_road_sectors.has(side):
				out.append(PackedVector2Array([e["gate"], flags[side]]))
	return out


static func _polyline_distance(line: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in line.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best


# --- Terrain --------------------------------------------------------------------------

## Signed distance to a convex polygon, negative inside. Exact along the
## edges, a little short around the corners.
static func _polygon_distance(poly: PackedVector2Array, p: Vector2) -> float:
	var best := -INF
	var clockwise := 0.0
	for i in poly.size():
		clockwise += poly[i].cross(poly[(i + 1) % poly.size()])
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var edge := (b - a).normalized()
		var normal := Vector2(edge.y, -edge.x) if clockwise > 0.0 else Vector2(-edge.y, edge.x)
		best = maxf(best, (p - a).dot(normal))
	return best


## Like _polygon_distance, but sides that lie on the edge of the yard do
## not count.
func _border_distance(poly: PackedVector2Array, p: Vector2) -> float:
	var best := -INF
	var clockwise := 0.0
	for i in poly.size():
		clockwise += poly[i].cross(poly[(i + 1) % poly.size()])
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if _on_rim(a, b):
			continue
		var edge := (b - a).normalized()
		var normal := Vector2(edge.y, -edge.x) if clockwise > 0.0 else Vector2(-edge.y, edge.x)
		best = maxf(best, (p - a).dot(normal))
	return best


## True if a side of a sector lies on the edge of the yard.
func _on_rim(a: Vector2, b: Vector2) -> bool:
	for s in _rim:
		if absf(a.x * s.x + a.y * s.y - s.z) < 0.01 and absf(b.x * s.x + b.y * s.y - s.z) < 0.01:
			return true
	if not _rim.is_empty():
		return false
	var on_x := absf(absf(a.x) - play_half.x) < 0.01 and absf(absf(b.x) - play_half.x) < 0.01 and a.x * b.x > 0.0
	var on_z := absf(absf(a.y) - play_half.y) < 0.01 and absf(absf(b.y) - play_half.y) < 0.01 and a.y * b.y > 0.0
	return on_x or on_z


func _noise_at(p: Vector2) -> float:
	var q := _fold(p)
	return _noise.get_noise_2d(q.x, q.y)


func _noise2_at(p: Vector2) -> float:
	var q := _fold(p)
	return _noise2.get_noise_2d(q.x, q.y)


func _wall_distance(p: Vector2) -> float:
	var best := INF
	for b in _wall_blockers:
		best = minf(best, SimMapData.blocker_distance(b, p))
	return best


func height_of(m: SimMapData, p: Vector2) -> float:
	var h := 0.22 * _noise_at(p) + 0.08 * _noise2_at(p)
	for plateau: Array in _plateaus:
		var sd := _polygon_distance(m.sector_polygons[int(plateau[0])], p)
		h += float(plateau[3]) * (1.0 - smoothstep(-float(plateau[1]), -float(plateau[2]), sd))
	# Scrap piles up along the walls and into a ridge under them, which
	# closes the gaps between the pieces of a wall.
	var wd := _wall_distance(p)
	if wd < 4.0:
		h += 0.45 * (1.0 - smoothstep(-1.0, 4.0, wd))
		h += WALL_RIDGE * (1.0 - smoothstep(-wall_radius, -0.2, wd))
	# The yard is ringed by a bank of junk that falls away again further
	# out and is level where the ground mesh ends.
	var out := _outside(p)
	if out > -3.0:
		var bank := smoothstep(-3.0, 12.0, out) * (1.0 - 0.85 * smoothstep(17.0, margin - 2.0, out))
		h += bank * (3.6 + 1.8 * _noise_at(p * 1.7 + Vector2(40, 40)) + 0.6 * _noise2_at(p))
		h *= 1.0 - smoothstep(margin - 7.0, margin - 0.6, out)
	return h


func _build_heights(m: SimMapData) -> void:
	m.heights = PackedFloat32Array()
	m.heights.resize(m.grid.x * m.grid.y)
	for iz in m.grid.y:
		var z := -m.size.y * 0.5 + float(iz) * cell
		for ix in m.grid.x:
			var x := -m.size.x * 0.5 + float(ix) * cell
			m.heights[iz * m.grid.x + ix] = height_of(m, Vector2(x, z))


# --- Navigation mesh -------------------------------------------------------------------

func _bake_navmesh(m: SimMapData) -> void:
	# Only one part is baked and then copied, so that all gangs walk on
	# exactly the same mesh. For quarters the bake reaches a little past the
	# two mirror lines, which keeps their edges from being pulled in by the
	# agent radius. The mirrors of sixths do not run along the axes: there the
	# whole yard is baked, and one part cut out of it.
	var border := 4.0
	var quarter := NavigationMesh.new()
	quarter.cell_size = 0.5
	quarter.cell_height = 0.25
	quarter.agent_radius = SimMapData.AGENT_RADIUS
	quarter.agent_height = 2.0
	quarter.agent_max_climb = 0.5
	quarter.agent_max_slope = 45.0
	quarter.region_min_size = 4.0
	quarter.region_merge_size = 20.0
	quarter.edge_max_length = 0.0
	quarter.edge_max_error = 1.0
	quarter.vertices_per_polygon = 6.0
	quarter.detail_sample_distance = 6.0
	quarter.detail_sample_max_error = 1.0
	var hx := play_half.x
	var hz := play_half.y
	var src := NavigationMeshSourceGeometryData3D.new()
	if symmetry == QUARTERS:
		quarter.filter_baking_aabb = AABB(Vector3(-hx - border, -2.0, -hz - border), Vector3(hx + border * 2.0, 6.0, hz + border * 2.0))
		quarter.border_size = border
	var ground := PackedVector3Array()
	var yard := _whole_yard()
	for i in range(1, yard.size() - 1):
		for p: Vector2 in [yard[0], yard[i], yard[i + 1]]:
			ground.append(Vector3(p.x, 0, p.y))
	src.add_faces(ground, Transform3D())
	for b in m.blockers:
		src.add_projected_obstruction(_outline(b), -1.0, 4.0, false)
	NavigationServer3D.bake_from_source_geometry_data(quarter, src)

	var nm := NavigationMesh.new()
	nm.cell_size = quarter.cell_size
	nm.cell_height = quarter.cell_height
	nm.agent_radius = quarter.agent_radius
	nm.agent_height = quarter.agent_height
	nm.agent_max_climb = quarter.agent_max_climb
	var verts := PackedVector3Array()
	var index := {}
	var parts := _baked_part(quarter)
	for t in _images():
		for part in parts:
			var ids := PackedInt32Array()
			for v in part:
				var id := _corner(index, verts, _mirror_pos(v, t))
				if not ids.has(id):
					ids.append(id)
			if ids.size() < 3:
				continue
			# One mirror turns a polygon over; put it back the right way up.
			if _is_turned_over(t):
				ids.reverse()
			nm.add_polygon(ids)
	nm.set_vertices(verts)
	m.navmesh = nm
	report.append("navigation mesh: %d vertices, %d polygons" % [verts.size(), nm.get_polygon_count()])


## The polygons of the baked mesh that lie in the generated part.
func _baked_part(baked: NavigationMesh) -> Array[PackedVector2Array]:
	var corners := baked.get_vertices()
	var out: Array[PackedVector2Array] = []
	var strays := 0
	for i in baked.get_polygon_count():
		var poly := PackedVector2Array()
		for k in baked.get_polygon(i):
			var p := Vector2(corners[k].x, corners[k].z)
			if symmetry == QUARTERS:
				if p.x > 0.01 or p.y > 0.01:
					strays += 1
				p = Vector2(minf(p.x, 0.0), minf(p.y, 0.0))
			else:
				# Corners just beside a mirror go onto it, or the cut would
				# leave slivers.
				for n: Vector2 in PART_SIDES[symmetry]:
					if absf(p.dot(n)) < 0.15:
						p -= n * p.dot(n)
			poly.append(p)
		if symmetry == SIXTHS:
			for n: Vector2 in PART_SIDES[symmetry]:
				if poly.size() >= 3:
					poly = _clip(poly, Vector2.ZERO, n)
			if poly.size() < 3 or _area(poly) < 0.005:
				continue
		out.append(poly)
	if strays > 0:
		report.append("ERROR: %d navigation mesh corners lie beyond the mirror lines" % strays)
	return out


## Number of a corner of the mesh; the images of a corner on a mirror are one.
func _corner(index: Dictionary, verts: PackedVector3Array, p: Vector2) -> int:
	var key := Vector2i(roundi(p.x * 100.0), roundi(p.y * 100.0))
	if index.has(key):
		return index[key]
	# Turning costs the last digits: it may have been rounded the other way.
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var id: int = index.get(key + Vector2i(dx, dz), -1)
			if id >= 0 and Vector2(verts[id].x, verts[id].z).distance_to(p) < 0.004:
				return id
	index[key] = verts.size()
	verts.append(Vector3(p.x, 0.0, p.y))
	return verts.size() - 1


## Outline of a blocker as a polygon on the ground.
static func _outline(b: Dictionary) -> PackedVector3Array:
	var pts := PackedVector2Array()
	match b["shape"]:
		&"circle":
			for i in 12:
				pts.append((b["c"] as Vector2) + Vector2.from_angle(TAU * float(i) / 12.0) * float(b["r"]) * 1.035)
		&"capsule":
			var a: Vector2 = b["a"]
			var c: Vector2 = b["b"]
			var base := (c - a).angle()
			for i in 7:
				pts.append(c + Vector2.from_angle(base - PI * 0.5 + PI * float(i) / 6.0) * float(b["r"]) * 1.035)
			for i in 7:
				pts.append(a + Vector2.from_angle(base + PI * 0.5 + PI * float(i) / 6.0) * float(b["r"]) * 1.035)
		&"box":
			var half: Vector2 = b["half"]
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				pts.append((b["c"] as Vector2) + (corner * half).rotated(float(b["rot"])))
	var out := PackedVector3Array()
	for p in pts:
		out.append(Vector3(p.x, 0.0, p.y))
	return out


# --- Control image ----------------------------------------------------------------------

## Paints the image the terrain shader blends its ground kinds from: red is
## road, green is hard ground (concrete and steel plate), blue is weeds and
## alpha is shade. Smooth masks, so the shader can sharpen them at any zoom.
func _build_control(m: SimMapData) -> void:
	var ppu := CTRL_PIXELS_PER_UNIT
	var w := int(m.size.x) * ppu
	var h := int(m.size.y) * ppu
	control = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var roads := _all_roads(m)
	var road_boxes: Array[Rect2] = []
	for road in roads:
		var lo := road[0]
		var hi := road[0]
		for p in road:
			lo = lo.min(p)
			hi = hi.max(p)
		road_boxes.append(Rect2(lo, hi - lo).grow(road_half + 3.0))
	# Hard ground of a sector: a slab under the building, a round place
	# around the flag and a strip that joins the two.
	var pads: Array = []  # [centre, half, rot, flag, flag radius, strip half width]
	for i in seeds.size():
		var b := buildings[i]
		var home := home_of[i] >= 0
		pads.append([Vector2(b.x, b.y), building_half[i] + Vector2(2.2, 2.2), b.z, flags[i], 10.5 if home else 8.6, 5.5 if home else 4.5])
	for py in h:
		var z := -m.size.y * 0.5 + (float(py) + 0.5) / float(ppu)
		for px in w:
			var x := -m.size.x * 0.5 + (float(px) + 0.5) / float(ppu)
			var p := Vector2(x, z)
			var clear := m.clearance_at(p)
			var inside := -_outside(p)
			# Road.
			var rd := INF
			for i in roads.size():
				if road_boxes[i].has_point(p):
					rd = minf(rd, _polyline_distance(roads[i], p))
			var wobble := 0.9 * _noise2_at(p * 1.9)
			var road := 1.0 - smoothstep(road_half - 1.2, road_half + 1.2, rd + wobble)
			# Hard ground: slabs under the buildings, plates on the plateaus.
			var hard := 0.0
			for pad: Array in pads:
				var pc: Vector2 = pad[0]
				var pf: Vector2 = pad[3]
				if inside < -1.0 or (p.distance_squared_to(pc) > 1600.0 and p.distance_squared_to(pf) > 1600.0):
					continue
				var local := (p - pc).rotated(-float(pad[2]))
				var q := local.abs() - (pad[1] as Vector2)
				var sd := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)
				sd = minf(sd, p.distance_to(pf) - float(pad[4]))
				sd = minf(sd, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pc, pf)) - float(pad[5]))
				hard = maxf(hard, 1.0 - smoothstep(-1.0, 1.0, sd + wobble * 0.6))
			for plateau: Array in _plateaus:
				var sd := _polygon_distance(m.sector_polygons[int(plateau[0])], p)
				hard = maxf(hard, 1.0 - smoothstep(-float(plateau[1]) - 1.5, -float(plateau[1]) + 1.5, sd + wobble))
			# Weeds grow where nobody drives: along walls and in corners.
			var green := 0.0
			if inside > 0.0:
				var n := _noise_at(p * 1.3 + Vector2(11, 7))
				var near_wall := 1.0 - smoothstep(1.5, 6.5, clear)
				green = smoothstep(0.08, 0.42, n) * (0.25 + 0.75 * near_wall)
				green *= 1.0 - road
				green *= 1.0 - hard
			else:
				green = smoothstep(0.1, 0.5, _noise_at(p * 1.3 + Vector2(11, 7))) * 0.6
				green *= 1.0 - smoothstep(6.0, 20.0, -inside)
			# Shade: dark close to anything that stands on the ground.
			# The clearance also falls towards the edge of the yard, where
			# nothing stands: no shade there.
			var shade := 0.0
			if inside > 0.0:
				shade = (1.0 - smoothstep(0.0, 2.6, clear)) * smoothstep(0.0, 1.5, inside - clear)
			control.set_pixel(px, py, Color(road, hard, green, 1.0 - shade * 0.75))


## Paints the image the terrain shader finds sectors in: red holds the
## sector id (id * 16 + 8, or 255 outside the yard), green the distance to the
## nearest border with another sector in steps of 1/16 world unit (the edge
## of the yard is no border: nobody stands on its other side), blue how much
## scrap litters
## the ground: all of it outside the yard, and a strip along everything that
## stands in it.
func _build_sector_image(m: SimMapData) -> void:
	var ppu := CTRL_PIXELS_PER_UNIT
	var w := int(m.size.x) * ppu
	var h := int(m.size.y) * ppu
	sector_image = Image.create(w, h, false, Image.FORMAT_RGB8)
	for py in h:
		var z := -m.size.y * 0.5 + (float(py) + 0.5) / float(ppu)
		for px in w:
			var x := -m.size.x * 0.5 + (float(px) + 0.5) / float(ppu)
			var p := Vector2(x, z)
			var out := _outside(p)
			var ragged := 1.6 * _noise2_at(p * 1.4 + Vector2(5, 23))
			var litter := smoothstep(-3.0, 0.5, out + ragged)
			if out > 0.0:
				sector_image.set_pixel(px, py, Color(1.0, 0.0, litter))
				continue
			litter = maxf(litter, 1.0 - smoothstep(0.9, 4.4, m.clearance_at(p) + ragged))
			var s := m.sector_at(p)
			var d := -_border_distance(m.sector_polygons[s], p)
			sector_image.set_pixel(px, py, Color(float(s * 8 + 4) / 255.0, clampf(d * 16.0 / 255.0, 0.0, 1.0), litter))


# --- Checks -----------------------------------------------------------------------------

func _verify(m: SimMapData) -> void:
	var nav := SimNav.new()
	nav.setup(m.navmesh)
	if not nav.is_ready():
		report.append("ERROR: navigation mesh does not load")
		return
	for i in seeds.size():
		for spot: Vector2 in [spawns[i]]:
			var s := nav.snap(spot)
			if s.distance_to(spot) > 2.5:
				report.append("ERROR: spawn of sector %d is %.1f away from walkable ground" % [i, s.distance_to(spot)])
	var i := 0
	while i < m.links.size():
		var a := m.links[i]
		var b := m.links[i + 1]
		var path := nav.find_path(flags[a], flags[b])
		if path.size() < 2:
			report.append("ERROR: no path between the flags of sectors %d and %d" % [a, b])
		else:
			var length := 0.0
			var strays := 0
			for k in path.size() - 1:
				var p0 := Vector2(path[k].x, path[k].z)
				var p1 := Vector2(path[k + 1].x, path[k + 1].z)
				length += p0.distance_to(p1)
				for step in 8:
					var s := m.sector_at(p0.lerp(p1, float(step) / 8.0))
					if s != a and s != b:
						strays += 1
			if strays > 0:
				report.append("ERROR: the path between sectors %d and %d leaves them" % [a, b])
			report.append("link %d-%d: path %.0f, straight %.0f" % [a, b, length, flags[a].distance_to(flags[b])])
		i += 2
	# Sectors without a passage between them must not touch.
	for e in edges:
		if e["linked"]:
			continue
		var path := nav.find_path(flags[e["a"]], flags[e["b"]])
		for k in path.size() - 1:
			var p0 := Vector2(path[k].x, path[k].z)
			var p1 := Vector2(path[k + 1].x, path[k + 1].z)
			var crosses: Variant = Geometry2D.segment_intersects_segment(p0, p1, e["p"], e["q"])
			if crosses != null:
				report.append("ERROR: the wall between sectors %d and %d has a hole" % [e["a"], e["b"]])
				break
	nav.free_rids()


# --- Picture for checking -------------------------------------------------------------------

## Top view of the map with everything the build produced, to look at.
func debug_image(m: SimMapData, scale: int = 4) -> Image:
	var w := int(m.size.x) * scale
	var h := int(m.size.y) * scale
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var type_colors := {
		SimDefs.SECTOR_HOME: Color(0.85, 0.85, 0.85),
		SimDefs.DOCTRINE_MASSE: Color(0.95, 0.55, 0.2),
		SimDefs.DOCTRINE_MOBIL: Color(0.3, 0.7, 0.95),
		SimDefs.DOCTRINE_TECHNIK: Color(0.75, 0.45, 0.9),
		SimDefs.DOCTRINE_SICHT: Color(0.95, 0.85, 0.3),
		SimDefs.DOCTRINE_FESTUNG: Color(0.45, 0.8, 0.45),
		SimDefs.SECTOR_MARKET: Color(1.0, 0.85, 0.2),
	}
	for py in h:
		var z := -m.size.y * 0.5 + (float(py) + 0.5) / float(scale)
		for px in w:
			var x := -m.size.x * 0.5 + (float(px) + 0.5) / float(scale)
			var p := Vector2(x, z)
			var c := control.get_pixel(clampi(int((x + m.size.x * 0.5) * CTRL_PIXELS_PER_UNIT), 0, control.get_width() - 1), clampi(int((z + m.size.y * 0.5) * CTRL_PIXELS_PER_UNIT), 0, control.get_height() - 1))
			var col := Color(0.52, 0.41, 0.3)
			col = col.lerp(Color(0.33, 0.5, 0.24), c.b)
			col = col.lerp(Color(0.7, 0.62, 0.48), c.r)
			col = col.lerp(Color(0.62, 0.62, 0.6), c.g)
			col = col * c.a
			var hgt := m.height_at(x, z)
			col = col.lightened(clampf(hgt * 0.05, 0.0, 0.3))
			if _outside(p) <= 0.0:
				var s := m.sector_at(p)
				col = col.lerp(type_colors[m.sector_types[s]], 0.16)
				if m.clearance_at(p) <= 0.0:
					col = Color(0.2, 0.17, 0.15)
				elif not m.is_open(p):
					col = col.darkened(0.12)
			else:
				col = col.darkened(0.35)
			img.set_pixel(px, py, col)
	# Navigation mesh edges.
	var verts := m.navmesh.get_vertices()
	for i in m.navmesh.get_polygon_count():
		var poly := m.navmesh.get_polygon(i)
		for k in poly.size():
			var a := verts[poly[k]]
			var b := verts[poly[(k + 1) % poly.size()]]
			_line(img, m, scale, Vector2(a.x, a.z), Vector2(b.x, b.z), Color(1, 1, 1, 0.22))
	# Sector borders and passages.
	for e in edges:
		_line(img, m, scale, e["p"], e["q"], Color(0, 0, 0, 0.8))
		if e["linked"]:
			_dot(img, m, scale, e["gate"], 1.2, Color(0.2, 1.0, 0.3))
	for i in seeds.size():
		_dot(img, m, scale, flags[i], 1.6, Color(1, 0.1, 0.1))
		_dot(img, m, scale, spawns[i], 1.0, Color(0.1, 0.4, 1.0))
		# Capture area.
		for k in 48:
			var a := flags[i] + Vector2.from_angle(TAU * float(k) / 48.0) * SimDefs.CAPTURE_RADIUS
			var b := flags[i] + Vector2.from_angle(TAU * float(k + 1) / 48.0) * SimDefs.CAPTURE_RADIUS
			_line(img, m, scale, a, b, Color(1, 0.2, 0.2, 0.7))
	return img


static func _line(img: Image, m: SimMapData, scale: int, a: Vector2, b: Vector2, col: Color) -> void:
	var steps := int(a.distance_to(b) * float(scale) * 1.5) + 1
	for i in steps + 1:
		var p := a.lerp(b, float(i) / float(steps))
		var px := int((p.x + m.size.x * 0.5) * float(scale))
		var py := int((p.y + m.size.y * 0.5) * float(scale))
		if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
			img.set_pixel(px, py, img.get_pixel(px, py).lerp(Color(col.r, col.g, col.b), col.a))


static func _dot(img: Image, m: SimMapData, scale: int, c: Vector2, r: float, col: Color) -> void:
	var cx := int((c.x + m.size.x * 0.5) * float(scale))
	var cy := int((c.y + m.size.y * 0.5) * float(scale))
	var pr := int(r * float(scale))
	for dy in range(-pr, pr + 1):
		for dx in range(-pr, pr + 1):
			if dx * dx + dy * dy <= pr * pr:
				var px := cx + dx
				var py := cy + dy
				if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
					img.set_pixel(px, py, col)
