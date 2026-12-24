extends GangAi
## A stand-in for a person, for measuring the levels of the computer with
## series.gd. A guess at how people play, not a result of watching them:
##
##   casual     knows the game a little. Gives an order every three to nine
##              seconds, often to all troops at once, mostly to the closest
##              flag that is not taken yet.
##   beginner   plays for the first time. Looks at one part of the yard at a
##              time and only thinks of the troops it sees there, so new ones
##              stand forgotten at the headquarters. An order every five to
##              thirteen seconds, sometimes a wrong one, and during a fight it
##              rather watches. After some minutes it gets the hang of it and
##              more and more often plays like the casual one.
##
## Both take what they build by chance and notice every other alarm. When a
## slot is free they choose a doctrine, one time in two the one with the most
## green arrows. They put towers next to a flag they look at, and use what is
## ready when they think of it.

## A beginner learns from the first of these seconds to the second, and then
## knows this part of what a casual player knows.
const LEARNS_FROM := 120.0
const LEARNS_UNTIL := 480.0
const LEARNS := 0.8

var beginner := false

var _next_order := 0.0
var _next_build := 0.0
## When they click on the slot that asks for it, or INF.
var _choose_at := INF
## What the person looks at.
var _look := Vector2.ZERO


func _init(p_beginner: bool) -> void:
	beginner = p_beginner
	_every = 5


func _begin() -> void:
	_next_order = _rng.randf_range(10.0, 18.0) if beginner else _rng.randf_range(5.0, 11.0)
	_next_build = _rng.randf_range(80.0, 150.0) if beginner else _rng.randf_range(45.0, 90.0)


func _think(world: SimWorld, g: SimGang) -> void:
	_choose(world, g)
	if world.time >= _next_build:
		_next_build = world.time + _rng.randf_range(35.0, 80.0) * (1.6 if beginner else 1.0)
		var kinds := _kinds(world, g)
		var kind := kinds[_rng.randi_range(0, kinds.size() - 1)]
		if SimDefs.unit(kind).structure:
			_plan_site(world, kind, NOBODY)
		else:
			orders += 1
			world.cmd_set_build(gang, kind)
	if world.time < _next_order:
		return
	var mine := _mine(world)
	if mine.is_empty():
		return
	if beginner:
		_next_order = world.time + _rng.randf_range(5.0, 13.0)
		var learned := LEARNS * clampf((world.time - LEARNS_FROM) / (LEARNS_UNTIL - LEARNS_FROM), 0.0, 1.0)
		if _rng.randf() >= learned:
			_first_steps(world, g, mine)
			return
	else:
		_next_order = world.time + _rng.randf_range(3.0, 9.0)
	_rush_around(world, mine)


## The tile of a free slot asks for a click as soon as there is something to
## choose.
func _choose(world: SimWorld, g: SimGang) -> void:
	var slot := g.slots.find(SimDefs.DOCTRINE_NONE)
	var there: Array[int] = []
	for d in world.doctrines:
		if (only < 0 or d == only) and not g.slots.has(d) and world.doctrine_available(g, d):
			there.append(d)
	if slot < 0 or there.is_empty():
		_choose_at = INF
	elif _choose_at == INF:
		_choose_at = world.time + (_rng.randf_range(8.0, 40.0) if beginner else _rng.randf_range(3.0, 15.0))
	elif world.time >= _choose_at:
		_choose_at = INF
		var pick := there[_rng.randi_range(0, there.size() - 1)]
		if _rng.randf() < 0.5:
			for d in there:
				if _versus(world, d) > _versus(world, pick):
					pick = d
		orders += 1
		world.cmd_set_slot(gang, slot, pick)


func _rush_around(world: SimWorld, mine: Array[SimBody]) -> void:
	for d in world.gangs[gang].slots:
		if d != SimDefs.DOCTRINE_NONE and SimAbilities.ready(world.gangs[gang], d) and _rng.randf() < 0.3:
			var foes := _foes(world)
			var at := mine[_rng.randi_range(0, mine.size() - 1)].pos
			_use_ability(world, d, foes[_rng.randi_range(0, foes.size() - 1)].pos if not foes.is_empty() else at)
			return
	if world.gangs[gang].siege_left > 0.0 and _rng.randf() < 0.7:
		# The count at the headquarters and the banner say what to do.
		_click(world, mine, _flag(world, world.sectors[world.gangs[gang].home_sector].flag, INF, 1.6), 0.2)
		return
	var first := mine[_rng.randi_range(0, mine.size() - 1)]
	for b in mine:
		# The eye goes to those who stand around.
		if b.order == SimWorld.ORDER_IDLE and _rng.randf() < 0.4:
			first = b
	var group := mine if _rng.randf() < 0.4 else _within(mine, first.pos, 12.0)
	for s in world.sectors:
		if _alarm(s) and _rng.randf() < 0.5:
			_click(world, group, s.flag, 0.2)
			return
	var luck := _rng.randf()
	if luck < 0.08:
		_click(world, group, _somewhere(world), 0.2)
	else:
		_click(world, group, _flag(world, first.pos, INF, 1.6 if luck < 0.75 else 5.0), 0.2)


func _first_steps(world: SimWorld, g: SimGang, mine: Array[SimBody]) -> void:
	if _look == Vector2.ZERO:
		_look = world.sectors[g.home_sector].flag * 0.88
	var seen := _within(mine, _look, 34.0)
	for s in world.sectors:
		if _alarm(s) and _rng.randf() < 0.35:
			_look = s.flag
			return
	if seen.is_empty() or _rng.randf() < 0.3:
		# Looks around instead of giving an order.
		_look = mine[_rng.randi_range(0, mine.size() - 1)].pos if _rng.randf() < 0.75 else world.sectors[g.home_sector].flag * 0.88
		return
	for b in seen:
		if b.target_id != 0 and _rng.randf() < 0.5:
			return
	var first := seen[_rng.randi_range(0, seen.size() - 1)]
	var group := seen if _rng.randf() < 0.35 else _within(seen, first.pos, 7.0)
	var luck := _rng.randf()
	if luck < 0.12:
		_click(world, group, _look + Vector2(_rng.randf_range(-24.0, 24.0), _rng.randf_range(-16.0, 16.0)), 0.05)
	elif luck < 0.2:
		_click(world, group, world.sectors[g.home_sector].flag, 0.05)
	else:
		var to := _flag(world, first.pos, 75.0, 2.0)
		_click(world, group, to, 0.05)
		if _rng.randf() < 0.5:
			_look = to


func _alarm(s: SimSector) -> bool:
	return s.owner == gang and s.cap_gang != SimDefs.NEUTRAL and s.cap_progress > 0.0


## A flag that is not ours yet: about the closest, less exactly the larger
## `blur` is.
func _flag(world: SimWorld, from: Vector2, reach: float, blur: float) -> Vector2:
	var best := from
	var best_d := INF
	for s in world.sectors:
		if s.owner == gang or s.flag.distance_to(from) > reach:
			continue
		var d := s.flag.distance_to(from) * _rng.randf_range(0.8, blur)
		if d < best_d:
			best_d = d
			best = s.flag
	return best


func _somewhere(world: SimWorld) -> Vector2:
	return world.map.play_half * Vector2(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.8, 0.8))


func _click(world: SimWorld, group: Array[SimBody], at: Vector2, attack_move: float) -> void:
	var ids := PackedInt32Array()
	for b in group:
		ids.append(b.id)
	orders += 1
	world.cmd_move(gang, ids, at, _rng.randf() < attack_move)
