class_name AiHard
extends GangAi
## The hard level. Keeps its main force together, takes the fights it can
## win and walks away from the others, builds what beats the troops it sees
## and those it expects, goes for buildings and for sectors that others hang
## on, and sends lone troops to flags nobody watches while everybody looks at
## the big fight. Troops that are nearly beaten leave the front. It looks at
## what the others have in their slots, takes what beats it, and changes its
## mind when they do.

## Orders a second, on average and saved up for a busy moment.
const PACE := 1.0
const SAVED_UP := 7.0

## Whoever stands this close to a place takes part in a fight there.
const NEAR := 23.0
## Whoever is this far away may still come, and counts for this part.
const FAR := 44.0
const MAY_COME := 0.6
## The main force stands together when it is within this.
const TOGETHER := 17.0
## Part by which a kind counts more against the kinds it beats.
const ADVANTAGE := 0.25

## It goes for a place when it is this much stronger than who is there.
const ATTACK_AT := 1.12
## As long as it is not this much stronger than all the others together, it
## only goes where it has the upper hand by far.
const BOLD := 1.1
const BY_FAR := 1.6
## It leaves a fight when it is this much weaker, and keeps away for a while.
const LEAVE_AT := 0.66
const SHY := 7.0
## A troop with less than this part of its health is taken out of a fight,
## and comes back when somebody has mended it up to that one.
const HURT := 0.34
const HEALED := 0.8
## How far off its guess of who is stronger can be, and about how many
## seconds it believes in one.
const BLUFF := 0.2
const MOOD := 30.0
## What another goal must have over the present one.
const STICK := 1.5
## With more troop slots than these it can spare a second lone troop; in the
## beginning, when nearly everything is free, sooner.
const SPARE := 7.0
const SPARE_EARLY := 4.0

## Troop slots it expects of every kind the others can build, besides those
## it knows of.
const GUESS := 0.8
## So many towers of one sector are enough for it.
const TOWERS_THERE := 2
## Before a place that is held the fast ones wait for the slow ones, until
## those are so many seconds away.
const TOGETHER_IN := 3.0
## Metres from which it goes for a catapult that shells its troops.
const HUNT := 32.0

## Tasks for _send above the numbers of the sectors.
const TASK_RUN := 1000
const TASK_GATHER := 2000
const TASK_RAID := 3000
const TASK_REST := 4000
const TASK_BACK := 5000
const TASK_AIM := 100000

# How it plays. tools/series.gd can try out other numbers for these.
## For a headquarters it takes this many times the strength of the defenders
## and so many troop slots on top: the hold is long, and new troops keep
## coming out of it. So it rather takes the yard around it first.
var siege := 2.0
var siege_more := 5.0
## Another doctrine has to be so much better before it changes a slot.
var much := 1.3
## How much it dislikes to have more of a kind that it has already.
var spread := 0.4
## How much it wants a jammer against those who shoot from afar.
var cover := 0.9
## Troop slots it puts into towers and walls at most.
var towers := 4.0
## What every further sector is worth to it that loses its supply together
## with the one it is after.
var cut := 0.45
## What a headquarters is worth to it on top when more than two sides play,
## and with how much of the strength above it goes for one then: it is not the
## last thing left to take, so its yard is never as empty as in a duel.
var storm := 4.0
var storm_nerve := 0.4
## What it is worth to link a building of its own to the headquarters again.
var join := 2.2

var _left := SAVED_UP
var _time := 0.0
## The sector the main force is after; one of its own when it defends.
var _goal := -1
var _shy_until := -1.0
## What it takes its own strength for, as a factor: sometimes it dares too
## much, sometimes too little.
var _nerve := 1.0
var _mood_until := 0.0
## Body id -> sector a lone troop is out for.
var _raids: Dictionary = {}
## Ids of troops that have been taken out of a fight.
var _hurt: Dictionary = {}
## Body id -> until when a catapult keeps away from somebody at its throat.
var _back: Dictionary = {}
var _next_tidy := 60.0


func _init() -> void:
	_every = 10
	bears = 12.0


