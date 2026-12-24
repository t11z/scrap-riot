class_name GangAi
extends RefCounted
## A gang the computer plays. Every level (see AiLevels) is a class of its
## own on top of this one and has its own way to play.
##
## No level cheats. All give the same orders as a person at the screen, know
## only what a person could see there, get the same troops at the same pace,
## and give no more orders than quick hands could.
##
## The seed of the match gives an opponent its mood: two matches with
## different seeds go differently, the same seed plays the same again.

## Says something to whoever it plays against: the last part of the key of a
## text of its level (see AiLevels.text).
signal spoke(kind: String)

const NOBODY: Array[SimBody] = []
## So many seconds it keeps in mind where it saw a troop last. Buildings stay
## where they are, so it knows of those until it sees that they are gone.
const REMEMBERS := 18.0
## Drones look this far ahead of the troops, and keep this far away from
## whoever could hit them.
const DRONE_AHEAD := 14.0
const DRONE_CLEAR := 24.0
## Metres by which a jammer goes ahead of the middle of its group, and how
## far off its place it may be.
const COVER_AHEAD := 5.0
const COVER_SLACK := 7.0
## It says no more often than this in a match that it changes a doctrine.
const SAYS_SWITCH := 2
## Whoever dropped out has so many seconds to come back before somebody else
## fills his free slot.
const HIS_CHOICE := 45.0
## In a siege it bides its time. With so many seconds left it goes for a flag
## next door, whatever that costs: a life is worth more than some troops.
const LAST_CALL := 42.0
## With more than two sides some other sector is always nearer than a
## headquarters, and nobody would ever lose a life. So from this time on they
## go for those too (see _storm).
const STORMS_FROM := 270.0
## Until this time whoever has fewer lives than the others is left alone:
## nobody should have to look on for half of a match.
const MERCY_UNTIL := 600.0
## How much more the headquarters of the leader draws them in.
const LEADER_DRAWS := 1.6

var gang: int = 1
## Orders given so far, to compare with what a person gives.
var orders: int = 0
## The only doctrine it may play, or -1 for all: for series that compare them.
var only: int = -1
## It only fills in for a person whose line has gone dead and who may be back
## any moment: slots, plans and buildings stay as he left them.
var stands_in: bool = false
## It lives with a changed slot for so many seconds before it thinks again.
var settles: float = 80.0
## With a slot that is of no use, because the buildings for it are lost, it
## only puts up for so long.
var bears: float = 10.0

## Body id -> what the troop was last sent to do.
var _task: Dictionary = {}
## Its own chance, apart from the one of the rules.
var _rng := RandomNumberGenerator.new()
## It thinks once in this many steps, and never reacts faster than that.
var _every: int = 10
var _phase: int = 0
## How far away each sector feels to it, around 1: decides where it goes
## first when two are about as good.
var _taste: PackedFloat32Array = PackedFloat32Array()
## Where it last tried to break out of a siege.
var _exit: int = -1
## Body id -> Memory of a hostile troop or building it has seen.
var _memory: Dictionary = {}
## How much it likes each doctrine, around 0, whatever the others do.
var _fancy: PackedFloat32Array = PackedFloat32Array()
var _settled_until: float = -1.0
var _switches: int = 0
## Slot -> since when it has been of no use.
var _idle_since: PackedFloat32Array = PackedFloat32Array()
## Whose every sector was when it last looked at the supply lines.
var _owners: PackedInt32Array = PackedInt32Array()
## For each sector: how many others its gang loses along with it because their
## supply runs through it, and how many more could be cut off with one further
## sector after it.
var _hangs: PackedInt32Array = PackedInt32Array()
var _would_hang: PackedInt32Array = PackedInt32Array()
## How many sides play, or 0 before it has looked.
var _sides: int = 0
## For each sector the own ones that would be supplied again with it.
var _joins: Array[PackedInt32Array] = []


## Somebody it has seen, the way he was then.
class Memory:
	extends SimBody

	var at: float = 0.0

	func note(b: SimBody, time: float) -> void:
		id = b.id
		kind = b.kind
		gang = b.gang
		side = b.side
		def = b.def
		pos = b.pos
		prev_pos = b.pos
		facing = b.facing
		hp = b.hp
		half = b.half
		gate = b.gate
		at = time


