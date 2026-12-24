class_name SimMapData
extends Resource
## Static description of one map: terrain, sectors and the baked navigation
## mesh. Built by the map tool from a map definition and saved as a resource,
## so the game only loads it. The simulation and the view both read from it.
##
## The simulation is flat: bodies move on the x/z plane and the navigation
## mesh lies at height zero. Heights only matter to the view.

## Bodies keep this distance from walls. The navigation mesh is baked with it.
const AGENT_RADIUS := 1.5
## Edge length of one clearance cell.
const CLEAR_CELL := 1.0
## Clearance is stored in steps of 1/8 world unit.
const CLEAR_SCALE := 8.0
## The view tells no more sectors apart than this: their numbers share one
## byte with "outside" in the picture of the sectors (see the map tool).
const MOST_SECTORS := 32

@export var map_name: StringName = &""
## World extents on x and z, including the scenery around the playable area.
## The map is centred on the origin.
@export var size: Vector2 = Vector2(240, 160)
## Half extents of the playable area on x and z.
@export var play_half: Vector2 = Vector2(120, 80)
## Edge of the playable area if that is no rectangle: a convex outline that
## fits into `play_half`. Empty for a rectangle.
@export var outline: PackedVector2Array = PackedVector2Array()

## Edge length of one heightfield cell.
@export var cell: float = 2.0
## Number of heightfield vertices on x and z.
@export var grid: Vector2i = Vector2i(121, 81)
## Row-major heights, one per heightfield vertex.
@export var heights: PackedFloat32Array = PackedFloat32Array()

## Row-major distance to the nearest wall per clearance cell, in steps of
## 1 / CLEAR_SCALE, capped at 255. Zero inside walls and outside the
## playable area.
@export var clear_grid: Vector2i = Vector2i.ZERO
@export var clearance: PackedByteArray = PackedByteArray()

@export var gang_count: int = 2

## Sector type per sector: a doctrine id, or SimDefs.SECTOR_HOME.
@export var sector_types: PackedInt32Array = PackedInt32Array()
## Voronoi seed per sector. A point belongs to the sector with the nearest seed.
@export var sector_seeds: PackedVector2Array = PackedVector2Array()
@export var sector_flags: PackedVector2Array = PackedVector2Array()
## Where new troops appear in a sector.
@export var sector_spawns: PackedVector2Array = PackedVector2Array()
## Special building per sector as (x, z, rotation in radians).
@export var sector_buildings: PackedVector3Array = PackedVector3Array()
## Gang index whose headquarters stands in the sector, or -1.
@export var sector_home_of: PackedInt32Array = PackedInt32Array()
## Sectors that count as neighbours for supply: those joined by a passage.
@export var sector_neighbors: Array[PackedInt32Array] = []
## Outline of each sector, for drawing borders.
@export var sector_polygons: Array[PackedVector2Array] = []
## Where a turn of the map around its centre puts each sector: half a turn
## for two and four gangs, a third of one for three. The map looks the same
## after it, only the gangs have changed places.
@export var sector_mirror: PackedInt32Array = PackedInt32Array()

## Pairs of sector ids that are joined by a passage: [a0, b0, a1, b1, ...].
@export var links: PackedInt32Array = PackedInt32Array()
## Middle of the passage of each link, in the order of `links`.
@export var link_gates: PackedVector2Array = PackedVector2Array()
## Width of the passage of each link.
@export var link_widths: PackedFloat32Array = PackedFloat32Array()

## Areas nobody can walk on, already cut out of the navigation mesh. Each
## entry is a Dictionary with `shape` (&"circle", &"capsule" or &"box"),
## `kind` (what stands there) and the shape's own values: `c` and `r` for a
## circle, `a`, `b` and `r` for a capsule, `c`, `half` and `rot` for a box.
@export var blockers: Array[Dictionary] = []

## Static scenery. Each entry: {kind: StringName, pos: Vector2, rot: float,
## scale: float, tint: int}.
@export var props: Array[Dictionary] = []

@export var navmesh: NavigationMesh = null

## The sides of `outline`: normal pointing out, and distance from the centre.
var _sides := PackedVector3Array()


func sector_count() -> int:
	return sector_types.size()


## How far a point lies outside the playable area; negative inside.
func outside(p: Vector2) -> float:
	if outline.is_empty():
		return maxf(absf(p.x) - play_half.x, absf(p.y) - play_half.y)
	if _sides.is_empty():
		_sides = sides_of(outline)
	var best := -INF
	for s in _sides:
		best = maxf(best, p.x * s.x + p.y * s.y - s.z)
	return best