func _think(world: SimWorld, g: SimGang) -> void:
	_look_at_lines(world)
	_left = minf(SAVED_UP, _left + PACE * (world.time - _time))
	_time = world.time
	if world.time >= _mood_until:
		_mood_until = world.time + MOOD * _rng.randf_range(0.7, 1.4)
		_nerve = _rng.randf_range(1.0 - BLUFF, 1.0 + BLUFF)
	var before := orders
	if _left >= 1.0:
		_fill_slots(world, g, much)
	var mine := _mine(world)
	var known := _foes(world)
	# Drones and walls are no danger, so they do not count for its plans.
	var foes: Array[SimBody] = []
	for f in known:
		if f.def.damage > 0.0:
			foes.append(f)
	_left -= float(orders - before)
	_manage_build(world, g, mine, foes)
	_tidy(world, g)
	if mine.is_empty():
		return
	var main: Array[SimBody] = []
	_forget(world)
	var jammers: Array[SimBody] = []
	for b in mine:
		if b.def.jam > 0.0:
			jammers.append(b)
		elif not _raids.has(b.id) and not _hurt.has(b.id):
			main.append(b)
	if main.is_empty():
		main = jammers
		jammers = []
	if _slots(main) < 1.5:
		_hurt.clear()  # Now everybody has to help.
	_step_back(world, main, foes)
	_lead_main(world, g, main, foes)
	_lead_raids(world, main, mine, foes)
	_lead_hurt(world, foes)
	if _left >= 1.0 and not main.is_empty():
		before = orders
		var heart := _heart(main)
		_use_abilities(world, g, mine, known, heart)
		var next := world.sectors[_goal].flag if _goal >= 0 else world.sectors[_front_sector(world, g)].flag
		if not jammers.is_empty():
			_lead_jammers(world, jammers, heart, next)
		_lead_drones(world, foes, heart, next)
		_left -= float(orders - before)


## What it would get out of a doctrine: how far it could go with it, and how
## it stands against those of the others.
func _like(world: SimWorld, g: SimGang, doctrine: int) -> float:
	var level := world.strength(g, doctrine)
	return (0.5 * float(level) if level > 0 else -1.0) + _versus(world, doctrine) + 0.25 * _fancy[doctrine]


# --- What to build --------------------------------------------------------------------

## The kind that does best against what the others have on the field or will
## have soon, without putting everything on one card.
func _manage_build(world: SimWorld, g: SimGang, mine: Array[SimBody], foes: Array[SimBody]) -> void:
	if _left < 1.0 or not g.site_kinds.is_empty():
		return
	var theirs := _expect(world, foes)
	var count := PackedFloat32Array()
	count.resize(SimDefs.UNIT_COUNT)
	var all := 0.0
	for b in world.bodies:
		if b.gang == gang and not b.dead:
			count[b.kind] += b.def.slots
			all += b.def.slots
	var scores := {}
	for kind in _kinds(world, g):
		scores[kind] = _edge(kind, theirs) - spread * count[kind] / maxf(all, 3.0) + _calling(world, kind, count, theirs) \
				+ (0.08 if kind == g.build_kind else 0.0)  # No change of mind for nothing.
	while not scores.is_empty():
		var best: int = scores.keys()[0]
		for kind: int in scores:
			if float(scores[kind]) > float(scores[best]):
				best = kind
		if not SimDefs.unit(best).structure:
			if best != g.build_kind:
				_left -= 1.0
				orders += 1
				world.cmd_set_build(gang, best)
			return
		if _plan_site(world, best, foes, TOWERS_THERE):
			_left -= 1.0
			return
		scores.erase(best)  # There is no place for one.


## What some kinds are there for besides fighting.
func _calling(world: SimWorld, kind: int, count: PackedFloat32Array, theirs: PackedFloat32Array) -> float:
	match kind:
		SimDefs.UNIT_DROHNE:
			# One pair of eyes for whoever shoots farther than he sees.
			return 0.5 if count[kind] == 0.0 and count[SimDefs.UNIT_KATAPULT] >= 1.0 else -3.0
		SimDefs.UNIT_STOERSENDER:
			var all := 0.0
			for n in count:
				all += n
			# Only for those who shoot farther than they see without it.
			var blinded := 0.0
			for k in SimDefs.unit(kind).hampers:
				blinded += theirs[k]
			return cover if blinded > 0.1 and all >= 3.0 and count[kind] < all * 0.15 else -0.3
		SimDefs.UNIT_ROLLBRETT:
			# Nobody takes flags as fast.
			var open := 0
			for s in world.sectors:
				if s.owner != gang and s.home_of == SimDefs.NEUTRAL and not world.friends(s.owner, gang):
					open += 1
			return 0.6 if open >= 3 and count[kind] == 0.0 else 0.0
		SimDefs.UNIT_TOASTERTURM:
			return 0.0 if count[kind] < (towers if only < 0 else towers * 1.5) else -3.0
		SimDefs.UNIT_REIFENWALL:
			var wheels := 0.0
			for u in SimDefs.units():
				if u.vehicle:
					wheels += theirs[u.kind]
			return 0.35 if wheels > 0.4 and count[kind] * 2.0 < 0.6 * count[SimDefs.UNIT_TOASTERTURM] else -3.0
	return 0.0