func setup(p_gang: int, p_seed: int = 0) -> void:
	gang = p_gang
	_rng.seed = p_seed * 1000003 + p_gang * 7919 + 17
	_phase = _rng.randi_range(0, _every - 1)
	_taste = PackedFloat32Array()
	_fancy.resize(SimDefs.DOCTRINE_COUNT)
	for d in SimDefs.DOCTRINE_COUNT:
		_fancy[d] = _rng.randf_range(-1.0, 1.0)
	_begin()


## Called before every step of the simulation.
func tick(world: SimWorld) -> void:
	if (world.tick + _phase) % _every != 0:
		return
	var g := world.gangs[gang]
	if not g.alive or world.phase == SimWorld.PHASE_ENDED:
		return
	if _taste.size() != world.sectors.size():
		_taste.resize(world.sectors.size())
		for i in _taste.size():
			_taste[i] = _rng.randf_range(0.85, 1.15)
	_watch_slots(world, g)
	_think(world, g)


## What a level sets for itself before the match.
func _begin() -> void:
	pass


## One round of looking and giving orders.
func _think(_world: SimWorld, _g: SimGang) -> void:
	pass


# --- What everyone needs -----------------------------------------------------------

## Living troops of this gang that can be sent to a flag: no buildings, no
## drones.
func _mine(world: SimWorld) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for b in world.bodies:
		if b.gang == gang and not b.dead and b.def.capture > 0.0:
			out.append(b)
	return out


func _drones(world: SimWorld) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for b in world.bodies:
		if b.gang == gang and not b.dead and b.def.flies:
			out.append(b)
	return out


## Its own towers and walls.
func _buildings(world: SimWorld) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for b in world.bodies:
		if b.gang == gang and not b.dead and b.def.structure:
			out.append(b)
	return out


## Everybody hostile that a person in its place would know of: those in
## sight, and for a while those that were (see Memory).
func _foes(world: SimWorld) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for b in world.bodies:
		if b.dead or world.friends(b.gang, gang) or not world.sees_body(gang, b):
			continue
		out.append(b)
		if world.fog:
			var m: Memory = _memory.get(b.id)
			if m == null:
				m = Memory.new()
				_memory[b.id] = m
			m.note(b, world.time)
	for id: int in _memory.keys():
		var m: Memory = _memory[id]
		if m.at >= world.time:
			continue
		if not m.def.structure and world.time - m.at > REMEMBERS or world.sees(gang, m.pos):
			_memory.erase(id)
		else:
			out.append(m)
	return out


## The kinds it can build right now.
func _kinds(world: SimWorld, g: SimGang) -> Array[int]:
	var out: Array[int] = []
	for kind in SimDefs.kinds_in_play(world.doctrines):
		if world.unit_available(g, kind):
			out.append(kind)
	return out


static func _slots(list: Array[SimBody]) -> float:
	var sum := 0.0
	for b in list:
		sum += b.def.slots
	return sum


static func _within(list: Array[SimBody], at: Vector2, reach: float) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for b in list:
		if b.pos.distance_squared_to(at) <= reach * reach:
			out.append(b)
	return out


## The `count` troops of a list that are closest to a place, without those
## whose id is in `skip`.
static func _nearest(list: Array[SimBody], to: Vector2, count: int, skip: Dictionary) -> Array[SimBody]:
	var pool: Array[SimBody] = []
	for b in list:
		if not skip.has(b.id):
			pool.append(b)
	pool.sort_custom(func(a: SimBody, b: SimBody) -> bool:
		var da := a.pos.distance_squared_to(to)
		var db := b.pos.distance_squared_to(to)
		if da == db:
			return a.id < b.id
		return da < db)
	if pool.size() > count:
		pool.resize(count)
	return pool


## Whether a sector belongs to somebody else of the own team: nothing to
## take there.
func _of_a_partner(world: SimWorld, s: SimSector) -> bool:
	return s.owner != gang and world.friends(s.owner, gang)


