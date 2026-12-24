class_name Wheel
extends RefCounted
## Fights between the armies of two doctrines at equal cost, on the map of
## the game and in fog. The counter wheel of the design doc says who has to
## come out ahead; tools/wheel.gd prints what does, and a test watches it.
##
## One side stands at a flag, the other comes from the flag next to it, or
## both set out at once. A fortress cannot set out: it always holds, with its
## towers around the flag and its wall in the passage the others come through.

const SCENES: Array[StringName] = [&"attack", &"defend", &"meet"]
const LONGEST := 100.0
## Steps between two orders of the hand that leads each side.
const HAND_TICKS := 5
## A drone stays this far ahead of its troops, and this far from the others.
const DRONE_AHEAD := 14.0
const DRONE_CLEAR := 24.0

var _yard: SimMapData
var _nav: SimNav


func _init() -> void:
	_yard = TestMaps.duel()
	_nav = SimNav.new()
	_nav.setup(_yard.navmesh)


func finish() -> void:
	_nav.free_rids()


## What a doctrine brings for so many build cycles at a level (1 or 2), with
## a part of it Rabauken, which everybody has. Whatever cannot be had yet is
## Rabauken, too.
static func army(doctrine: int, cost: int, level: int = 2, base: float = 0.0) -> Array[int]:
	# The kind that does the fighting, the one that goes with it, and how many
	# cycles there are to one of those. Of a drone or a wall one is enough.
	var main: int = [SimDefs.UNIT_BLECHKARREN, SimDefs.UNIT_BUGGY, SimDefs.UNIT_MAGNETKRAN, SimDefs.UNIT_KATAPULT, SimDefs.UNIT_TOASTERTURM][doctrine]
	var side: int = [SimDefs.UNIT_DOSENWERFER, SimDefs.UNIT_ROLLBRETT, SimDefs.UNIT_STOERSENDER, SimDefs.UNIT_DROHNE, SimDefs.UNIT_REIFENWALL][doctrine]
	var every: int = [2, 3, 3, 1000, 1000][doctrine]
	var out: Array[int] = []
	for i in roundi(float(cost) * base):
		out.append(SimDefs.UNIT_RABAUKEN)
	var left := cost - out.size()
	var spent := 0
	while left > 0:
		var kind := main
		if SimDefs.unit(side).level <= level and spent % every == mini(every - 1, 1):
			kind = side
		if SimDefs.unit(kind).level > level or SimDefs.unit(kind).cycles > left:
			kind = SimDefs.UNIT_RABAUKEN
			if SimDefs.unit(side).level <= level and SimDefs.unit(side).damage > 0.0 and SimDefs.unit(main).level > level:
				kind = side
		out.append(kind)
		spent += SimDefs.unit(kind).cycles
		left -= SimDefs.unit(kind).cycles
	return out


## One fight. `a` attacks in the scene of that name and holds in `defend`.
## Returns what is left of each side in build cycles, and the seconds.
func fight(scene: StringName, a: Array[int], b: Array[int], world_seed: int, doctrines: Vector2i = Vector2i(-1, -1)) -> PackedFloat32Array:
	var w := SimWorld.new()
	w.fog = true
	w.setup(_yard, _nav, world_seed)
	for o in w.bodies:
		o.dead = true
	w._remove_dead()
	for g in w.gangs:
		g.build_progress = -10000.0
	var side_a := world_seed % 2
	var ways := _ways()
	var way := ways[(world_seed / 2) % ways.size()]
	var flags: Array[Vector2] = [_yard.sector_flags[way.x], _yard.sector_flags[way.y]]
	var gate := _yard.link_index(way.x, way.y)
	var ids: Array[PackedInt32Array] = [_line_up(w, side_a, a, flags[0], flags[1], gate), _line_up(w, 1 - side_a, b, flags[1], flags[0], gate)]
	var gang := [side_a, 1 - side_a]
	var moves := [scene != &"defend", scene != &"attack"]
	for k in 2:
		if moves[k]:
			w.cmd_move(gang[k], ids[k], flags[1 - k], true)
	var out := PackedFloat32Array([0.0, 0.0, 0.0])
	while w.time < LONGEST:
		if w.tick % HAND_TICKS == 0:
			for k in 2:
				# What a doctrine does for all of its gang, such as better eyes.
				if doctrines[k] >= 0:
					w.gangs[gang[k]].levels[doctrines[k]] = 1
				_steer_drones(w, gang[k], flags[1 - k])
		w.step()
		out[0] = 0.0
		out[1] = 0.0
		var fighters := [0, 0]
		for o in w.bodies:
			var k := 0 if o.gang == side_a else 1
			out[k] += maxf(o.hp, 0.0) / o.def.hp * float(o.def.cycles) / float(o.def.batch)
			if o.def.damage > 0.0:
				fighters[k] += 1
		if fighters[0] == 0 or fighters[1] == 0:
			break
	out[2] = w.time
	return out