## What the others are likely to come with, as parts of one: the troops it
## knows of and those that their doctrines make.
func _expect(world: SimWorld, foes: Array[SimBody]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SimDefs.UNIT_COUNT)
	for f in foes:
		out[f.kind] += f.def.slots
	for other in world.gangs:
		if not other.alive or world.friends(other.id, gang):
			continue
		out[SimDefs.UNIT_RABAUKEN] += GUESS
		for u in SimDefs.units():
			if u.damage > 0.0 and u.doctrine != SimDefs.DOCTRINE_NONE and other.levels[u.doctrine] >= u.level:
				out[u.kind] += GUESS
	var sum := 0.0
	for part in out:
		sum += part
	for k in out.size():
		out[k] /= maxf(sum, 0.01)
	return out


## What part of a group each kind makes up, by troop slots.
static func _mix(list: Array[SimBody]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SimDefs.UNIT_COUNT)
	var sum := 0.0
	for b in list:
		if b.def.damage > 0.0:
			out[b.kind] += b.def.slots
			sum += b.def.slots
	if sum > 0.0:
		for k in out.size():
			out[k] /= sum
	return out


## How well a kind does against a mix: 1 beats all of it, -1 loses to all.
static func _edge(kind: int, mix: PackedFloat32Array) -> float:
	var sum := 0.0
	for k in mix.size():
		if mix[k] > 0.0:
			sum += mix[k] * AiExperience.edge(kind, k)
	return sum


## How much a group is worth in a fight against another. A troop throws as
## well with little health as with full, only not for as long.
static func _power(list: Array[SimBody], against: Array[SimBody]) -> float:
	var mix := _mix(against)
	var sum := 0.0
	for b in list:
		if b.def.damage > 0.0:
			sum += b.def.slots * sqrt(maxf(b.hp, 0.0) / b.def.hp) * (1.0 + ADVANTAGE * _edge(b.kind, mix))
	return sum


## Towers and walls that nobody comes to any more make room for troops.
func _tidy(world: SimWorld, g: SimGang) -> void:
	if stands_in or world.time < _next_tidy or g.used_slots < SimDefs.TROOP_CAP - 1.0 or _left < 1.0:
		return
	_next_tidy = world.time + 12.0
	for b in _buildings(world):
		var far := true
		for s in world.sectors:
			if not world.friends(s.owner, gang) and s.flag.distance_to(b.pos) < 52.0:
				far = false
		if far:
			_left -= 1.0
			orders += 1
			world.cmd_scrap(gang, PackedInt32Array([b.id]))
			return


func _use_abilities(world: SimWorld, g: SimGang, mine: Array[SimBody], known: Array[SimBody], heart: Vector2) -> void:
	if _try_short(world, g, mine, known, 2.0):
		return
	if _goal < 0 or world.sectors[_goal].owner == gang:
		return
	var way := heart.distance_to(world.sectors[_goal].flag)
	if way > 20.0 and _try_turbo(world, g, mine, 3.0):
		return
	if way < 60.0 and not world.sees(gang, world.sectors[_goal].flag):
		_try_mark(world, g, _goal)


## Catapults with somebody at their throat step back.
func _step_back(world: SimWorld, main: Array[SimBody], foes: Array[SimBody]) -> void:
	for id: int in _back.keys():
		if world.time >= float(_back[id]):
			_back.erase(id)
	var ways := _too_close(main, foes)
	for id: int in ways:
		if _left < 1.0 or _back.has(id):
			continue
		_back[id] = world.time + 3.0
		_task[id] = TASK_BACK
		_left -= 1.0
		orders += 1
		world.cmd_move(gang, PackedInt32Array([id]), ways[id])


# --- The main force --------------------------------------------------------------------