## Looks at the supply lines of everybody again whenever a sector has changed
## hands.
func _look_at_lines(world: SimWorld) -> void:
	var owners := PackedInt32Array()
	for s in world.sectors:
		owners.append(s.owner)
	if owners == _owners:
		return
	_owners = owners
	_hangs.resize(owners.size())
	_would_hang.resize(owners.size())
	_hangs.fill(0)
	_would_hang.fill(0)
	_joins.clear()
	var linked: Array[PackedByteArray] = []
	for g in world.gangs:
		linked.append(_linked(world, g))
	for s in world.sectors:
		if _can_be_cut(s, linked):
			_hangs[s.id] = _lost_with(world, linked[s.owner], s.id)
	for s in world.sectors:
		if not _can_be_cut(s, linked):
			continue
		for t in world.sectors:
			if t.id == s.id or t.owner != s.owner or not _can_be_cut(t, linked) or not (_touches(world, t) or s.neighbors.has(t.id)):
				continue
			var more := _lost_with(world, linked[s.owner], s.id, t.id) - _hangs[s.id] - _hangs[t.id]
			_would_hang[s.id] = maxi(_would_hang[s.id], more)
	for s in world.sectors:
		var joined := PackedInt32Array()
		if not world.friends(s.owner, gang):
			var then := _linked(world, world.gangs[gang], -1, -1, s.id)
			for i in then.size():
				if then[i] == 1 and linked[gang][i] == 0:
					joined.append(i)
		_joins.append(joined)


## A headquarters supplies itself, and what is cut off has nothing to lose.
func _can_be_cut(s: SimSector, linked: Array[PackedByteArray]) -> bool:
	return s.owner != SimDefs.NEUTRAL and s.home_of != s.owner and linked[s.owner][s.id] == 1


## How many sectors of a gang lose their supply together with these.
func _lost_with(world: SimWorld, linked: PackedByteArray, lost: int, also: int = -1) -> int:
	var owner := world.sectors[lost].owner
	var left := _linked(world, world.gangs[owner], lost, also)
	var n := 0
	for i in linked.size():
		n += int(linked[i] == 1 and left[i] == 0 and i != lost and i != also)
	return n


## A 1 for every sector of a gang that is linked to its headquarters, also
## through land of friends, if these two were gone and this one was won.
func _linked(world: SimWorld, g: SimGang, without: int = -1, also: int = -1, won: int = -1) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(world.sectors.size())
	var home := world.sectors[g.home_sector]
	if home.owner != g.id:
		return seen
	var queue: Array[int] = [home.id]
	seen[home.id] = 1
	while not queue.is_empty():
		for n in world.sectors[queue.pop_back()].neighbors:
			if seen[n] == 0 and n != without and n != also and (n == won or world.friends(world.sectors[n].owner, g.id)):
				seen[n] = 1
				queue.append(n)
	for s in world.sectors:
		if s.owner != g.id:
			seen[s.id] = 0
	return seen


## Whether a sector lies next to land of this gang; with `supplied` only
## land counts that is linked to the headquarters.
func _touches(world: SimWorld, s: SimSector, supplied: bool = false) -> bool:
	for n in s.neighbors:
		if world.sectors[n].owner == gang and (not supplied or world.sectors[n].supplied):
			return true
	return false


## How much a sector does for what this gang can build, from 0 to 1.
func _use(world: SimWorld, g: SimGang, s: SimSector) -> float:
	var busy := 0
	for d in g.slots:
		if d != SimDefs.DOCTRINE_NONE:
			busy += 1
	if s.type == SimDefs.SECTOR_MARKET:
		return 1.0
	if not world.doctrines.has(s.type) or only >= 0 and s.type != only:
		return 0.0
	if g.slots.has(s.type):
		return 1.0 if s.owner == gang or world.strength(g, s.type) < SimDefs.MAX_DOCTRINE_LEVEL else 0.4
	return 0.9 if busy < g.slots.size() and only < 0 or busy == 0 else 0.4


# --- Doctrines -----------------------------------------------------------------------

## How much it wants a doctrine in one of its slots.
func _like(_world: SimWorld, _g: SimGang, doctrine: int) -> float:
	return _fancy[doctrine]


func _watch_slots(world: SimWorld, g: SimGang) -> void:
	if _idle_since.size() != g.slots.size():
		_idle_since.resize(g.slots.size())
		_idle_since.fill(INF)
	for i in g.slots.size():
		if g.slots[i] == SimDefs.DOCTRINE_NONE or world.strength(g, g.slots[i]) > 0:
			_idle_since[i] = INF
		elif _idle_since[i] == INF:
			_idle_since[i] = world.time