## The point itself, or the nearest one that is at least `inset` inside the
## playable area.
func hold_in(p: Vector2, inset: float = 0.0) -> Vector2:
	if outline.is_empty():
		var half := play_half - Vector2(inset, inset)
		return p.clamp(-half, half)
	if outside(p) <= -inset:
		return p
	var best := p
	var best_d := INF
	for i in outline.size():
		var s := _sides[i]
		var out := Vector2(s.x, s.y)
		# The side moved in, as long as its two neighbours leave it.
		var at := p - out * (p.dot(out) - s.z + inset)
		for k: int in [i - 1, i + 1]:
			var n := _sides[posmod(k, outline.size())]
			var along := out.orthogonal() * (1.0 if out.orthogonal().dot(Vector2(n.x, n.y)) > 0.0 else -1.0)
			var over := at.x * n.x + at.y * n.y - n.z + inset
			if over > 0.0:
				at -= along * (over / along.dot(Vector2(n.x, n.y)))
		var d := at.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = at
	return best


## Radius of the circle that comes closest to `outline`, or zero for a
## rectangle.
func round_edge() -> float:
	var sum := 0.0
	for p in outline:
		sum += p.length()
	return sum / maxf(float(outline.size()), 1.0)


## The sides of a convex polygon as (normal pointing out, distance from the
## centre of the map). Side `i` runs from corner `i` to the next one.
static func sides_of(poly: PackedVector2Array) -> PackedVector3Array:
	var turning := 0.0
	for i in poly.size():
		turning += poly[i].cross(poly[(i + 1) % poly.size()])
	var out := PackedVector3Array()
	for i in poly.size():
		var edge := (poly[(i + 1) % poly.size()] - poly[i]).normalized()
		var normal := Vector2(edge.y, -edge.x) if turning > 0.0 else Vector2(-edge.y, edge.x)
		out.append(Vector3(normal.x, normal.y, normal.dot(poly[i])))
	return out


## Sector that contains the point, by nearest seed.
func sector_at(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in sector_seeds.size():
		var d := p.distance_squared_to(sector_seeds[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## Index into `links` of the passage between two sectors, or -1.
func link_index(a: int, b: int) -> int:
	var i := 0
	while i < links.size():
		if (links[i] == a and links[i + 1] == b) or (links[i] == b and links[i + 1] == a):
			return i >> 1
		i += 2
	return -1


## Terrain height at a world position. Matches the triangles the view draws:
## every cell is split along the diagonal from its low corner to its high one.
func height_at(x: float, z: float) -> float:
	if heights.is_empty():
		return 0.0
	var fx := clampf((x + size.x * 0.5) / cell, 0.0, float(grid.x - 1) - 0.0001)
	var fz := clampf((z + size.y * 0.5) / cell, 0.0, float(grid.y - 1) - 0.0001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i00 := iz * grid.x + ix
	var h00 := heights[i00]
	var h11 := heights[i00 + grid.x + 1]
	if tx >= tz:
		var h10 := heights[i00 + 1]
		return h00 + (h10 - h00) * tx + (h11 - h10) * tz
	var h01 := heights[i00 + grid.x]
	return h00 + (h11 - h01) * tx + (h01 - h00) * tz


## Distance from the point to the nearest wall or to the edge of the
## playable area, as stored in the clearance grid. Coarse, but cheap.
func clearance_at(p: Vector2) -> float:
	if clearance.is_empty():
		return 255.0 / CLEAR_SCALE
	var cx := int((p.x + size.x * 0.5) / CLEAR_CELL)
	var cz := int((p.y + size.y * 0.5) / CLEAR_CELL)
	if cx < 0 or cz < 0 or cx >= clear_grid.x or cz >= clear_grid.y:
		return 0.0
	return float(clearance[cz * clear_grid.x + cx]) / CLEAR_SCALE


## True when a body can stand on the point without a closer look: the whole
## clearance cell around it is far enough from every wall.
func is_open(p: Vector2) -> bool:
	if clearance.is_empty():
		return outside(p) <= 0.0
	var cx := int((p.x + size.x * 0.5) / CLEAR_CELL)
	var cz := int((p.y + size.y * 0.5) / CLEAR_CELL)
	if cx < 0 or cz < 0 or cx >= clear_grid.x or cz >= clear_grid.y:
		return false
	# Cell centre clear by the agent radius plus half a cell diagonal.
	return clearance[cz * clear_grid.x + cx] >= 18


## True when the point lies inside a blocker.
func is_blocked(p: Vector2) -> bool:
	for b in blockers:
		if blocker_distance(b, p) < 0.0:
			return true
	return false


## Signed distance from a point to the edge of a blocker, negative inside.
static func blocker_distance(b: Dictionary, p: Vector2) -> float:
	match b["shape"]:
		&"circle":
			return p.distance_to(b["c"]) - float(b["r"])
		&"capsule":
			var a: Vector2 = b["a"]
			var ab: Vector2 = b["b"] - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			return p.distance_to(a + ab * t) - float(b["r"])
		&"box":
			var local := (p - (b["c"] as Vector2)).rotated(-float(b["rot"]))
			var half: Vector2 = b["half"]
			var q := local.abs() - half
			return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)
	return INF