func _lead_main(world: SimWorld, g: SimGang, main: Array[SimBody], foes: Array[SimBody]) -> void:
	if main.is_empty():
		return
	var heart := _heart(main)
	var core := _within(main, heart, TOGETHER)
	var close := _within(foes, heart, NEAR)
	# Whoever hits from afar is close when his shots arrive.
	for f in foes:
		var way := f.pos.distance_to(heart)
		if way >= NEAR and way < f.def.weapon_range + 4.0:
			close.append(f)
	var built := _buildings(world)
	var home := world.sectors[g.home_sector]
	var at_home := heart.distance_to(home.flag) < NEAR
	var way_out := _way_out(world, g, foes)
	if way_out >= 0:
		_goal = way_out
		_order(world, main, way_out, world.sectors[way_out].flag)
		return
	if not close.is_empty():
		var with := core.duplicate()
		with.append_array(_within(built, heart, NEAR))
		var odds := _nerve * _power(with, close) / maxf(_power(close, core), 0.01)
		if odds < LEAVE_AT and not at_home:
			_shy_until = world.time + SHY
			_goal = -1
			var back := _refuge(world, heart, foes)
			_order(world, core, TASK_RUN + back.id, back.flag, 6.0, false)
			return
		if odds < 1.7:
			for b in core:
				if b.hp < b.def.hp * HURT:
					_hurt[b.id] = true
		_aim(world, core, close)

	_goal = _choose_goal(world, g, main, core, heart, foes, built)
	if _goal < 0:
		var wait := world.sectors[_front_sector(world, g)]
		_order(world, main, TASK_GATHER + wait.id, wait.flag, 9.0)
		return
	var s := world.sectors[_goal]
	# Whoever is behind catches up if the way is clear, and otherwise waits at
	# the last own flag for others.
	var ahead: Array[SimBody] = []
	var behind: Array[SimBody] = []
	var held := not _within(foes, s.flag, NEAR).is_empty()
	var last := 0.0
	if held:
		for b in core:
			last = maxf(last, _seconds_to(b, s.flag))
	for b in main:
		if _back.has(b.id) or held and _seconds_to(b, s.flag) < last - TOGETHER_IN and b.pos.distance_to(s.flag) > NEAR:
			continue
		if b in core or not _in_the_way(foes, b.pos, heart):
			ahead.append(b)
		else:
			behind.append(b)
	_order(world, ahead, _goal, s.flag)
	if not behind.is_empty():
		var wait := _refuge(world, heart, foes)
		_order(world, behind, TASK_GATHER + wait.id, wait.flag, 9.0)


## How long a troop needs until it can hit something at a place.
static func _seconds_to(b: SimBody, to: Vector2) -> float:
	return maxf(0.0, b.pos.distance_to(to) - b.def.weapon_range) / b.def.speed


## Whether enemies stand between two places, but not at the second one.
static func _in_the_way(foes: Array[SimBody], from: Vector2, to: Vector2) -> bool:
	for f in foes:
		if f.pos.distance_to(to) > NEAR and Geometry2D.get_closest_point_to_segment(f.pos, from, to).distance_to(f.pos) < 15.0:
			return true
	return false


## Middle of the thickest crowd of a group.
static func _heart(list: Array[SimBody]) -> Vector2:
	var best := list[0].pos
	var most := -1.0
	for b in list:
		var around := _slots(_within(list, b.pos, TOGETHER))
		if around > most:
			most = around
			best = b.pos
	var middle := Vector2.ZERO
	var crowd := _within(list, best, TOGETHER)
	for b in crowd:
		middle += b.pos / float(crowd.size())
	return middle


