class_name SupplyLines
extends MeshInstance3D
## The chains that supply the sectors, as arrows sprayed on the ground. They
## run from the headquarters outward along the ways troops take: from every
## sector that is supplied to the ones it passes the supply on to. Where a
## chain is broken the way that is missing blinks.
##
## All of it is one mesh with a strip for every link of the map; what each
## link shows is told to the shader when an owner changes.

const WIDTH := 0.62
## A point of a strip every so many metres.
const STEP := 1.0
## Free ground around a flag.
const CLEAR := 7.2
## The shader has room for so many links.
const MOST := 32

enum { NOTHING, FORTH, BACK, BROKEN }

var world: SimWorld

var _links := PackedVector4Array()
var _shown := PackedInt32Array()


func setup(map: SimMapData, nav: SimNav, p_world: SimWorld) -> void:
	world = p_world
	_links.resize(MOST)
	mesh = _build(map, nav)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/supply_line.gdshader")
	# Over the litter, under shadows and rings.
	mat.render_priority = -5
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(_delta: float) -> void:
	var now := PackedInt32Array()
	for s in world.sectors:
		now.append(s.owner * 2 + int(s.supplied))
	if now == _shown:
		return
	_shown = now
	_links.fill(Vector4.ZERO)
	for g in world.gangs:
		if g.alive:
			_follow(g)
	(material_override as ShaderMaterial).set_shader_parameter(&"links", _links)


## Finds the links that supply a gang, and those it misses.
func _follow(g: SimGang) -> void:
	var c := Palette.paint(g.id)
	# How far each sector is from the headquarters, over own ground and those
	# of friends, and over any ground.
	var own := _distances(g, true)
	var any := _distances(g, false)
	for s in world.sectors:
		if s.owner != g.id or s.id == g.home_sector:
			continue
		var steps := own if s.supplied else any
		var next := -1
		for n in s.neighbors:
			if steps[n] >= 0 and (next < 0 or steps[n] < steps[next]):
				next = n
		if next < 0:
			continue
		var i := world.map.link_index(s.id, next)
		if i < 0 or i >= MOST:
			continue
		var what := BROKEN
		if s.supplied:
			what = BACK if world.map.links[i * 2] == s.id else FORTH
		_links[i] = Vector4(c.r, c.g, c.b, float(what))


func _distances(g: SimGang, friendly: bool) -> PackedInt32Array:
	var steps := PackedInt32Array()
	steps.resize(world.sectors.size())
	steps.fill(-1)
	steps[g.home_sector] = 0
	var queue: Array[int] = [g.home_sector]
	while not queue.is_empty():
		var at: int = queue.pop_front()
		for n in world.sectors[at].neighbors:
			if steps[n] < 0 and (not friendly or world.friends(world.sectors[n].owner, g.id)):
				steps[n] = steps[at] + 1
				queue.append(n)
	return steps


# --- The strips --------------------------------------------------------------------------

func _build(map: SimMapData, nav: SimNav) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var more := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in mini(map.links.size() / 2, MOST):
		var a := map.sector_flags[map.links[i * 2]]
		var b := map.sector_flags[map.links[i * 2 + 1]]
		var line := way(nav, a, map.link_gates[i], b)
		var long := float(line.size() - 1) * STEP
		for k in line.size():
			var ahead := (line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]).normalized()
			for side: float in [-1.0, 1.0]:
				var p := line[k] + ahead.orthogonal() * WIDTH * side
				verts.append(Vector3(p.x, map.height_at(p.x, p.y) + 0.06, p.y))
				uvs.append(Vector2(float(k) * STEP, side))
				more.append(Vector2(float(i), long))
			if k > 0:
				var n := verts.size() - 4
				for o: int in [n, n + 1, n + 2, n + 2, n + 1, n + 3]:
					indices.append(o)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = more
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## The way from one flag through a gate to the next, in even steps and
## without sharp corners. It keeps clear of the flags themselves.
static func way(nav: SimNav, a: Vector2, gate: Vector2, b: Vector2) -> PackedVector2Array:
	var corners := PackedVector2Array([a])
	for leg: Array in [[a, gate], [gate, b]]:
		var found := nav.find_path(leg[0], leg[1])
		for p in found:
			corners.append(Vector2(p.x, p.z))
		corners.append(leg[1])
	var even := PackedVector2Array()
	var left := 0.0
	for i in range(1, corners.size()):
		var from := corners[i - 1]
		var long := from.distance_to(corners[i])
		while left < long:
			even.append(from.lerp(corners[i], left / long))
			left += STEP
		left -= long
	const ROUND := 5
	var out := PackedVector2Array()
	for i in even.size():
		var r := mini(ROUND, mini(i, even.size() - 1 - i))
		var sum := Vector2.ZERO
		for k in range(i - r, i + r + 1):
			sum += even[k]
		var p := sum / float(r * 2 + 1)
		if p.distance_to(a) > CLEAR and p.distance_to(b) > CLEAR:
			out.append(p)
	return out
