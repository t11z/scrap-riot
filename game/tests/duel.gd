class_name Duel
extends RefCounted
## Fights between two kinds of troops at equal cost, on open ground. Both
## sides march at each other and nobody gives orders after that. The rule
## tests and tools/duels.gd use it.

const PLACE := Vector2(24.0, 0.0)
## Seconds after which a fight is broken off.
const LONGEST := 120.0

var _map: SimMapData
var _nav: SimNav


func _init() -> void:
	_map = TestMaps.line()
	_nav = SimNav.new()
	_nav.setup(_map.navmesh)


func finish() -> void:
	_nav.free_rids()


## One fight: the kinds of both sides, the build cycles each side has spent,
## and the metres between them at the start. Returns what is left of each
## side (0 to 1) and how long it took.
func fight(left: int, right: int, cost: int, world_seed: int, gap: float = 30.0) -> PackedFloat32Array:
	var w := SimWorld.new()
	w.setup(_map, _nav, world_seed)
	for b in w.bodies:
		b.hp = 0.0
	w.bodies.clear()
	w._by_id.clear()
	for g in w.gangs:
		# Nobody gets anything new during the fight.
		g.build_progress = -10000.0
	var full := PackedFloat32Array([0.0, 0.0])
	for side in 2:
		var kind := left if side == 0 else right
		var d := SimDefs.unit(kind)
		var many := cost * d.batch
		var rows := ceili(sqrt(float(many) * 1.6))
		var ids := PackedInt32Array()
		var way := -1.0 if side == 0 else 1.0
		for i in many:
			var b := w._spawn(w.gangs[side], kind, w.gangs[side].home_sector, i, many)
			var row := i % rows
			var deep := i / rows
			b.pos = PLACE + Vector2(way * (gap * 0.5 + float(deep) * (d.radius * 2.0 + 0.8)), (float(row) - float(mini(rows, many) - 1) * 0.5) * (d.radius * 2.0 + 0.8))
			b.prev_pos = b.pos
			b.anchor = b.pos
			b.facing = 0.0 if side == 0 else PI
			ids.append(b.id)
			full[side] += d.hp
		w.cmd_move(side, ids, PLACE + Vector2(-way * gap * 0.5, 0.0), true)
	var out := PackedFloat32Array([0.0, 0.0, 0.0])
	while w.time < LONGEST:
		w.step()
		out[0] = 0.0
		out[1] = 0.0
		for b in w.bodies:
			if b.hp > 0.0:
				out[b.gang] += b.hp / full[b.gang]
		if out[0] <= 0.0 or out[1] <= 0.0:
			break
	out[2] = w.time
	return out


## Several fights of the same two kinds, half of them with the sides
## swapped. Returns the fights the first kind wins, what is left of it and
## of the second kind (sums over the fights each has won), and the seconds
## of all fights together.
func series(a: int, b: int, cost: int, fights: int, gap: float = 30.0) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for i in fights:
		var swapped := i % 2 == 1
		var r := fight(b if swapped else a, a if swapped else b, cost, i + 1, gap)
		var of_a := r[1] if swapped else r[0]
		var of_b := r[0] if swapped else r[1]
		if of_a > of_b:
			out[0] += 1.0
		out[1] += of_a
		out[2] += of_b
		out[3] += r[2]
	return out