## What the main force does next: the sector with the most to win for the
## way and the trouble, among those where it is strong enough.
func _choose_goal(world: SimWorld, g: SimGang, main: Array[SimBody], core: Array[SimBody], heart: Vector2, foes: Array[SimBody], built: Array[SimBody]) -> int:
	var best := -1
	var best_score := -INF
	var bold := _nerve * _power(main, foes) > BOLD * _power(foes, main)
	for s in world.sectors:
		var there := _within(foes, s.flag, NEAR)
		var own := s.owner == gang
		if (own and there.is_empty()) or _of_a_partner(world, s):
			continue
		var race := s.owner == SimDefs.NEUTRAL and _use(world, g, s) >= 0.85
		if not own and not race and not _touches(world, s):
			continue
		var worth := _worth(world, g, s)
		if race and s.flag.distance_to(_enemy_home(world, s.flag)) < s.flag.distance_to(world.sectors[g.home_sector].flag) + 30.0:
			worth += 2.0  # Whoever is there first has it.
		var home := own and s.home_of == gang
		var with := core
		if own:
			with = main.duplicate()
			with.append_array(_within(built, s.flag, NEAR))
		var need := _power(there, with) + MAY_COME * maxf(0.0, _power(_within(foes, s.flag, FAR), with) - _power(there, with))
		var have := _nerve * _power(with, there)
		var odds := have / maxf(need, 0.01)
		if home:
			worth += 9.0
		elif s.home_of != SimDefs.NEUTRAL and s.owner == s.home_of:
			var dares := storm_nerve if _storm(world, s) > 0.0 else 1.0
			if have < (siege * need + siege_more) * dares:
				continue
		elif odds < (0.9 if own else ATTACK_AT):
			continue
		if world.time < _shy_until and not own and odds < 1.4:
			continue
		if not own and not bold and not there.is_empty() and odds < BY_FAR:
			continue
		var way := heart.distance_to(s.flag) / 6.0
		var score := worth - 0.13 * way * _taste[s.id] - 0.12 * need
		if s.id == _goal:
			score += STICK
		if score > best_score:
			best_score = score
			best = s.id
	return best


## What it means to win a sector, or not to lose it.
func _worth(world: SimWorld, g: SimGang, s: SimSector) -> float:
	var worth := 1.0
	var foreign := s.owner != SimDefs.NEUTRAL and s.owner != gang
	worth += 2.2 * _use(world, g, s)
	if foreign:
		# What the others can do without it.
		var o := world.gangs[s.owner]
		if s.type == SimDefs.SECTOR_MARKET or o.slots.has(s.type):
			worth += 1.2 + (1.0 if world.supplied_of_type(o, s.type) == 1 else 0.0)
	elif s.owner == gang and g.slots.has(s.type) and world.supplied_of_type(g, s.type) == 1:
		worth += 1.0
	if s.owner != SimDefs.NEUTRAL:
		worth += 0.6 + cut * float(_hangs[s.id])
	if foreign and s.home_of == s.owner:
		worth += 1.0 + storm * _storm(world, s)
	if s.owner != gang:
		# What it holds already, but has no use of without a way to it.
		for id in _joins[s.id]:
			worth += 0.3 + join * _use(world, g, world.sectors[id])
	return worth


## Where to go from a fight that is lost: an own sector without enemies,
## close by and on the way home.
func _refuge(world: SimWorld, from: Vector2, foes: Array[SimBody]) -> SimSector:
	var home := world.sectors[world.gangs[gang].home_sector]
	var best := home
	var best_d := INF
	for s in world.sectors:
		if s.owner != gang or not _within(foes, s.flag, NEAR).is_empty():
			continue
		var d := s.flag.distance_to(from) + 0.5 * s.flag.distance_to(home.flag)
		if d < best_d:
			best_d = d
			best = s
	return best


## Every kind goes for what it does best against, all of it together. One
## kind gets a new target at a time.
func _aim(world: SimWorld, core: Array[SimBody], close: Array[SimBody]) -> void:
	for kind in SimDefs.UNIT_COUNT:
		var who: Array[SimBody] = []
		for b in core:
			if b.kind == kind and not _back.has(b.id):
				who.append(b)
		if who.is_empty():
			continue
		var d := SimDefs.unit(kind)
		var middle := Vector2.ZERO
		for b in who:
			middle += b.pos / float(who.size())
		var best: SimBody = null
		var best_score := -INF
		for f in close:
			var way := f.pos.distance_to(middle) - d.weapon_range
			var far := HUNT if f.def.min_range > 0.0 and d.min_range <= 0.0 else 7.0
			if way > far or f is Memory or f.pos.distance_to(middle) < d.min_range:
				continue
			var score := -(0.10 if way < 7.0 else 0.05) * maxf(way, 0.0) - 0.9 * f.hp / f.def.hp + 1.7 * AiExperience.edge(kind, f.kind)
			if int(_task.get(who[0].id, -1)) == TASK_AIM + f.id:
				score += 0.5
			if score > best_score:
				best_score = score
				best = f
		if best == null:
			continue
		var ids := PackedInt32Array()
		for b in who:
			if int(_task.get(b.id, -1)) != TASK_AIM + best.id:
				ids.append(b.id)
		if ids.is_empty() or _left < 1.0:
			continue
		for id in ids:
			_task[id] = TASK_AIM + best.id
		_left -= 1.0
		orders += 1
		world.cmd_attack(gang, ids, best.id)
		return


