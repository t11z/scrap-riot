class_name AiMedium
extends GangAi
## The middle level. Spreads out over free sectors, holds what it has, and
## sends a wave at the nearest enemy sector, or at one that others hang on,
## whenever enough troops have gathered. After every wave, won or not, the
## whole gang goes home and takes a break: the time to hit back. It takes what
## beats the first doctrine of the others, but builds whatever it feels like,
## without a look at the troops that come.
##
## The break is what makes it beatable. To react slower, to send fewer troops
## or to wait longer for the next wave changed next to nothing.

## Seconds a wave is given before the next plan may pull it back.
const WAVE_SECONDS := 45.0
const FIRST_WAVE := 110.0
## It says so this often in a match.
const SAYS_SO := 3
## Resting troops stay this close to the flag at home.
const HOME := 14.0
## It feels like another kind of troop after so many seconds.
const MOOD_FROM := 35.0
const MOOD_TO := 80.0
## Troop slots it puts into towers and walls at most, and troops that are
## there for flags.
const TOWERS := 2.0
const RUNNERS := 2
## So long it takes to have a look at a new building before it uses it.
const LOOKS_FROM := 3.0
const LOOKS_TO := 9.0
## With more than two sides: how long a wave at a headquarters is given.
const STORM_SECONDS := 70.0

# How it plays. tools/series.gd can try out other numbers for these.
## Troop slots that must stand ready before a wave leaves.
var wave_size := 6.0
## Seconds of a break, the way home included. Meanwhile only an attack on
## the headquarters gets anybody up.
var break_from := 18.0
var break_to := 26.0
## Metres it goes out of its way for every further sector that loses its
## supply together with the one it is after, and for every one it could cut off
## next. Without these it cut a supply line about once in two matches, by
## chance; with them it does so two to four times in each.
var cut := 40.0
var prepare := 20.0
## With more than two sides: seconds from one wave at a headquarters to the
## next.
var storm_from := 100.0
var storm_to := 190.0

var _wave_until: float = -100.0
var _wave_target: int = -1
var _first_wave_at: float = FIRST_WAVE
## Troop slots that must stand ready before the next wave leaves.
var _wave_slots: float = wave_size
var _next_mood: float = -1.0
var _next_look: float = 0.0
var _rest_until: float = -1.0
var _breaks: int = 0
var _next_storm: float = 0.0


func _init() -> void:
	_every = 20
	bears = 30.0


func _begin() -> void:
	_first_wave_at = FIRST_WAVE + _rng.randf_range(-15.0, 15.0)
	_next_wave_size()


func _think(world: SimWorld, g: SimGang) -> void:
	if world.time >= _next_look:
		_next_look = world.time + _rng.randf_range(LOOKS_FROM, LOOKS_TO)
		_fill_slots(world, g, 0.9)
	var foes := _foes(world)
	_build_by_mood(world, g, foes)
	_manage_troops(world, g, foes)


## It only looks at the first thing the others have come up with.
func _like(world: SimWorld, g: SimGang, doctrine: int) -> float:
	return _versus(world, doctrine, 1) + 0.15 * float(world.strength(g, doctrine)) + 0.2 * _fancy[doctrine]


func _build_by_mood(world: SimWorld, g: SimGang, foes: Array[SimBody]) -> void:
	if world.time < _next_mood:
		return
	_next_mood = world.time + _rng.randf_range(MOOD_FROM, MOOD_TO)
	var kinds: Array[int] = []
	for kind in _kinds(world, g):
		if _makes_sense(world, kind, foes):
			kinds.append(kind)
	var kind := kinds[_rng.randi_range(0, kinds.size() - 1)]
	if SimDefs.unit(kind).structure:
		if _slots(_buildings(world)) >= TOWERS or not _plan_site(world, kind, foes):
			_next_mood = world.time + 10.0
		return
	if g.build_kind != kind:
		orders += 1
		world.cmd_set_build(gang, kind)