## The slot that has been of no use for too long, or -1.
func _idle_slot(world: SimWorld, g: SimGang) -> int:
	var slot := -1
	var since := world.time - bears
	for i in _idle_since.size():
		if _idle_since[i] <= since and g.slot_lock[i] <= 0.0:
			since = _idle_since[i]
			slot = i
	return slot


## Puts the doctrine it likes best into an empty slot or one that is of no use
## any more, or in the place of one that it likes so much less. Nothing comes
## out of a changed slot for a while, so it does not change its mind every
## minute.
func _fill_slots(world: SimWorld, g: SimGang, much: float) -> void:
	var best := SimDefs.DOCTRINE_NONE
	var best_v := -INF
	for d in world.doctrines:
		if only >= 0 and d != only or g.slots.has(d) or not world.doctrine_available(g, d):
			continue
		var v := _like(world, g, d)
		if v > best_v:
			best_v = v
			best = d
	if best == SimDefs.DOCTRINE_NONE:
		return
	var slot := g.slots.find(SimDefs.DOCTRINE_NONE)
	if stands_in:
		if _settled_until < 0.0:
			_settled_until = world.time + HIS_CHOICE
		if slot < 0 or world.time < _settled_until:
			return
	if slot < 0:
		slot = _idle_slot(world, g)
		if slot < 0:
			if world.time < _settled_until:
				return
			var worst := INF
			for i in g.slots.size():
				var v := _like(world, g, g.slots[i])
				if v < worst:
					worst = v
					slot = i
			if best_v < worst + much or g.slot_lock[slot] > 0.0:
				return
		_settled_until = world.time + settles
		_switches += 1
		if _switches <= SAYS_SWITCH:
			spoke.emit("SWITCH")
	orders += 1
	world.cmd_set_slot(gang, slot, best)


## How a doctrine stands against those the others have in their slots, which
## everybody can see: about 1 for each it beats, -1 for each that beats it.
func _versus(world: SimWorld, doctrine: int, slots: int = SimDefs.SLOT_COUNT) -> float:
	var sum := 0.0
	for other in world.gangs:
		if not other.alive or world.friends(other.id, gang):
			continue
		for i in mini(slots, other.slots.size()):
			var d := other.slots[i]
			if d == SimDefs.DOCTRINE_NONE:
				continue
			var weight := 0.6 + 0.2 * float(other.levels[d])
			if SimDefs.beats(doctrine, d):
				sum += weight
			elif SimDefs.beats(d, doctrine):
				sum -= weight
	return sum


# --- Buildings and abilities ------------------------------------------------------------

## Plans a tower or a wall where it is needed most. Returns whether there was
## a place for it.
func _plan_site(world: SimWorld, kind: int, foes: Array[SimBody], most_there: int = 2) -> bool:
	var own := _buildings(world)
	var best := Vector2.INF
	var best_score := -INF
	for s in world.sectors:
		if s.owner != gang or not s.supplied:
			continue
		var danger := 0.0
		for n in s.neighbors:
			if not world.friends(world.sectors[n].owner, gang):
				danger += 0.4 if world.sectors[n].owner == SimDefs.NEUTRAL else 1.0
		if danger <= 0.0:
			continue
		var towers := 0
		for b in own:
			if not b.def.wall and b.pos.distance_to(s.flag) < 18.0:
				towers += 1
		var wall := SimDefs.unit(kind).wall
		if wall and towers == 0 or not wall and towers >= most_there:
			continue
		var score := danger + minf(2.0, 0.5 * _slots(_within(foes, s.flag, 45.0))) - 1.4 * float(towers) * (0.0 if wall else 1.0)
		score += 0.6 if s.type == SimDefs.SECTOR_MARKET or world.gangs[gang].slots.has(s.type) else 0.0
		score -= 1.2 if s.home_of == gang else 0.0
		score -= 0.012 * s.flag.distance_to(_enemy_home(world, s.flag)) * _taste[s.id]
		if score <= best_score:
			continue
		var at := _gate_to_close(world, s) if wall else _tower_spot(world, kind, s)
		if at.is_finite():
			best = at
			best_score = score
	if not best.is_finite():
		return false
	orders += 1
	world.cmd_place(gang, kind, best)
	return true


