class_name Skirmish
extends RefCounted
## Fights as they come about in a match, which a duel on open ground leaves
## out (see Duel): one side holds its place and shoots while the other comes
## from afar, by a plain order to walk there, one pair after the other, or
## around walls; the side that holds backs away or picks its targets
## together. The rule tests and tools/skirmishes.gd use it.
##
## `rams` is the side that has to get close, `holds` the one it meets.

## What can happen. The last one is on the map of the game.
const SCENES: Array[StringName] = [
	&"open", &"far", &"walk", &"order", &"trickle", &"backing", &"focus", &"holding", &"walls",
]
const PLACE := Vector2(24.0, 14.0)
const FAR := 60.0
const LONGEST := 90.0
## Steps between two orders of the side that is played by hand.
const HAND_TICKS := 5
## Seconds between two batches that arrive one after the other.
const TRICKLE := 3.0

var _flat: SimMapData
var _yard: SimMapData
var _navs: Array[SimNav] = []


func _init() -> void:
	_flat = TestMaps.line()
	_yard = TestMaps.duel()
	for m: SimMapData in [_flat, _yard]:
		var nav := SimNav.new()
		nav.setup(m.navmesh)
		_navs.append(nav)


func finish() -> void:
	for nav in _navs:
		nav.free_rids()
	_navs.clear()


## One fight. `rams` and `holds` list the kinds of each side, one entry for
## each build cycle spent. Returns what is left of each side in build cycles
## and the seconds it took.
func fight(scene: StringName, rams: Array[int], holds: Array[int], world_seed: int) -> PackedFloat32Array:
	var walls := scene == &"walls"
	var w := SimWorld.new()
	w.setup(_yard if walls else _flat, _navs[1 if walls else 0], world_seed)
	for b in w.bodies:
		b.hp = 0.0
	w.bodies.clear()
	w._by_id.clear()
	for g in w.gangs:
		g.build_progress = -10000.0
	# Which gang plays which side changes with the seed.
	var ram_gang := world_seed % 2
	var hold_gang := 1 - ram_gang
	var gap := 30.0 if scene == &"open" else FAR
	var from := PLACE + Vector2(-gap * 0.5, 0.0)
	var at := PLACE + Vector2(gap * 0.5, 0.0)
	if walls:
		# From one flag of the yard to the next.
		var ways: Array[Vector2i] = _ways()
		var way := ways[(world_seed / 2) % ways.size()]
		from = _yard.sector_flags[way.x]
		at = _yard.sector_flags[way.y]
	var ahead := (at - from).normalized()
	var ram_groups := _line_up(w, ram_gang, rams, from, ahead)
	var hold_ids := PackedInt32Array()
	for ids in _line_up(w, hold_gang, holds, at, -ahead):
		hold_ids.append_array(ids)
	var ram_ids := PackedInt32Array()
	for ids in ram_groups:
		ram_ids.append_array(ids)

	match scene:
		&"open":
			w.cmd_move(ram_gang, ram_ids, at, true)
			w.cmd_move(hold_gang, hold_ids, from, true)
		&"walk":
			w.cmd_move(ram_gang, ram_ids, at, false)
		&"holding":
			# The other way round: those who have to get close wait.
			w.cmd_move(hold_gang, hold_ids, from, true)
		&"trickle", &"order":
			pass
		_:
			w.cmd_move(ram_gang, ram_ids, at, true)

	var out := PackedFloat32Array([0.0, 0.0, 0.0])
	var sent := 0
	var aim := 0
	while w.time < LONGEST:
		if scene == &"trickle" and sent < ram_groups.size() and w.time >= float(sent) * TRICKLE:
			w.cmd_move(ram_gang, ram_groups[sent], at, true)
			sent += 1
		if w.tick % HAND_TICKS == 0:
			match scene:
				&"order":
					# A click on the nearest one, and the next when it is out.
					var t := w.body(aim)
					if t == null or t.dead:
						aim = _nearest_to(w, hold_gang, _middle(w, ram_gang))
						if aim != 0:
							w.cmd_attack(ram_gang, ram_ids, aim)
				&"backing":
					_back_away(w, hold_gang, hold_ids, ram_gang)
				&"focus":
					var victim := _nearest_to(w, ram_gang, _middle(w, hold_gang))
					var v := w.body(victim)
					if v != null and victim != aim and v.pos.distance_to(_middle(w, hold_gang)) < 14.0:
						aim = victim
						w.cmd_attack(hold_gang, hold_ids, victim)
		w.step()
		out[0] = 0.0
		out[1] = 0.0
		for b in w.bodies:
			if b.hp > 0.0:
				var part := b.hp / b.def.hp / float(b.def.batch)
				if b.gang == ram_gang:
					out[0] += part
				else:
					out[1] += part
		if out[0] <= 0.0 or out[1] <= 0.0:
			break
	out[2] = w.time
	return out