## Whether there is anything to do for a kind that is not made for brawls.
func _makes_sense(world: SimWorld, kind: int, foes: Array[SimBody]) -> bool:
	var d := SimDefs.unit(kind)
	var same := 0
	var shooters := 0
	for b in world.bodies:
		if b.gang == gang and not b.dead:
			same += 1 if b.kind == kind else 0
			shooters += 1 if b.kind == SimDefs.UNIT_KATAPULT else 0
	if d.flies:
		return same == 0 and shooters > 0
	if d.jam > 0.0:
		for f in foes:
			if f.kind in d.hampers:
				return same == 0
		return false
	return d.capture <= 1.0 or same < RUNNERS


## It uses what it has when a wave sets out, and in the middle of a brawl.
func _use_abilities(world: SimWorld, g: SimGang, mine: Array[SimBody], foes: Array[SimBody]) -> void:
	if _try_short(world, g, mine, foes, 3.0) or _wave_target < 0:
		return
	if not _try_turbo(world, g, mine, 3.0) and not world.sees(gang, world.sectors[_wave_target].flag):
		_try_mark(world, g, _wave_target)


## Catapults with somebody at their throat step back.
func _step_back(world: SimWorld, mine: Array[SimBody], foes: Array[SimBody], busy: Dictionary) -> void:
	var ways := _too_close(mine, foes)
	for id: int in ways:
		orders += 1
		_task[id] = -1
		busy[id] = true
		world.cmd_move(gang, PackedInt32Array([id]), ways[id])


func _manage_troops(world: SimWorld, g: SimGang, foes: Array[SimBody]) -> void:
	var mine := _mine(world)
	if mine.is_empty():
		return
	_use_abilities(world, g, mine, foes)
	var middle := Vector2.ZERO
	for b in mine:
		middle += b.pos / float(mine.size())
	var ahead := _wave_target if _wave_target >= 0 else _front_sector(world, g)
	_lead_drones(world, foes, middle, world.sectors[ahead].flag)

	# 1. Flags of our own that someone is taking: the closest troops go back.
	var busy := {}
	_step_back(world, mine, foes, busy)
	for s in world.sectors:
		if world.time < _rest_until and s.id != g.home_sector:
			continue
		if s.owner == gang and s.cap_gang != SimDefs.NEUTRAL and s.cap_gang != gang and s.cap_progress > 0.0:
			var helpers := _nearest(mine, s.flag, 3 if s.id == g.home_sector else 2, busy)
			_send(world, helpers, s.id, s.flag)
			for b in helpers:
				busy[b.id] = true

	# 2. A wave: everyone who is free walks to the nearest enemy sector.
	var free: Array[SimBody] = []
	for b in mine:
		if not busy.has(b.id):
			free.append(b)
	var way_out := _way_out(world, g, foes)
	if way_out >= 0:
		_send(world, free, way_out, world.sectors[way_out].flag)
		return
	if _wave_target >= 0:
		if world.time < _wave_until and not world.friends(world.sectors[_wave_target].owner, gang):
			_send_wave(world, free, foes)
			return
		_wave_target = -1
		_rest_until = world.time + _rng.randf_range(break_from, break_to)
		_breaks += 1
		if _breaks <= SAYS_SO:
			spoke.emit("BREAK")
	if world.time < _rest_until:
		_send(world, free, g.home_sector, world.sectors[g.home_sector].flag, HOME)
		return
	if world.time >= _first_wave_at and _slots(mine) >= _wave_slots:
		var target := _storm_target(world, g)
		var lasts := STORM_SECONDS
		if target < 0:
			target = _attack_target(world, g)
			lasts = WAVE_SECONDS
		if target >= 0:
			_wave_target = target
			_wave_until = world.time + lasts
			_next_wave_size()
			_send_wave(world, free, foes)
			return

	# 3. Otherwise spread out: every free sector next to our land gets a troop,
	# and the rest waits at the sector closest to the enemy.
	var targets := _expansion_targets(world, g)
	for sector in targets:
		if free.is_empty():
			break
		var s := world.sectors[sector]
		var who := _nearest(free, s.flag, 1, {})
		_send(world, who, sector, s.flag)
		for b in who:
			free.erase(b)
	if not free.is_empty():
		var front := _front_sector(world, g)
		_send(world, free, front, world.sectors[front].flag)