## A free place for a tower in a sector: close to its flag, on the side the
## others come from.
func _tower_spot(world: SimWorld, kind: int, s: SimSector) -> Vector2:
	var gate := _gate_of_danger(world, s)
	var to := ((world.map.link_gates[gate] if gate >= 0 else _enemy_home(world, s.flag)) - s.flag).normalized()
	for r: float in [8.0, 10.5, 13.0]:
		for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3]:
			var p := s.flag + to.rotated(a) * r
			if world.place_for(gang, kind, p).is_finite():
				return p
	return Vector2.INF


## The passage of a sector through which the others are most likely to come.
func _gate_of_danger(world: SimWorld, s: SimSector) -> int:
	var best := -1
	var best_d := INF
	var enemy := _enemy_home(world, s.flag)
	for n in s.neighbors:
		var o := world.sectors[n]
		if world.friends(o.owner, gang):
			continue
		var gate := world.map.link_index(s.id, n)
		var d := o.flag.distance_to(enemy) - (60.0 if o.owner != SimDefs.NEUTRAL else 0.0)
		if gate >= 0 and d < best_d:
			best_d = d
			best = gate
	return best


func _gate_to_close(world: SimWorld, s: SimSector) -> Vector2:
	var gate := _gate_of_danger(world, s)
	return world.place_for(gang, SimDefs.UNIT_REIFENWALL, world.map.link_gates[gate]) if gate >= 0 else Vector2.INF


## A short circuit where it stops at least `least` troop slots of hostile
## machines close to troops of its own.
func _try_short(world: SimWorld, g: SimGang, mine: Array[SimBody], foes: Array[SimBody], least: float) -> bool:
	if not SimAbilities.ready(g, SimDefs.DOCTRINE_TECHNIK):
		return false
	var best := Vector2.INF
	var most := least
	for f in foes:
		if not f.def.machine or f is Memory or _within(mine, f.pos, 22.0).is_empty():
			continue
		var sum := 0.0
		for o in _within(foes, f.pos, SimDefs.SHORT_RADIUS - 1.0):
			if o.def.machine and not o is Memory:
				sum += o.def.slots
		if sum >= most:
			most = sum + 0.01
			best = f.pos
	if not best.is_finite():
		return false
	_use_ability(world, SimDefs.DOCTRINE_TECHNIK, best)
	return true


## Full speed for everything on wheels, if there is enough of it.
func _try_turbo(world: SimWorld, g: SimGang, mine: Array[SimBody], least: float) -> bool:
	if not SimAbilities.ready(g, SimDefs.DOCTRINE_MOBIL):
		return false
	var sum := 0.0
	for b in mine:
		if b.def.vehicle and b.order != SimWorld.ORDER_IDLE:
			sum += b.def.slots
	if sum < least:
		return false
	_use_ability(world, SimDefs.DOCTRINE_MOBIL, Vector2.ZERO)
	return true


## Lays a sector open that it is about to go for.
func _try_mark(world: SimWorld, g: SimGang, sector: int) -> bool:
	if not SimAbilities.ready(g, SimDefs.DOCTRINE_SICHT):
		return false
	_use_ability(world, SimDefs.DOCTRINE_SICHT, world.sectors[sector].flag)
	return true


func _use_ability(world: SimWorld, doctrine: int, at: Vector2) -> void:
	orders += 1
	world.cmd_ability(gang, doctrine, at)


# --- Troops with a way of their own -------------------------------------------------------

## Drones look ahead from where the others are to where they want to go, but
## keep clear of everybody who could hit them.
func _lead_drones(world: SimWorld, foes: Array[SimBody], from: Vector2, to: Vector2) -> void:
	var at := from + (to - from).limit_length(DRONE_AHEAD)
	var near: SimBody = null
	for f in foes:
		if f.def.damage > 0.0 and (near == null or f.pos.distance_squared_to(at) < near.pos.distance_squared_to(at)):
			near = f
	if near != null and near.pos.distance_to(at) < DRONE_CLEAR:
		at = near.pos + (from - near.pos).normalized() * DRONE_CLEAR
	var ids := PackedInt32Array()
	for b in _drones(world):
		var bound := b.pos if b.order == SimWorld.ORDER_IDLE else b.order_pos
		if bound.distance_to(at) > 6.0:
			ids.append(b.id)
	if not ids.is_empty():
		orders += 1
		world.cmd_move(gang, ids, at)