## Sums over several fights: what is left of each side in build cycles, the
## seconds, and the fights the ramming side has won.
func series(scene: StringName, rams: Array[int], holds: Array[int], fights: int) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for i in fights:
		var r := fight(scene, rams, holds, i + 1)
		out[0] += r[0]
		out[1] += r[1]
		out[2] += r[2]
		if r[0] > r[1]:
			out[3] += 1.0
	return out


## `count` build cycles of one kind.
static func of(kind: int, count: int) -> Array[int]:
	var out: Array[int] = []
	for i in count:
		out.append(kind)
	return out


## Puts a side in its place, in rows across the way it looks. Returns the
## troops of each build cycle.
func _line_up(w: SimWorld, gang: int, kinds: Array[int], at: Vector2, ahead: Vector2) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	var many := 0
	for k in kinds:
		many += SimDefs.unit(k).batch
	var spots := w._formation(at, many, 3.6, ahead.angle())
	var i := 0
	for k in kinds:
		var ids := PackedInt32Array()
		for j in SimDefs.unit(k).batch:
			var b := w._spawn(w.gangs[gang], k, w.gangs[gang].home_sector, 0, 1)
			b.pos = w._on_ground(spots[i])
			b.prev_pos = b.pos
			b.anchor = b.pos
			b.facing = ahead.angle()
			ids.append(b.id)
			i += 1
		out.append(ids)
	return out


## Sectors next to each other in the yard, away from the headquarters.
func _ways() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in _yard.sector_flags.size():
		if _yard.sector_home_of[i] >= 0:
			continue
		for n in _yard.sector_neighbors[i]:
			if _yard.sector_home_of[n] < 0:
				out.append(Vector2i(i, n))
	return out


func _middle(w: SimWorld, gang: int) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for b in w.bodies:
		if b.gang == gang and not b.dead:
			sum += b.pos
			n += 1
	return sum / float(maxi(n, 1))


func _nearest_to(w: SimWorld, gang: int, p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for b in w.bodies:
		if b.gang == gang and not b.dead and b.pos.distance_squared_to(p) < best_d:
			best_d = b.pos.distance_squared_to(p)
			best = b.id
	return best


## Whoever comes closer than a few metres is given ground: the whole side
## walks away from it, shooting as it goes, and stands again when it can.
func _back_away(w: SimWorld, gang: int, ids: PackedInt32Array, from_gang: int) -> void:
	var mine := _middle(w, gang)
	var near := w.body(_nearest_to(w, from_gang, mine))
	if near == null:
		return
	var close := INF
	var walking := false
	for b in w.bodies:
		if b.gang == gang and not b.dead:
			close = minf(close, w.hull_distance(b, near))
			walking = walking or b.order == SimWorld.ORDER_MOVE
	if close < 6.0:
		var away := (mine - near.pos).normalized()
		w.cmd_move(gang, ids, mine + away * 12.0, false)
	elif walking and close > 9.0:
		w.cmd_stop(gang, ids)
