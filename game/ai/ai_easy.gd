class_name AiEasy
extends GangAi
## The easy level, for a first match: a thief, not a fighter. It sneaks up to
## flags that nobody watches with a troop or two and runs as soon as more
## than a few stones fly. It never gathers its troops, but leaves one here
## and one there, so whoever keeps his own together beats them one after the
## other. It is slow to notice things, builds what comes to its mind, and
## never dares to go for a headquarters. And it is content: with more flags
## than the others it lies down and waits until they have caught up.

const FIRST_THEFT := 120.0
## From this time on thieves come in twos.
const BOLDER_AT := 300.0
## A thief looks this far around for trouble.
const SIGHT := 17.0
## So long it stays at home after a fright.
const FRIGHT := 14.0
## Part of the alarms it notices, each time it looks.
const NOTICES := 0.3
## With so many seconds of a siege left it finally wakes up.
const LATE := 28.0
## Seconds until it finds out what a building is good for, and part of the
## times that it tries out a button it does not know.
const PUZZLES_FROM := 20.0
const PUZZLES_TO := 45.0
const TRIES := 0.5

## Tasks for _send above the numbers of the sectors.
const TASK_RUN := 1000
const TASK_POST := 2000

# How it plays. tools/series.gd can try out other numbers for these.
## Seconds between two troops that leave for a free sector.
var spread_every := 22.0
## Seconds between two thefts.
var theft_every := 55.0
## So many flags more than the best of the others are enough for it.
var content := 1.0

var _next_spread := 4.0
var _next_theft := FIRST_THEFT
var _next_idea := 0.0
var _next_button := 0.0
var _doctrine_at := INF
## Body id -> sector it is out to take.
var _out: Dictionary = {}
## Body id -> time until which it does not dare to go out again.
var _scared: Dictionary = {}


func _init() -> void:
	_every = 22


func _begin() -> void:
	_next_theft = FIRST_THEFT + _rng.randf_range(-15.0, 25.0)


func _think(world: SimWorld, g: SimGang) -> void:
	_manage_doctrine(world, g)
	_manage_build(world, g)
	var mine := _mine(world)
	if mine.is_empty():
		return
	var foes := _foes(world)
	_play_with_buttons(world, g, mine)
	_lead_drones(world, foes, mine[0].pos, world.sectors[_front_sector(world, g)].flag)
	var way_out := _way_out(world, g, foes, LATE)
	if way_out >= 0:
		_send(world, mine, way_out, world.sectors[way_out].flag)
		return
	_run_from_trouble(world, mine, foes)
	_answer_alarms(world, g, mine)
	if not _is_content(world, g):
		_spread(world, mine)
		_steal(world, mine, foes)
	_post(world, mine)


func _is_content(world: SimWorld, g: SimGang) -> bool:
	var most := 0
	for other in world.gangs:
		if other.alive and not world.friends(other.id, gang):
			most = maxi(most, other.supplied_count)
	return g.supplied_count + _out.size() > most + int(content)


## It takes a while until it finds out what a building is good for, and then
## it takes what it fancies, whatever the others have. A slot that is of no use
## any more gets something else, one that works stays as it is.
func _manage_doctrine(world: SimWorld, g: SimGang) -> void:
	var open := false
	for d in g.slots:
		open = open or d == SimDefs.DOCTRINE_NONE or world.strength(g, d) == 0
	var any := false
	for d in world.doctrines:
		any = any or not g.slots.has(d) and (only < 0 or d == only) and world.doctrine_available(g, d)
	if not open or not any:
		_doctrine_at = INF
	elif _doctrine_at == INF:
		_doctrine_at = world.time + _rng.randf_range(PUZZLES_FROM, PUZZLES_TO)
	elif world.time >= _doctrine_at:
		_doctrine_at = INF
		_fill_slots(world, g, 1.0)


func _like(world: SimWorld, g: SimGang, doctrine: int) -> float:
	return _fancy[doctrine] - (10.0 if world.strength(g, doctrine) == 0 else 0.0)


## Now and then it presses something to see what happens.
func _play_with_buttons(world: SimWorld, g: SimGang, mine: Array[SimBody]) -> void:
	if world.time < _next_button:
		return
	_next_button = world.time + _rng.randf_range(25.0, 60.0)
	for d in g.slots:
		if d != SimDefs.DOCTRINE_NONE and SimAbilities.ready(g, d) and _rng.randf() < TRIES:
			_use_ability(world, d, mine[_rng.randi_range(0, mine.size() - 1)].pos)
			return


## Mostly Rabauken, now and then something else, without a look at anything.
func _manage_build(world: SimWorld, g: SimGang) -> void:
	if world.time < _next_idea:
		return
	_next_idea = world.time + _rng.randf_range(40.0, 80.0)
	var want := SimDefs.UNIT_RABAUKEN
	if _rng.randf() < 0.5:
		var kinds := _kinds(world, g)
		want = kinds[_rng.randi_range(0, kinds.size() - 1)]
	if SimDefs.unit(want).structure:
		# Anywhere will do.
		var held: Array[SimSector] = []
		for s in world.sectors:
			if s.owner == gang and s.supplied:
				held.append(s)
		var s := held[_rng.randi_range(0, held.size() - 1)]
		var at := _gate_to_close(world, s) if SimDefs.unit(want).wall else _tower_spot(world, want, s)
		if at.is_finite():
			orders += 1
			world.cmd_place(gang, want, at)
		return
	if g.build_kind != want:
		orders += 1
		world.cmd_set_build(gang, want)