## A jammer hides those around it and is no good in a fight: it goes where the
## others are, a little ahead of their middle.
func _lead_jammers(world: SimWorld, list: Array[SimBody], from: Vector2, to: Vector2) -> void:
	var at := from + (to - from).limit_length(COVER_AHEAD)
	var ids := PackedInt32Array()
	for b in list:
		var bound := b.pos if b.order == SimWorld.ORDER_IDLE else b.order_pos
		if bound.distance_to(at) > COVER_SLACK:
			ids.append(b.id)
	if not ids.is_empty():
		orders += 1
		world.cmd_move(gang, ids, at)


## Troops that only hit from afar and have somebody at their throat: those
## who should step back, and the way they should go.
func _too_close(list: Array[SimBody], foes: Array[SimBody]) -> Dictionary:
	var out := {}
	for b in list:
		if b.def.min_range <= 0.0:
			continue
		var push := Vector2.ZERO
		for f in _within(foes, b.pos, b.def.min_range + 3.0):
			if f.def.damage > 0.0 and not f.def.structure:
				push += (b.pos - f.pos).normalized()
		if push != Vector2.ZERO:
			out[b.id] = b.pos + push.normalized() * 15.0
	return out


## The way out of a siege that is about to cost a life: the sector next door
## with the fewest enemies, or -1 while there is no need.
func _way_out(world: SimWorld, g: SimGang, foes: Array[SimBody], late: float = LAST_CALL) -> int:
	if g.siege_left <= 0.0 or g.siege_left > late:
		return -1
	var home := world.sectors[g.home_sector]
	var best := -1
	var best_d := INF
	for n in home.neighbors:
		var s := world.sectors[n]
		var d := _slots(_within(foes, s.flag, 20.0)) * 14.0 + s.flag.distance_to(home.flag) * _taste[n]
		if _exit == n:
			d -= 25.0  # Rather finishes what it has begun.
		if d < best_d:
			best_d = d
			best = n
	_exit = best
	return best


## Where the enemy headquarters closest to a place stands, of those still in
## the match. Its taste decides between two that are about as far away, or with
## three and four gangs everybody would watch out for the same one.
func _enemy_home(world: SimWorld, from: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var best_d := INF
	for other in world.gangs:
		if not other.alive or world.friends(other.id, gang):
			continue
		var flag := world.sectors[other.home_sector].flag
		var d := flag.distance_to(from) * _taste[other.home_sector]
		if d < best_d:
			best_d = d
			best = flag
	return best


## How much a hostile headquarters draws it in when more than two sides play:
## 0 for not at all, 1 as a rule, and more for the leader's, so that nobody
## gets away. With two sides the way leads there anyhow.
func _storm(world: SimWorld, s: SimSector) -> float:
	if _sides == 0:
		var teams := {}
		for g in world.gangs:
			teams[g.team] = true
		_sides = teams.size()
	if _sides < 3 or world.time < STORMS_FROM:
		return 0.0
	if world.time < MERCY_UNTIL:
		var fewest := world.gangs[s.owner].falls
		for g in world.gangs:
			if g.alive and not world.friends(g.id, gang):
				fewest = mini(fewest, g.falls)
		if world.gangs[s.owner].falls > fewest:
			return 0.0
	return LEADER_DRAWS if world.leader() == s.owner else 1.0


## Our supplied sector that lies closest to an enemy headquarters.
func _front_sector(world: SimWorld, g: SimGang) -> int:
	var best := g.home_sector
	var best_d := INF
	for s in world.sectors:
		if s.owner == gang and s.supplied:
			var d := s.flag.distance_to(_enemy_home(world, s.flag))
			if d < best_d:
				best_d = d
				best = s.id
	return best


## Fighting troops to a place, unless they are on their way there already.
## `task` says what for: a troop with the same task is left alone unless it
## stands idle farther than `near` from the place.
func _send(world: SimWorld, list: Array[SimBody], task: int, at: Vector2, near: float = SimDefs.CAPTURE_RADIUS - 1.5, fighting: bool = true) -> void:
	var ids := PackedInt32Array()
	for b in list:
		if int(_task.get(b.id, -1)) == task:
			if b.order != SimWorld.ORDER_IDLE or b.pos.distance_to(at) < near:
				continue
		_task[b.id] = task
		ids.append(b.id)
	if not ids.is_empty():
		orders += 1
		world.cmd_move(gang, ids, at, fighting)