## Everybody at once. Only light vehicles stay away from towers.
func _send_wave(world: SimWorld, free: Array[SimBody], foes: Array[SimBody]) -> void:
	var at := world.sectors[_wave_target].flag
	var towers := false
	for f in _within(foes, at, 24.0):
		towers = towers or f.def.structure and f.def.damage > 0.0
	var brave: Array[SimBody] = []
	for b in free:
		if not towers or not b.def.light:
			brave.append(b)
	if _slots(brave) < 0.5 * _slots(free):
		brave = free  # There is nobody else to go.
	_send(world, brave, _wave_target, at)


## Draws how many troop slots the next wave waits for.
func _next_wave_size() -> void:
	_wave_slots = wave_size + _rng.randf_range(-1.0, 1.5)


## Sectors worth walking to, nearest to home first: free ones next to land
## we hold, so that the supply line follows.
func _expansion_targets(world: SimWorld, g: SimGang) -> Array[int]:
	_look_at_lines(world)
	var out: Array[int] = []
	var home := world.sectors[g.home_sector].flag
	for s in world.sectors:
		if s.owner == gang:
			continue
		if not _touches(world, s, true) or _of_a_partner(world, s):
			continue
		if s.owner != SimDefs.NEUTRAL and s.home_of == s.owner:
			continue  # A headquarters is for a wave, not for one troop.
		out.append(s.id)
	var far := func(sector: int) -> float:
		var s := world.sectors[sector]
		var d := maxf(0.0, s.flag.distance_to(home) * _taste[sector] - _short_cut(s))
		return d * d - (400.0 if _use(world, g, s) >= 0.9 else 0.0)
	out.sort_custom(func(a: int, b: int) -> bool:
		var da: float = far.call(a)
		var db: float = far.call(b)
		if da == db:
			return a < b
		return da < db)
	return out


## So many metres closer a sector seems to it when the others lose more than
## this one with it.
func _short_cut(s: SimSector) -> float:
	return cut * float(_hangs[s.id]) + prepare * float(_would_hang[s.id])


## With more than two sides: the headquarters next to our land that this wave
## goes for, or -1.
func _storm_target(world: SimWorld, g: SimGang) -> int:
	if world.time < _next_storm:
		return -1
	var home := world.sectors[g.home_sector].flag
	var best := -1
	var best_d := INF
	for s in world.sectors:
		if s.home_of == SimDefs.NEUTRAL or s.owner != s.home_of or world.friends(s.owner, gang) or not _touches(world, s):
			continue
		var draws := _storm(world, s)
		var d := s.flag.distance_to(home) * _taste[s.id] / maxf(draws, 0.01)
		if draws > 0.0 and d < best_d:
			best_d = d
			best = s.id
	if best >= 0:
		_next_storm = world.time + _rng.randf_range(storm_from, storm_to)
	return best


## The enemy sector a wave goes for: one that touches our land, nearest to
## our headquarters; the enemy headquarters once nothing else is in the way.
func _attack_target(world: SimWorld, g: SimGang) -> int:
	_look_at_lines(world)
	var home := world.sectors[g.home_sector].flag
	var best := -1
	var best_d := INF
	for s in world.sectors:
		if s.owner == SimDefs.NEUTRAL or world.friends(s.owner, gang):
			continue
		if not _touches(world, s):
			continue
		var d := s.flag.distance_to(home) * _taste[s.id]
		if s.home_of == s.owner:
			d += 40.0  # First what stands around it.
		d -= _short_cut(s)
		if d < best_d:
			best_d = d
			best = s.id
	if best >= 0:
		return best
	# Nothing of the enemy touches us: go for the free or enemy sector
	# nearest to the enemy.
	for s in world.sectors:
		if s.owner != SimDefs.NEUTRAL and not world.friends(s.owner, gang):
			var d := s.flag.distance_to(home)
			if d < best_d:
				best_d = d
				best = s.id
	return best