## Whoever is out and sees more enemies than friends takes to his heels.
func _run_from_trouble(world: SimWorld, mine: Array[SimBody], foes: Array[SimBody]) -> void:
	for id: int in _out.keys():
		var b := world.body(id)
		if b == null or b.dead or world.friends(world.sectors[int(_out[id])].owner, gang):
			_out.erase(id)
			continue
		var against := _slots(_within(foes, b.pos, SIGHT))
		if against <= _slots(_within(mine, b.pos, SIGHT)) * 1.2:
			continue
		var refuge := _refuge(world, b, foes)
		_try_turbo(world, world.gangs[gang], mine, 0.5)  # Nobody runs like it.
		_out.erase(id)
		_scared[id] = world.time + FRIGHT
		var one: Array[SimBody] = [b]
		_send(world, one, TASK_RUN + refuge.id, refuge.flag, 4.0, false)


## The closest own sector without enemies.
func _refuge(world: SimWorld, b: SimBody, foes: Array[SimBody]) -> SimSector:
	var best := world.sectors[world.gangs[gang].home_sector]
	var best_d := INF
	for s in world.sectors:
		if s.owner != gang or not _within(foes, s.flag, SIGHT).is_empty():
			continue
		var d := s.flag.distance_to(b.pos)
		if d < best_d:
			best_d = d
			best = s
	return best


## Flags of its own that someone is taking: sometimes one troop goes to
## look. Only the headquarters gets everybody close by.
func _answer_alarms(world: SimWorld, g: SimGang, mine: Array[SimBody]) -> void:
	for s in world.sectors:
		if s.owner != gang or s.cap_gang == SimDefs.NEUTRAL or s.cap_progress <= 0.0:
			continue
		var home := s.id == g.home_sector
		if not home and _rng.randf() > NOTICES:
			continue
		var helpers := _nearest(mine, s.flag, 3 if home else 1, _out)
		_send(world, helpers, s.id, s.flag)


## One troop at a time walks to a free sector next door.
func _spread(world: SimWorld, mine: Array[SimBody]) -> void:
	if world.time < _next_spread:
		return
	_next_spread = world.time + spread_every * _rng.randf_range(0.7, 1.3)
	var target := _pick(world, true)
	if target >= 0:
		_go_out(world, mine, target, 1)


## Off to a flag of somebody else.
func _steal(world: SimWorld, mine: Array[SimBody], foes: Array[SimBody]) -> void:
	if world.time < _next_theft:
		return
	_next_theft = world.time + theft_every * _rng.randf_range(0.75, 1.3)
	var target := _pick(world, false, foes)
	if target >= 0:
		_go_out(world, mine, target, 1 if world.time < BOLDER_AT else 2)


## A sector next to its own land: the closest one to home that is free, or
## for a theft one that is badly watched. Now and then it guesses wrong.
func _pick(world: SimWorld, free: bool, foes: Array[SimBody] = NOBODY) -> int:
	var home := world.sectors[world.gangs[gang].home_sector].flag
	var best := -1
	var best_d := INF
	for s in world.sectors:
		if s.owner == gang or (s.owner == SimDefs.NEUTRAL) != free or s.home_of != SimDefs.NEUTRAL:
			continue
		if not _touches(world, s) or _out.values().has(s.id) or _of_a_partner(world, s):
			continue
		var d := s.flag.distance_to(home) * _taste[s.id]
		if not free:
			d = _slots(_within(foes, s.flag, SIGHT)) * 60.0 + _rng.randf_range(0.0, 110.0)
		if d < best_d:
			best_d = d
			best = s.id
	return best


func _go_out(world: SimWorld, mine: Array[SimBody], target: int, count: int) -> void:
	var brave: Array[SimBody] = []
	for b in mine:
		if not _out.has(b.id) and world.time >= float(_scared.get(b.id, 0.0)):
			brave.append(b)
	var who := _nearest(brave, world.sectors[target].flag, count, {})
	for b in who:
		_out[b.id] = target
	_send(world, who, target, world.sectors[target].flag)


## Everybody else hangs around at the flags, spread as thin as it goes. One
## troop at a time changes its place.
func _post(world: SimWorld, mine: Array[SimBody]) -> void:
	var held := {}
	for s in world.sectors:
		if s.owner == gang:
			held[s.id] = 0.0
	if held.is_empty():
		return
	var idle: Array[SimBody] = []
	for b in mine:
		if _out.has(b.id) or b.order != SimWorld.ORDER_IDLE or b.target_id != 0:
			continue
		idle.append(b)
	for b in mine:
		var task := int(_task.get(b.id, -1))
		var at := task % 1000 if task >= 0 else -1
		if held.has(at):
			held[at] += b.def.slots
	var full := -1
	var empty := -1
	for id: int in held:
		if full < 0 or float(held[id]) > float(held[full]):
			full = id
		if empty < 0 or float(held[id]) < float(held[empty]):
			empty = id
	for b in idle:
		var at := int(_task.get(b.id, -1))
		var posted := held.has(at % 1000) if at >= 0 else false
		if posted and not (at % 1000 == full and float(held[full]) - float(held[empty]) > 1.0):
			continue
		var one: Array[SimBody] = [b]
		_send(world, one, TASK_POST + empty, world.sectors[empty].flag)
		return