# --- Lone troops --------------------------------------------------------------------------

func _forget(world: SimWorld) -> void:
	for id: int in _raids.keys():
		var b := world.body(id)
		if b == null or b.dead or world.friends(world.sectors[int(_raids[id])].owner, gang):
			_raids.erase(id)
	for id: int in _hurt.keys():
		var b := world.body(id)
		if b == null or b.dead or b.hp > b.def.hp * HEALED:
			_hurt.erase(id)
	for id: int in _task.keys():
		if world.body(id) == null:
			_task.erase(id)


## Sends one troop after the other to flags nobody watches, and calls them
## back when somebody comes.
func _lead_raids(world: SimWorld, main: Array[SimBody], mine: Array[SimBody], foes: Array[SimBody]) -> void:
	for id: int in _raids.keys():
		var b := world.body(id)
		var one: Array[SimBody] = [b]
		var around := _within(foes, b.pos, 18.0)
		var friends := _within(mine, b.pos, 12.0)
		if not around.is_empty() and _power(friends, around) < 0.95 * _power(around, friends):
			var back := _refuge(world, b.pos, foes)
			_order(world, one, TASK_RUN + back.id, back.flag, 6.0, false)
			_raids.erase(id)
			continue
		var s := world.sectors[int(_raids[id])]
		_order(world, one, TASK_RAID + s.id, s.flag)
	# In the beginning, when everything is free, more of them.
	var free := 0
	for s in world.sectors:
		if s.owner == SimDefs.NEUTRAL:
			free += 1
	var most := 1
	if _slots(mine) > SPARE or (free >= 6 and _slots(mine) > SPARE_EARLY):
		most = 2
	for b in mine:
		if b.def.capture > 1.0:
			most += 1
			break
	if _raids.size() >= most or main.size() < 2:
		return
	var best := -1
	var best_who: SimBody = null
	var best_score := -INF
	for s in world.sectors:
		if s.owner == gang or s.id == _goal or s.home_of != SimDefs.NEUTRAL or _raids.values().has(s.id):
			continue
		if not _touches(world, s) or not _within(foes, s.flag, NEAR).is_empty() or _of_a_partner(world, s):
			continue
		var who := _runner(main, s.flag)
		if who == null:
			continue
		var way := who.pos.distance_to(s.flag) / who.def.speed
		var score := _worth(world, world.gangs[gang], s) - 0.12 * way * _taste[s.id]
		if score > best_score:
			best_score = score
			best = s.id
			best_who = who
	if best >= 0 and best_who != null:
		_raids[best_who.id] = best
		var one: Array[SimBody] = [best_who]
		_order(world, one, TASK_RAID + best, world.sectors[best].flag)


## Who runs an errand: whoever is there first, rather one that is hit
## already, and none of the slow machines.
static func _runner(list: Array[SimBody], to: Vector2) -> SimBody:
	var best: SimBody = null
	var best_d := INF
	for b in list:
		if b.target_id != 0 or b.def.machine or b.def.jam > 0.0:
			continue
		var d := b.pos.distance_to(to) * 6.0 / b.def.speed / b.def.capture + 14.0 * b.hp / b.def.hp
		if d < best_d:
			best_d = d
			best = b
	return best


## Troops that are nearly beaten wait at a flag behind the front.
func _lead_hurt(world: SimWorld, foes: Array[SimBody]) -> void:
	for id: int in _hurt.keys():
		var b := world.body(id)
		var one: Array[SimBody] = [b]
		var back := _refuge(world, b.pos, foes)
		_order(world, one, TASK_REST + back.id, back.flag, 6.0, false)


## _send within the pace of its hands.
func _order(world: SimWorld, list: Array[SimBody], task: int, at: Vector2, near: float = SimDefs.CAPTURE_RADIUS - 1.5, fighting: bool = true) -> void:
	if _left < 1.0 or list.is_empty():
		return
	var before := orders
	_send(world, list, task, at, near, fighting)
	_left -= float(orders - before)