## Several fights of the same kind: the mean of what `a` keeps more than `b`,
## as a part of what each side has spent; the part of the fights it wins; and
## the mean number of seconds.
func series(scene: StringName, a: Array[int], b: Array[int], cost: int, fights: int, doctrines: Vector2i = Vector2i(-1, -1)) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, 0.0, 0.0])
	for i in fights:
		var r := fight(scene, a, b, i + 1, doctrines)
		out[0] += (r[0] - r[1]) / float(cost) / float(fights)
		out[1] += (1.0 if r[0] > r[1] else 0.0) / float(fights)
		out[2] += r[2] / float(fights)
	return out


func _line_up(w: SimWorld, gang: int, kinds: Array[int], at: Vector2, foe: Vector2, gate: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var g := w.gangs[gang]
	var ahead := (_yard.link_gates[gate] - at).normalized()
	var many := 0
	for k in kinds:
		if not SimDefs.unit(k).structure:
			many += SimDefs.unit(k).batch
	var spots := w._formation(at, maxi(many, 1), 3.8, ahead.angle())
	# Whoever shoots far stands behind the others.
	spots.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.dot(ahead) > q.dot(ahead))
	var row := kinds.duplicate()
	row.sort_custom(func(x: int, y: int) -> bool: return SimDefs.unit(x).weapon_range < SimDefs.unit(y).weapon_range)
	var i := 0
	for k: int in row:
		var d := SimDefs.unit(k)
		for j in d.batch:
			var b := w._spawn(g, k, g.home_sector, 0, 1)
			if d.wall:
				b.gate = gate
				b.pos = _yard.link_gates[gate]
				b.half = _yard.link_widths[gate] * 0.5
				b.facing = SimSites.through(w, gate)
			elif d.structure:
				b.pos = _tower_place(w, at, ahead)
			else:
				b.pos = w._on_ground(spots[i])
				i += 1
				out.append(b.id)
				b.facing = ahead.angle()
			b.prev_pos = b.pos
			b.anchor = b.pos
	return out


## The free place for a tower that is closest to the way in.
func _tower_place(w: SimWorld, flag: Vector2, ahead: Vector2) -> Vector2:
	var best := flag + ahead * 9.0
	var best_d := INF
	for ring: float in [7.0, 10.0, 13.0, 16.0]:
		for i in 16:
			var p := flag + Vector2.from_angle(ahead.angle() + TAU * float(i) / 16.0) * ring
			if not _yard.is_open(p):
				continue
			var free := true
			for o in w.bodies:
				if o.def.structure and not o.def.wall and o.pos.distance_to(p) < 2.0 * 1.6 + SimDefs.SITE_GAP:
					free = false
					break
			var d := p.distance_to(flag + ahead * 9.0)
			if free and d < best_d:
				best_d = d
				best = p
	return best


## Drones look ahead of their troops, but keep clear of what could hit them.
func _steer_drones(w: SimWorld, gang: int, goal: Vector2) -> void:
	var drones: Array[SimBody] = []
	var middle := Vector2.ZERO
	var n := 0
	for b in w.bodies:
		if b.gang != gang:
			continue
		if b.def.flies:
			drones.append(b)
		elif not b.def.structure:
			middle += b.pos
			n += 1
	if drones.is_empty() or n == 0:
		return
	middle /= float(n)
	var to := goal - middle
	var at := middle + to.normalized() * minf(to.length(), DRONE_AHEAD)
	var near: SimBody = null
	for b in w.bodies:
		if b.gang != gang and w.sees_body(gang, b) and not b.def.wall and (near == null or b.pos.distance_squared_to(at) < near.pos.distance_squared_to(at)):
			near = b
	if near != null and near.pos.distance_to(at) < DRONE_CLEAR:
		at = near.pos + (middle - near.pos).normalized() * DRONE_CLEAR
	for d in drones:
		if d.pos.distance_to(at) > 2.0:
			w.cmd_move(gang, PackedInt32Array([d.id]), at)


## Pairs of sectors next to each other, away from the headquarters.
func _ways() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in _yard.sector_flags.size():
		for n in _yard.sector_neighbors[i]:
			if _yard.sector_home_of[i] < 0 and _yard.sector_home_of[n] < 0:
				out.append(Vector2i(i, n))
	return out
