class_name SimWorld
extends RefCounted
## The rules of Scrap Riot, without any graphics. Advances in fixed steps of
## SimDefs.TICK seconds. Commands are the only input, events and the public
## state are the only output, and all randomness comes from a seeded
## generator, so a match can be replayed from its seed and command list.
##
## The view reads `bodies`, `sectors` and `gangs` every frame and consumes
## `events` once per step. The server runs the same class without a view.

# --- Orders -----------------------------------------------------------------

const ORDER_IDLE := 0
const ORDER_MOVE := 1
const ORDER_ATTACK_MOVE := 2
const ORDER_ATTACK := 3

# --- Phases -----------------------------------------------------------------

const PHASE_RUNNING := 0
const PHASE_OVERTIME := 1
const PHASE_ENDED := 2

# --- Events: each entry of `events` is an array that starts with its type ----

## [EV_SPAWN, body_id]
const EV_SPAWN := 1
## [EV_FIRE, attacker_id, target_id, flight_seconds]
const EV_FIRE := 2
## [EV_HIT, target_id, damage, attacker_id, how: HIT_...]
const EV_HIT := 3
const HIT_PLAIN := 0
## It glanced off the plate in front.
const HIT_GLANCED := 1
## It took the run out of a charge.
const HIT_BRAKED := 2
## [EV_DEFEATED, body_id, from: Vector2, attacker_gang]
const EV_DEFEATED := 4
## [EV_CAPTURED, sector, new_owner, old_owner]
const EV_CAPTURED := 5
## [EV_SUPPLY, sector, supplied]
const EV_SUPPLY := 6
## [EV_SLOT, gang, slot, doctrine]
const EV_SLOT := 7
## [EV_LEVEL, gang, doctrine, level, old_level]
const EV_LEVEL := 8
## [EV_BUILT, gang, kind, count, sector]
const EV_BUILT := 9
## [EV_HQ_ALARM, gang]
const EV_HQ_ALARM := 10
## [EV_ELIMINATED, gang, by_gang]
const EV_ELIMINATED := 11
## [EV_OVERTIME]
const EV_OVERTIME := 12
## [EV_MATCH_END, winner, reason]; of a team that wins one gang is named
const EV_MATCH_END := 13
## [EV_CAPTURE_STARTED, sector, gang]
const EV_CAPTURE_STARTED := 14
## [EV_PING, gang, pos]
const EV_PING := 15
## [EV_CHARGE, body_id]
const EV_CHARGE := 16
## [EV_THROWN_OUT, gang, by_gang, lives_left]: the headquarters of a gang was
## overrun, and it threw everybody out. After a siege, by_gang is nobody.
const EV_THROWN_OUT := 17
## [EV_LOB, body_id, from: Vector2, to: Vector2, flight_seconds]: a shot at a
## place, not at somebody. Whoever sees where it lands sees it fly, too, even
## if the one who fired it stands in the fog.
const EV_LOB := 18
## [EV_IMPACT, pos, radius, attacker_gang]: it has come down there.
const EV_IMPACT := 19
## [EV_SITE, gang, kind, pos, what: SITE_...]: a building was planned at a
## place, or given up. EV_BUILT and EV_SPAWN say when it stands.
const EV_SITE := 20
const SITE_PLANNED := 0
const SITE_GIVEN_UP := 1
## [EV_ABILITY, gang, doctrine, pos]
const EV_ABILITY := 21
## [EV_MENDED, body_id, health]
const EV_MENDED := 22
## [EV_SCRAPPED, body_id]: a gang has taken down a building of its own.
const EV_SCRAPPED := 23
## [EV_SIEGE, gang, begins]: a gang has nothing left but its headquarters, or
## has broken out.
const EV_SIEGE := 24

const END_HQ := 0
const END_TIME := 1
const END_SUDDEN_DEATH := 2
const END_DRAW := 3
## The last life went in a siege.
const END_SIEGE := 4

# --- Commands ----------------------------------------------------------------

const CMD_MOVE := 1
const CMD_ATTACK := 2
const CMD_STOP := 3
const CMD_SET_BUILD := 4
const CMD_SET_SLOT := 5
const CMD_SET_SPAWN := 6
const CMD_SET_RALLY := 7
const CMD_PING := 8
const CMD_PLACE := 9
const CMD_CANCEL_SITE := 10
const CMD_ABILITY := 11
const CMD_SCRAP := 12

# --- Tuning that is not a game rule -------------------------------------------

const GRID_CELL := 8.0
const SEPARATION := 0.7
## How fast a troop steps aside, as a part of its speed.
const ASIDE := 0.6
const LEASH := 10.0
const CHASE_REPATH_TICKS := 5
const FORMATION_GAP := 0.9
## A plate covers this much to each side of where a body looks, as a cosine.
const PLATE_SIDE := 0.5
## What a charging body takes to be in its way, as a cosine.
const AHEAD := 0.6
## Troops that stand guard come to the help of a neighbour this close.
const HELP := 8.0
## A siege weapon takes a building for so many metres closer than it is.
const SIEGE_TASTE := 8.0
## Whoever is hit from beyond this goes after the shooter for so much farther
## than that one's range.
const PURSUIT := 4.0

var map: SimMapData = null
var nav: SimNav = null
## The only source of chance in the rules, started from the match's seed.
var rng := RandomNumberGenerator.new()
## The seed this match was started with.
var match_seed: int = 0
## Lives of every headquarters, and the seconds of a build cycle. Other values
## than the usual ones have to be set before the first step.
var hq_lives: int = SimDefs.HQ_LIVES
var build_seconds: float = SimDefs.BUILD_SECONDS
## Doctrines that can go into a slot, how many slots a headquarters has, and
## whether there is fog (see RiotSize). The first two have to be set before
## setup().
var doctrines: Array[int] = SimDefs.PLAYABLE_DOCTRINES
var slot_count: int = SimDefs.SLOT_COUNT
var fog: bool = SimDefs.FOG

var tick: int = 0
var time: float = 0.0
var phase: int = PHASE_RUNNING
## The gang that has won, or one of the team that has (see won_by).
var winner: int = SimDefs.NEUTRAL
var end_reason: int = -1
var overtime_left: float = 0.0

var gangs: Array[SimGang] = []
var sectors: Array[SimSector] = []
var bodies: Array[SimBody] = []
var events: Array = []

## Jammers at work: where, of which team, and how far their noise reaches.
var jam_places: PackedVector2Array = PackedVector2Array()
var jam_teams: PackedInt32Array = PackedInt32Array()
var jam_radii: PackedFloat32Array = PackedFloat32Array()
## The eyes of every team, three numbers each: x, z and how far it sees.
var eyes: Array[PackedFloat32Array] = []

var _by_id: Dictionary = {}
var _next_id: int = 1
var _commands: Array[Dictionary] = []
## Shots in flight: [land_tick, attacker_id, attacker_gang, target_id, damage,
## from, glances off plates, seconds it knocks over]. A lobbed one has no
## target but three more entries: where it lands and the kind that threw it.
var _shots: Array = []
## Walls and towers. They stand in the way, each in its own fashion; walls are
## too long for the grid.
var _walls: Array[SimBody] = []
var _towers: Array[SimBody] = []
var _grid: Array = []
var _grid_w: int = 0
var _grid_h: int = 0
var _grid_ox: float = 0.0
var _grid_oz: float = 0.0
var _supply_dirty: bool = true
var _levels_dirty: bool = true


# =============================================================================
# Setup
# =============================================================================

## `teams` gives every gang the number of its team. Without it everybody
## plays against everybody.
func setup(p_map: SimMapData, p_nav: SimNav, p_seed: int, teams: PackedInt32Array = PackedInt32Array()) -> void:
	map = p_map
	nav = p_nav
	match_seed = p_seed
	rng.seed = p_seed
	tick = 0
	time = 0.0
	phase = PHASE_RUNNING
	winner = SimDefs.NEUTRAL
	end_reason = -1
	gangs.clear()
	sectors.clear()
	bodies.clear()
	events.clear()
	_by_id.clear()
	_commands.clear()
	_shots.clear()
	_walls.clear()
	_towers.clear()
	_next_id = 1

	_grid_w = int(ceil(map.size.x / GRID_CELL)) + 2
	_grid_h = int(ceil(map.size.y / GRID_CELL)) + 2
	_grid_ox = -map.size.x * 0.5 - GRID_CELL
	_grid_oz = -map.size.y * 0.5 - GRID_CELL
	_grid.resize(_grid_w * _grid_h)
	for i in _grid.size():
		_grid[i] = []

	for gi in map.gang_count:
		var g := SimGang.new()
		g.id = gi
		g.team = teams[gi] if gi < teams.size() else gi
		g.slots.resize(slot_count)
		g.slots.fill(SimDefs.DOCTRINE_NONE)
		g.slot_lock.resize(slot_count)
		gangs.append(g)

	for si in map.sector_count():
		var s := SimSector.new()
		s.id = si
		s.type = map.sector_types[si]
		if s.type >= 0 and s.type < SimDefs.DOCTRINE_COUNT and not doctrines.has(s.type):
			s.type = SimDefs.SECTOR_CLOSED
		s.flag = map.sector_flags[si]
		s.spawn = map.sector_spawns[si]
		s.neighbors = map.sector_neighbors[si]
		s.home_of = map.sector_home_of[si]
		if s.home_of >= 0 and s.home_of < gangs.size():
			s.owner = s.home_of
			s.cap_needed = SimDefs.HQ_CAPTURE_SECONDS
			gangs[s.home_of].home_sector = si
		else:
			s.home_of = SimDefs.NEUTRAL
		sectors.append(s)

	_recompute_supply()
	_recompute_levels()

	for g in gangs:
		for i in SimDefs.START_TROOPS:
			_spawn(g, SimDefs.UNIT_RABAUKEN, g.home_sector, i, SimDefs.START_TROOPS)
	SimSight.refresh(self)


# =============================================================================
# Public queries
# =============================================================================

func body(id: int) -> SimBody:
	return _by_id.get(id)


## Whether two gangs are on the same side: a gang with itself and with its
## team. Neutral ground is nobody's friend.
func friends(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and gangs[a].team == gangs[b].team


## Lives that the headquarters of a gang and of everybody on its side have
## left. They decide a match that runs out of time.
func lives_by_side(gang: int) -> int:
	var sum := 0
	for g in gangs:
		if g.alive and g.team == gangs[gang].team:
			sum += hq_lives - g.falls
	return sum


## Supplied sectors of a gang and of everybody on its side. They decide such
## a match when the lives are equal.
func supplied_by_side(gang: int) -> int:
	var sum := 0
	for g in gangs:
		if g.alive and g.team == gangs[gang].team:
			sum += g.supplied_count
	return sum


## A gang of the side that would win if the time ran out now, or NEUTRAL on
## a tie: most lives left, and among equals most supplied sectors.
func leader() -> int:
	var best := -1
	var ahead := SimDefs.NEUTRAL
	var tie := false
	for g in gangs:
		if not g.alive or friends(g.id, ahead):
			continue
		var worth := lives_by_side(g.id) * 1000 + supplied_by_side(g.id)
		if worth > best:
			best = worth
			ahead = g.id
			tie = false
		elif worth == best:
			tie = true
	return SimDefs.NEUTRAL if tie else ahead


## Whether a gang is on the side that has won.
func won_by(gang: int) -> bool:
	return phase == PHASE_ENDED and friends(gang, winner)


## Whether a gang sees a place on the ground, by itself or through its team.
func sees(gang: int, pos: Vector2) -> bool:
	return SimSight.sees(self, gangs[gang].team, pos)


## Whether a gang sees a body.
func sees_body(gang: int, b: SimBody) -> bool:
	return not fog or b.seen >> gangs[gang].team & 1 == 1


func unit_available(g: SimGang, kind: int) -> bool:
	var d := SimDefs.unit(kind)
	if d.doctrine == SimDefs.DOCTRINE_NONE:
		return true
	return g.levels[d.doctrine] >= d.level


## True when the gang could put the doctrine into a slot right now.
func doctrine_available(g: SimGang, doctrine: int) -> bool:
	if not doctrines.has(doctrine):
		return false
	for s in sectors:
		if s.owner == g.id and s.supplied and s.type == doctrine:
			return true
	return false


## Number of supplied sectors of a type the gang holds.
func supplied_of_type(g: SimGang, doctrine: int) -> int:
	var n := 0
	for s in sectors:
		if s.owner == g.id and s.supplied and s.type == doctrine:
			n += 1
	return n


## How strong a doctrine would be in the hands of the gang: a level for each
## supplied building of its type and one for the flea market. The market alone
## is worth nothing.
func strength(g: SimGang, doctrine: int) -> int:
	var own := supplied_of_type(g, doctrine)
	return mini(SimDefs.MAX_DOCTRINE_LEVEL, own + supplied_of_type(g, SimDefs.SECTOR_MARKET)) if own > 0 else 0


## Whether a gang has been driven back until nothing but its headquarters is
## left. Land of a friend next door helps, too: the way for supplies is open
## then.
func besieged(g: SimGang) -> bool:
	if not g.alive or not g.been_out or g.owned_count > 1:
		return false
	for n in sectors[g.home_sector].neighbors:
		if friends(sectors[n].owner, g.id):
			return false
	return true


## Sector new bodies of this kind would appear in: the one that was chosen,
## or else whichever is closest to the rally point, of the headquarters and
## the supplied sectors of their doctrine.
func spawn_sector_for(g: SimGang, kind: int) -> int:
	var d := SimDefs.unit(kind)
	var best := g.home_sector
	if d.doctrine == SimDefs.DOCTRINE_NONE:
		return best
	var wanted := g.spawn_sector[d.doctrine]
	for s in sectors:
		if s.owner != g.id or not s.supplied or s.type != d.doctrine:
			continue
		if s.id == wanted:
			return wanted
		if g.has_rally and s.spawn.distance_squared_to(g.rally) < sectors[best].spawn.distance_squared_to(g.rally):
			best = s.id
	return best


## Seconds the headquarters needs for what it is building.
func build_time(g: SimGang) -> float:
	if not g.site_kinds.is_empty():
		return build_seconds * SimDefs.unit(g.site_kinds[0]).cycles
	return build_seconds * (SimDefs.unit(g.build_kind).cycles if unit_available(g, g.build_kind) else 1)


## Where a building of this kind would stand if the gang pointed at a place,
## or Vector2.INF if it cannot stand there.
func place_for(gang: int, kind: int, pos: Vector2) -> Vector2:
	return SimSites.place_for(self, gangs[gang], kind, pos)


## Bodies a build cycle of this kind delivers right now.
func batch_size(g: SimGang, kind: int) -> int:
	var n := SimDefs.unit(kind).batch
	# Nachschubwelle: at Masse level 3 every build cycle delivers double.
	if g.levels[SimDefs.DOCTRINE_MASSE] >= SimDefs.MAX_DOCTRINE_LEVEL:
		n *= 2
	return n


func hull_distance(a: SimBody, b: SimBody) -> float:
	if a.half > 0.0:
		return gap(a, b.pos) - b.def.radius
	return gap(b, a.pos) - a.def.radius


## Metres from a place to the hull of a body.
func gap(b: SimBody, p: Vector2) -> float:
	return nearest_part(b, p).distance_to(p) - b.def.radius


## The middle of a body, or of the part of a wall that is closest to a place.
func nearest_part(b: SimBody, p: Vector2) -> Vector2:
	if b.half <= 0.0:
		return b.pos
	var along := Vector2.from_angle(b.facing).orthogonal()
	return b.pos + along * clampf((p - b.pos).dot(along), -b.half, b.half)


## Whether a kind can hit what flies: not with its own hull, and not with what
## bursts on the ground.
static func hits_flyers(d: SimUnitDef) -> bool:
	return not d.is_melee() and d.splash <= 0.0


## How far a body can shoot right now, hull to hull.
func range_of(b: SimBody) -> float:
	if b.jammed and not b.def.is_melee():
		return b.def.weapon_range * SimDefs.JAM_RANGE
	return b.def.weapon_range


## Order-independent digest of the state, to compare two runs.
func state_hash() -> int:
	var h: int = tick
	for b in bodies:
		h = (h * 31 + b.id) & 0x7fffffffffff
		h = (h * 31 + int(round(b.pos.x * 100.0))) & 0x7fffffffffff
		h = (h * 31 + int(round(b.pos.y * 100.0))) & 0x7fffffffffff
		h = (h * 31 + int(round(b.hp * 10.0))) & 0x7fffffffffff
		h = (h * 31 + b.reload + b.stunned_until * 7 + b.seen * 13) & 0x7fffffffffff
	for s in sectors:
		h = (h * 31 + s.owner + 2) & 0x7fffffffffff
		h = (h * 31 + int(round(s.cap_progress * 100.0))) & 0x7fffffffffff
	for g in gangs:
		h = (h * 31 + int(round(g.build_progress * 100.0))) & 0x7fffffffffff
		h = (h * 31 + g.falls + g.site_kinds.size() * 5 + int(g.siege_left * 100.0) * 7 + int(g.been_out)) & 0x7fffffffffff
	return h


# =============================================================================
# Commands
# =============================================================================

func command(cmd: Dictionary) -> void:
	_commands.append(cmd)


func cmd_move(gang: int, ids: PackedInt32Array, pos: Vector2, attack_move: bool = false) -> void:
	command({"t": CMD_MOVE, "g": gang, "ids": ids, "pos": pos, "am": attack_move})


func cmd_attack(gang: int, ids: PackedInt32Array, target: int) -> void:
	command({"t": CMD_ATTACK, "g": gang, "ids": ids, "target": target})


func cmd_stop(gang: int, ids: PackedInt32Array) -> void:
	command({"t": CMD_STOP, "g": gang, "ids": ids})


func cmd_set_build(gang: int, kind: int) -> void:
	command({"t": CMD_SET_BUILD, "g": gang, "kind": kind})


func cmd_set_slot(gang: int, slot: int, doctrine: int) -> void:
	command({"t": CMD_SET_SLOT, "g": gang, "slot": slot, "doctrine": doctrine})


func cmd_set_spawn(gang: int, doctrine: int, sector: int) -> void:
	command({"t": CMD_SET_SPAWN, "g": gang, "doctrine": doctrine, "sector": sector})


func cmd_set_rally(gang: int, pos: Vector2, enabled: bool = true) -> void:
	command({"t": CMD_SET_RALLY, "g": gang, "pos": pos, "on": enabled})


## Points at a place in the yard. Changes nothing in the match: it goes the
## way of every other order so that it reaches whoever may see it.
func cmd_ping(gang: int, pos: Vector2) -> void:
	command({"t": CMD_PING, "g": gang, "pos": pos})


## Plans a building. The headquarters builds planned ones before it goes on
## with troops.
func cmd_place(gang: int, kind: int, pos: Vector2) -> void:
	command({"t": CMD_PLACE, "g": gang, "kind": kind, "pos": pos})


## Takes the planned building closest to a place off the plan.
func cmd_cancel_site(gang: int, pos: Vector2) -> void:
	command({"t": CMD_CANCEL_SITE, "g": gang, "pos": pos})


## Uses the ability of a doctrine, at a place if it needs one.
func cmd_ability(gang: int, doctrine: int, pos: Vector2 = Vector2.ZERO) -> void:
	command({"t": CMD_ABILITY, "g": gang, "doctrine": doctrine, "pos": pos})


## Takes down own buildings, so that their troop slots are free again.
func cmd_scrap(gang: int, ids: PackedInt32Array) -> void:
	command({"t": CMD_SCRAP, "g": gang, "ids": ids})


func _apply_commands() -> void:
	if _commands.is_empty():
		return
	var cmds := _commands
	_commands = []
	for c in cmds:
		var gi: int = c.get("g", -1)
		if gi < 0 or gi >= gangs.size():
			continue
		var g := gangs[gi]
		# Who is out may still show a partner a place.
		if not g.alive and int(c.get("t", 0)) != CMD_PING:
			continue
		match int(c.get("t", 0)):
			CMD_MOVE:
				_do_move(g, _own_bodies(g, c["ids"]), c["pos"], bool(c.get("am", false)))
			CMD_ATTACK:
				_do_attack(g, _own_bodies(g, c["ids"]), int(c["target"]))
			CMD_STOP:
				for b in _own_bodies(g, c["ids"]):
					_set_idle(b)
			CMD_SET_BUILD:
				var kind := int(c["kind"])
				# Buildings need a place: see CMD_PLACE.
				if kind >= 0 and kind < SimDefs.UNIT_COUNT and unit_available(g, kind) and not SimDefs.unit(kind).structure:
					g.build_kind = kind
			CMD_SET_SLOT:
				_do_set_slot(g, int(c["slot"]), int(c["doctrine"]))
			CMD_SET_SPAWN:
				var doctrine := int(c["doctrine"])
				if doctrine >= 0 and doctrine < SimDefs.DOCTRINE_COUNT:
					g.spawn_sector[doctrine] = int(c["sector"])
			CMD_SET_RALLY:
				g.has_rally = bool(c.get("on", true))
				if g.has_rally:
					g.rally = _on_ground(c["pos"])
			CMD_PING:
				_do_ping(g, c["pos"])
			CMD_PLACE:
				SimSites.plan(self, g, int(c["kind"]), c["pos"])
			CMD_CANCEL_SITE:
				SimSites.cancel(self, g, c["pos"])
			CMD_ABILITY:
				SimAbilities.use(self, g, int(c["doctrine"]), c["pos"])
			CMD_SCRAP:
				_do_scrap(g, c["ids"])


func _own_bodies(g: SimGang, ids: PackedInt32Array) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for id in ids:
		var b: SimBody = _by_id.get(id)
		if b != null and b.gang == g.id and not b.dead and b.def.speed > 0.0:
			out.append(b)
	return out


func _do_move(g: SimGang, list: Array[SimBody], pos: Vector2, attack_move: bool) -> void:
	if list.is_empty():
		return
	var centre := _on_ground(pos)
	var spacing := 0.0
	var middle := Vector2.ZERO
	for b in list:
		spacing = maxf(spacing, b.def.radius * 2.0 + FORMATION_GAP)
		middle += b.pos / float(list.size())
	var spots := _formation(centre, list.size(), spacing, (centre - middle).angle())
	# Hand the spots out so that bodies closest to the goal take the centre
	# and nobody has to cross the whole group.
	var order: Array[SimBody] = list.duplicate()
	order.sort_custom(func(a: SimBody, b: SimBody) -> bool:
		var da := a.pos.distance_squared_to(centre)
		var db := b.pos.distance_squared_to(centre)
		if da == db:
			return a.id < b.id
		return da < db)
	for i in order.size():
		var b := order[i]
		b.order = ORDER_ATTACK_MOVE if attack_move else ORDER_MOVE
		b.order_pos = spots[i]
		b.order_target = 0
		b.chasing = false
		b.ignore_until = 0
		b.repaths = 0
		b.stuck = 0
		if not attack_move:
			b.target_id = 0
		_path_to(b, b.order_pos)


func _do_attack(g: SimGang, list: Array[SimBody], target_id: int) -> void:
	var t: SimBody = _by_id.get(target_id)
	if t == null or t.dead or friends(t.gang, g.id) or not sees_body(g.id, t):
		return
	var along: Array[SimBody] = []
	for b in list:
		if t.def.flies and not hits_flyers(b.def):
			along.append(b)
			continue
		b.order = ORDER_ATTACK
		b.order_target = target_id
		b.target_id = target_id
		b.chase_goal = t.pos
		b.chasing = false
		b.ignore_until = 0
		b.repaths = 0
		b.stuck = 0
		b.path = PackedVector3Array()
		b.path_i = 0
	# Whoever cannot hit it goes there as well, and fights what is on the way.
	_do_move(g, along, t.pos, true)


func _do_set_slot(g: SimGang, slot: int, doctrine: int) -> void:
	# A slot is changed, never emptied: that would be a way around the lock.
	if slot < 0 or slot >= g.slots.size() or g.slots.has(doctrine) or not doctrine_available(g, doctrine):
		return
	var current := g.slots[slot]
	g.slots[slot] = doctrine
	# Filling an empty slot is immediate. Re-assigning a slot costs time, so
	# nobody flips doctrines by the second.
	g.slot_lock[slot] = SimDefs.SLOT_SWITCH_LOCK if current != SimDefs.DOCTRINE_NONE else 0.0
	events.append([EV_SLOT, g.id, slot, doctrine])
	_levels_dirty = true


func _do_scrap(g: SimGang, ids: PackedInt32Array) -> void:
	for id in ids:
		var b: SimBody = _by_id.get(id)
		if b != null and b.gang == g.id and b.def.structure and not b.dead:
			b.dead = true
			events.append([EV_SCRAPPED, b.id])
	_remove_dead()


## Lets a gang point at places, but not without end: whoever hammers the
## button is not heard more often than SimDefs.PINGS_AT_ONCE times in
## SimDefs.PING_SECONDS.
func _do_ping(g: SimGang, pos: Vector2) -> void:
	var oldest := g.ping_ticks[g.ping_next]
	if tick - oldest < int(SimDefs.PING_SECONDS * SimDefs.TICKS_PER_SECOND):
		return
	g.ping_ticks[g.ping_next] = tick
	g.ping_next = (g.ping_next + 1) % g.ping_ticks.size()
	events.append([EV_PING, g.id, map.hold_in(pos)])


## Closest point a body can stand on.
func _on_ground(p: Vector2) -> Vector2:
	if map.is_open(p):
		return p
	return nav.snap(p)


## Spots around a centre for `count` bodies: the centre first, then rings.
## They are turned with the direction of the march, so that a group lines up
## the same whichever way it comes from.
func _formation(centre: Vector2, count: int, spacing: float, ahead: float) -> Array[Vector2]:
	var out: Array[Vector2] = [centre]
	var ring := 1
	while out.size() < count:
		var n := ring * 6
		for i in n:
			if out.size() >= count:
				break
			var a := ahead + TAU * float(i) / float(n) + float(ring) * 0.5
			var p := centre + Vector2(cos(a), sin(a)) * spacing * float(ring)
			var s := _on_ground(p)
			# A spot that lands far from where it was aimed lies behind a wall
			# or outside the map. Fall back to the centre; separation sorts it out.
			if s.distance_to(p) > spacing * 0.6:
				s = centre
			out.append(s)
		ring += 1
	return out


# =============================================================================
# Step
# =============================================================================

func step() -> void:
	events.clear()
	if phase == PHASE_ENDED:
		return
	tick += 1
	time += SimDefs.TICK
	_apply_commands()
	_tick_slots()
	SimAbilities.tick(self)
	if _supply_dirty:
		_recompute_supply()
	if _levels_dirty:
		_recompute_levels()
	_tick_production()
	if tick % SimSight.EVERY == 0:
		SimSight.refresh(self)
	_rebuild_grid()
	_tick_bodies()
	_tick_shots()
	_remove_dead()
	_tick_flags()
	if _supply_dirty:
		_recompute_supply()
	if _levels_dirty:
		_recompute_levels()
	_tick_sieges()
	_tick_clock()


# --- Slots and levels -----------------------------------------------------------

func _tick_slots() -> void:
	for g in gangs:
		if not g.alive:
			continue
		for i in g.slot_lock.size():
			if g.slot_lock[i] > 0.0:
				g.slot_lock[i] = maxf(0.0, g.slot_lock[i] - SimDefs.TICK)
				if g.slot_lock[i] <= 0.0:
					_levels_dirty = true


func _recompute_supply() -> void:
	_supply_dirty = false
	var reached := PackedByteArray()
	reached.resize(sectors.size())
	for g in gangs:
		if not g.alive:
			continue
		var home := sectors[g.home_sector]
		if home.owner != g.id:
			continue
		# The chain may lead over the land of the rest of the team.
		var seen := PackedByteArray()
		seen.resize(sectors.size())
		seen[g.home_sector] = 1
		var queue: Array[int] = [g.home_sector]
		reached[g.home_sector] = 1
		var qi := 0
		while qi < queue.size():
			var s := sectors[queue[qi]]
			qi += 1
			for n in s.neighbors:
				if seen[n] == 0 and friends(sectors[n].owner, g.id):
					seen[n] = 1
					queue.append(n)
					if sectors[n].owner == g.id:
						reached[n] = 1
	for g in gangs:
		g.supplied_count = 0
		g.owned_count = 0
	for s in sectors:
		var now := reached[s.id] == 1 and s.owner != SimDefs.NEUTRAL
		if now != s.supplied:
			s.supplied = now
			if s.owner != SimDefs.NEUTRAL:
				events.append([EV_SUPPLY, s.id, now])
		if s.owner != SimDefs.NEUTRAL:
			gangs[s.owner].owned_count += 1
			if s.supplied:
				gangs[s.owner].supplied_count += 1
	_levels_dirty = true


func _recompute_levels() -> void:
	_levels_dirty = false
	for g in gangs:
		for d in SimDefs.DOCTRINE_COUNT:
			var level := 0
			if g.alive:
				for i in g.slots.size():
					if g.slots[i] == d and g.slot_lock[i] <= 0.0:
						level = strength(g, d)
			if level != g.levels[d]:
				var old := g.levels[d]
				g.levels[d] = level
				events.append([EV_LEVEL, g.id, d, level, old])
		if not g.site_kinds.is_empty():
			SimSites.review(self, g)


# --- Production ----------------------------------------------------------------

func _tick_production() -> void:
	for g in gangs:
		if not g.alive:
			continue
		var needed := build_time(g)
		g.build_progress = minf(needed, g.build_progress + SimDefs.TICK)
		if g.build_progress < needed or SimSites.build(self, g):
			continue
		var kind := g.build_kind
		if not unit_available(g, kind):
			kind = SimDefs.UNIT_RABAUKEN
			g.build_kind = kind
		var d := SimDefs.unit(kind)
		var free := SimDefs.TROOP_CAP - g.used_slots
		var fit := int(floor(free / d.slots + 0.001))
		var count := mini(batch_size(g, kind), fit)
		if count <= 0:
			continue  # Troop cap reached: production rests at a finished cycle.
		var sector := spawn_sector_for(g, kind)
		var made: Array[SimBody] = []
		for i in count:
			made.append(_spawn(g, kind, sector, i, count))
		g.build_progress = 0.0
		events.append([EV_BUILT, g.id, kind, count, sector])
		if g.has_rally:
			_do_move(g, made, g.rally, true)


func _spawn(g: SimGang, kind: int, sector: int, index: int, of_count: int) -> SimBody:
	var d := SimDefs.unit(kind)
	var b := SimBody.new()
	b.id = _next_id
	_next_id += 1
	b.kind = kind
	b.gang = g.id
	b.side = 1 << g.team
	b.seen = b.side if fog else -1
	b.def = d
	b.hp = d.hp
	var base := sectors[sector].spawn
	var offset := Vector2.ZERO
	if of_count > 1:
		# Turned with the way from home to the middle, so that every gang
		# starts with its troops standing the same as seen from its own corner.
		var ahead := (-sectors[g.home_sector].flag).angle()
		offset = Vector2.from_angle(ahead + TAU * float(index) / float(of_count) + 0.4) * (d.radius + 0.6)
	b.pos = _on_ground(base + offset)
	b.prev_pos = b.pos
	b.anchor = b.pos
	# Look towards the middle of the map, away from the own corner.
	b.facing = (-b.pos).angle() if b.pos.length_squared() > 1.0 else 0.0
	g.used_slots += d.slots
	bodies.append(b)
	_by_id[b.id] = b
	events.append([EV_SPAWN, b.id])
	return b


# --- Spatial grid ----------------------------------------------------------------

func _rebuild_grid() -> void:
	for cell: Array in _grid:
		if not cell.is_empty():
			cell.clear()
	_walls.clear()
	_towers.clear()
	for b in bodies:
		if b.def.wall:
			_walls.append(b)
			continue
		if b.def.structure:
			_towers.append(b)
		(_grid[_cell_index(b.pos)] as Array).append(b)


func _cell_index(p: Vector2) -> int:
	var cx := clampi(int((p.x - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
	var cz := clampi(int((p.y - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
	return cz * _grid_w + cx


## Nearest living enemy in sight within `reach`, measured hull to hull. With
## `ahead` only those count that stand in that direction. Walls are left to
## siege weapons, and what flies to those who can hit it from where they are.
func _nearest_enemy(b: SimBody, reach: float, ahead: Vector2 = Vector2.ZERO) -> SimBody:
	var side := b.side
	var siege := b.def.siege
	var upwards := range_of(b) if hits_flyers(b.def) else -INF
	# In a crowd two hulls can stand a little inside each other, so that the
	# metres between them are less than none. That is not too close, unless
	# somebody cannot hit what is close at all.
	var closest := b.def.min_range if b.def.min_range > 0.0 else -INF
	var r := reach + b.def.radius + 2.5
	var x0 := clampi(int((b.pos.x - r - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
	var x1 := clampi(int((b.pos.x + r - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
	var z0 := clampi(int((b.pos.y - r - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
	var z1 := clampi(int((b.pos.y + r - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
	var best: SimBody = null
	var best_d := reach
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var cell: Array = _grid[cz * _grid_w + cx]
			for o: SimBody in cell:
				if o.side == side or o.dead or o.seen & side == 0:
					continue
				var d := b.pos.distance_to(o.pos) - b.def.radius - o.def.radius
				if d < closest or (o.def.flies and d > upwards):
					continue
				if siege and o.def.structure and d <= reach:
					d -= SIEGE_TASTE
				if ahead != Vector2.ZERO and d < reach and ahead.dot((o.pos - b.pos).normalized()) < AHEAD:
					continue
				if d < best_d or (d == best_d and best != null and o.id < best.id):
					best_d = d
					best = o
	if siege:
		for o in _walls:
			if o.side != side and not o.dead and o.seen & side != 0:
				var d := hull_distance(b, o)
				if d >= closest and d <= reach and d - SIEGE_TASTE < best_d:
					best_d = d - SIEGE_TASTE
					best = o
	return best


# --- Bodies ----------------------------------------------------------------------

func _tick_bodies() -> void:
	# Through the list forwards in one step and backwards in the next:
	# nobody is always the first to move, and with it no gang, whose troops
	# of the same moment stand in the list in the order of the gangs.
	var count := bodies.size()
	var backwards := tick % 2 == 1
	for i in count:
		var b := bodies[count - 1 - i if backwards else i]
		if b.dead:
			continue
		b.prev_pos = b.pos
		if b.reload > 0:
			b.reload -= 1
		_think(b)
		_move(b)


func _think(b: SimBody) -> void:
	var d := b.def
	var target: SimBody = null
	var charged := b.charging
	b.charging = false
	if d.wall or tick < b.stunned_until:
		return
	var reach_now := range_of(b)

	if b.order == ORDER_ATTACK:
		target = _by_id.get(b.order_target)
		if target == null or target.dead:
			_set_idle(b)
			target = null
		elif target.seen & b.side == 0:
			# Out of sight: on to where it was seen last, and no farther.
			target = null
			if b.pos.distance_squared_to(b.chase_goal) < 4.0:
				_set_idle(b)
			elif b.path_i >= b.path.size():
				_path_to(b, b.chase_goal)
		else:
			b.target_id = target.id
	else:
		# Keep a target that is still in weapon range, otherwise look again
		# every few ticks. Staggered by id so the work spreads out.
		if b.target_id != 0:
			target = _by_id.get(b.target_id)
			if target == null or target.dead or target.seen & b.side == 0:
				target = null
				b.target_id = 0
		var looking := tick >= b.ignore_until and d.damage > 0.0
		if looking and (tick + b.id) % 3 == 0:
			var reach := d.acquire
			var ahead := Vector2.ZERO
			if b.order == ORDER_MOVE:
				# On a plain walk only shoot what is in range, or ram what is in
				# the way.
				reach = maxf(reach_now, d.charge)
				if d.charge > 0.0 and not b.chasing:
					ahead = _heading(b)
			if target != null and _hits_from_here(b, target, reach_now):
				pass
			else:
				var near := _nearest_enemy(b, reach, ahead)
				# A troop that stands guard also goes for whoever shoots at it
				# or at its neighbours from farther away than it looks.
				if near != null or target == null or b.order != ORDER_IDLE or hull_distance(b, target) > maxf(reach + HELP, target.def.weapon_range + PURSUIT):
					target = near
				b.target_id = target.id if target != null else 0
		elif not looking:
			target = null
			b.target_id = 0

	var in_range := false
	if target != null:
		in_range = _hits_from_here(b, target, reach_now)
		if not in_range and d.min_range > 0.0 and hull_distance(b, target) < d.min_range:
			# Too close to be hit. Nothing to run after, either.
			if b.order == ORDER_ATTACK:
				_halt(b)
			else:
				b.target_id = 0
			target = null

	if b.blocked_by != 0:
		var wall: SimBody = _by_id.get(b.blocked_by)
		b.blocked_by = 0
		if wall != null and not wall.dead and not in_range and d.damage > 0.0 and d.min_range <= 0.0:
			# On the way, but for a wall. So the wall it is.
			b.stuck = 0
			if b.reload <= 0:
				_fire(b, wall)
			return

	match b.order:
		ORDER_MOVE:
			# Keep walking; shots of opportunity are fired below. Whoever can
			# charge does so at what is in the way, and walks on after that.
			if d.charge > 0.0:
				if target != null:
					if in_range:
						_halt(b)
					else:
						_chase(b, target)
				elif b.chasing or b.path_i >= b.path.size():
					b.chasing = false
					if b.pos.distance_to(b.order_pos) > 1.0:
						_path_to(b, b.order_pos)
					else:
						_set_idle(b)
		ORDER_ATTACK:
			if target != null:
				if in_range:
					_halt(b)
				else:
					_chase(b, target)
		ORDER_ATTACK_MOVE:
			if target != null:
				if in_range:
					_halt(b)
				elif b.pos.distance_to(b.anchor) > LEASH + d.acquire and b.chasing:
					_drop_target(b)
					_path_to(b, b.order_pos)
				else:
					if not b.chasing:
						b.anchor = b.pos
					_chase(b, target)
			elif b.chasing or b.path_i >= b.path.size():
				b.chasing = false
				if b.pos.distance_to(b.order_pos) > 1.0:
					_path_to(b, b.order_pos)
				else:
					_set_idle(b)
		ORDER_IDLE:
			if target != null:
				if in_range:
					_halt(b)
				elif b.pos.distance_to(b.anchor) > maxf(LEASH + (d.acquire if d.is_melee() else 0.0), target.def.weapon_range + PURSUIT):
					_drop_target(b)
					_path_to(b, b.anchor)
				else:
					_chase(b, target)
			elif b.chasing:
				b.chasing = false
				if b.pos.distance_to(b.anchor) > 1.5:
					_path_to(b, b.anchor)
				else:
					_halt(b)

	if d.charge > 0.0 and target != null and not in_range and b.chasing and tick >= b.braked_until and hull_distance(b, target) <= d.charge:
		b.charging = true
		if not charged:
			events.append([EV_CHARGE, b.id])

	if target != null and in_range and b.reload <= 0:
		var walking := b.path_i < b.path.size()
		if not (d.setup and walking):
			_fire(b, target)


func _hits_from_here(b: SimBody, target: SimBody, reach: float) -> bool:
	var hd := hull_distance(b, target)
	return hd <= reach and (b.def.min_range <= 0.0 or hd >= b.def.min_range - 0.001)


## Where a body is going, as a direction; where it looks when it stands.
func _heading(b: SimBody) -> Vector2:
	if b.path_i < b.path.size():
		var to := Vector2(b.path[b.path_i].x, b.path[b.path_i].z) - b.pos
		if to.length_squared() > 0.01:
			return to.normalized()
	return Vector2.from_angle(b.facing)


func _set_idle(b: SimBody) -> void:
	b.order = ORDER_IDLE
	b.order_target = 0
	b.chasing = false
	b.anchor = b.pos
	b.path = PackedVector3Array()
	b.path_i = 0
	b.stuck = 0


func _halt(b: SimBody) -> void:
	if b.path_i < b.path.size():
		b.path = PackedVector3Array()
		b.path_i = 0
	b.stuck = 0


func _drop_target(b: SimBody) -> void:
	b.target_id = 0
	b.chasing = false
	b.ignore_until = tick + 20


func _chase(b: SimBody, target: SimBody) -> void:
	if b.def.speed <= 0.0:
		return
	if not b.chasing or tick >= b.repath_tick or b.path_i >= b.path.size():
		var goal := nearest_part(target, b.pos)
		if not b.chasing or goal.distance_squared_to(b.chase_goal) > 2.25 or b.path_i >= b.path.size():
			_path_to(b, goal)
			b.chase_goal = goal
		b.chasing = true
		b.repath_tick = tick + CHASE_REPATH_TICKS


func _path_to(b: SimBody, goal: Vector2) -> void:
	if b.def.flies:
		b.path = PackedVector3Array([Vector3(b.pos.x, 0.0, b.pos.y), Vector3(goal.x, 0.0, goal.y)])
	else:
		b.path = nav.find_path(b.pos, goal)
	b.path_i = 1 if b.path.size() > 1 else b.path.size()
	b.stuck = 0


func _fire(b: SimBody, target: SimBody) -> void:
	var d := b.def
	b.reload = _reload_steps(d)
	b.attack_tick = tick
	var at := nearest_part(target, b.pos)
	var to := at - b.pos
	if to.length_squared() > 0.0001:
		b.facing = to.angle()
	if d.flight > 0.0:
		events.append([EV_LOB, b.id, b.pos, at, d.flight])
		_shots.append([tick + roundi(d.flight / SimDefs.TICK), b.id, b.gang, 0, d.damage, b.pos, false, 0.0, at, b.kind])
		return
	var amount := _worth(d, target.def)
	if d.shot_speed <= 0.0:
		# A blow lands at the end of this step, when everyone has acted: two
		# who strike each other in the same step both hit.
		events.append([EV_FIRE, b.id, target.id, 0.0])
		_shots.append([tick, b.id, b.gang, target.id, amount, b.pos, d.glances, d.brakes])
		return
	var flight_ticks := maxi(1, roundi(to.length() / d.shot_speed / SimDefs.TICK))
	events.append([EV_FIRE, b.id, target.id, float(flight_ticks) * SimDefs.TICK])
	_shots.append([tick + flight_ticks, b.id, b.gang, target.id, amount, b.pos, d.glances, d.brakes])


## What a hit of one kind takes from another.
func _worth(d: SimUnitDef, of: SimUnitDef) -> float:
	var amount := d.damage
	if of.light:
		amount *= d.vs_light
	if of.structure:
		amount *= d.vs_structure
	return amount


## Steps until a troop of this kind may fire again. Counted in whole steps,
## varied by RELOAD_SPREAD and rounded up or down by chance, so that the
## average is exactly the time of its kind.
func _reload_steps(d: SimUnitDef) -> int:
	var spread := rng.randf_range(1.0 - SimDefs.RELOAD_SPREAD, 1.0 + SimDefs.RELOAD_SPREAD)
	return maxi(1, floori(d.cooldown / SimDefs.TICK * spread + rng.randf()))


func _tick_shots() -> void:
	if _shots.is_empty():
		return
	var keep: Array = []
	for s: Array in _shots:
		if int(s[0]) > tick:
			keep.append(s)
			continue
		if int(s[3]) == 0:
			_burst(s)
			continue
		var target: SimBody = _by_id.get(int(s[3]))
		if target != null and not target.dead:
			_damage(target, float(s[4]), int(s[1]), int(s[2]), s[5], bool(s[6]), float(s[7]))
	_shots = keep


## A lobbed shot comes down: everybody hostile whose hull is close enough is
## hit in full, whoever has got away in time is not.
func _burst(shot: Array) -> void:
	var at: Vector2 = shot[8]
	var d := SimDefs.unit(int(shot[9]))
	var by := int(shot[2])
	events.append([EV_IMPACT, at, d.splash, by])
	var hit: Array[SimBody] = []
	for b in bodies:
		if not b.dead and not b.def.flies and not friends(b.gang, by) and gap(b, at) <= d.splash:
			hit.append(b)
	var part := minf(1.0, d.crowd / float(hit.size())) if d.crowd > 0.0 and not hit.is_empty() else 1.0
	for b in hit:
		_damage(b, _worth(d, b.def) * part, int(shot[1]), by, at)


func _damage(target: SimBody, amount: float, attacker_id: int, attacker_gang: int, from: Vector2, glances: bool = false, brakes: float = 0.0) -> void:
	var how := HIT_PLAIN
	if glances and covered(target, from):
		how = HIT_GLANCED
		amount *= 1.0 - target.def.plate
	elif brakes > 0.0 and target.def.charge > 0.0:
		if target.charging:
			how = HIT_BRAKED
		target.braked_until = tick + roundi(brakes / SimDefs.TICK)
	target.hp -= amount
	target.hit_tick = tick
	events.append([EV_HIT, target.id, amount, attacker_id, how])
	var shooter: SimBody = _by_id.get(attacker_id)
	if shooter != null:
		shooter.seen |= target.side
		shooter.shown_to |= target.side
		shooter.shown_until = tick + roundi(SimDefs.SHOWN_SECONDS / SimDefs.TICK)
	if target.hp <= 0.0 and not target.dead:
		target.dead = true
		events.append([EV_DEFEATED, target.id, from, attacker_gang])
	elif shooter != null and not shooter.dead:
		_call_for_help(target, attacker_id)


## Whoever stands guard nearby and has nothing to do turns on the attacker,
## the one that has been hit first of all.
func _call_for_help(b: SimBody, attacker_id: int) -> void:
	var x0 := clampi(int((b.pos.x - HELP - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
	var x1 := clampi(int((b.pos.x + HELP - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
	var z0 := clampi(int((b.pos.y - HELP - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
	var z1 := clampi(int((b.pos.y + HELP - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var cell: Array = _grid[cz * _grid_w + cx]
			for o: SimBody in cell:
				if o.side == b.side and o.order == ORDER_IDLE and o.target_id == 0 and not o.dead and o.def.damage > 0.0 and tick >= o.ignore_until and o.pos.distance_squared_to(b.pos) <= HELP * HELP:
					o.target_id = attacker_id


## Whether a body turns a plate towards a place.
func covered(b: SimBody, from: Vector2) -> bool:
	if b.def.plate <= 0.0:
		return false
	var to := from - b.pos
	return to.length_squared() > 0.0001 and Vector2.from_angle(b.facing).dot(to.normalized()) >= PLATE_SIDE


func _move(b: SimBody) -> void:
	var d := b.def
	if d.speed <= 0.0 or tick < b.stunned_until:
		b.moving = false
		return
	var p := b.pos
	var walking := b.path_i < b.path.size()
	var intended := 0.0
	if walking:
		var step := (d.charge_speed if b.charging else d.speed) * SimDefs.TICK
		if d.vehicle:
			if gangs[b.gang].turbo_left > 0.0:
				step *= SimDefs.TURBO_FACTOR
		elif not d.flies and _on_a_hostile_wall(b):
			step *= SimDefs.CLIMB
		intended = step
		var heading := Vector2.ZERO
		while step > 0.0001 and b.path_i < b.path.size():
			var wp3 := b.path[b.path_i]
			var to := Vector2(wp3.x - p.x, wp3.z - p.y)
			var dist := to.length()
			if dist <= step:
				p = Vector2(wp3.x, wp3.z)
				step -= dist
				b.path_i += 1
				if dist > 0.001:
					heading = to
			else:
				p += to * (step / dist)
				heading = to
				step = 0.0
		if heading.length_squared() > 0.0001 and tick - b.attack_tick > 4:
			b.facing = heading.angle()

	# Soft collisions: overlapping bodies push each other apart. Whoever does
	# not get ahead on its way steps aside for the one in front, first to its
	# right: two that meet head-on would push each other back for ever.
	var push := Vector2.ZERO
	var held_up := walking and not b.chasing and b.stuck > 2
	var ahead := _heading(b) if held_up else Vector2.ZERO
	var in_front := false
	var r := d.radius + 2.6
	var x0 := clampi(int((p.x - r - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
	var x1 := clampi(int((p.x + r - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
	var z0 := clampi(int((p.y - r - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
	var z1 := clampi(int((p.y + r - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var cell: Array = _grid[cz * _grid_w + cx]
			for o: SimBody in cell:
				if o == b or o.dead or o.def.flies != d.flies or o.def.structure:
					continue
				var rr := d.radius + o.def.radius
				var off := p - o.pos
				var d2 := off.length_squared()
				if d2 >= rr * rr:
					continue
				var dist := sqrt(d2)
				if dist < 0.001:
					var a := float(b.id) * 2.399963
					off = Vector2(cos(a), sin(a))
					dist = 1.0
				push += off / dist * (rr - dist) * 0.5
				in_front = in_front or off.dot(ahead) < 0.0
	if push != Vector2.ZERO:
		p += push * SEPARATION
	if in_front:
		p -= ahead.orthogonal() * d.speed * SimDefs.TICK * (ASIDE if b.stuck <= 10 else -ASIDE)
	if d.flies:
		b.pos = map.hold_in(p)
		b.moving = walking and b.pos.distance_to(b.prev_pos) > 0.02
		if walking and b.path_i >= b.path.size():
			_arrive(b)
		return
	# Flag poles stand in the way, too: troops walk around them.
	var pole := d.radius * 0.6 + SimDefs.FLAG_POLE_RADIUS
	for s in sectors:
		var off := p - s.flag
		var d2 := off.length_squared()
		if d2 < pole * pole:
			if d2 < 0.0001:
				off = Vector2.from_angle(float(b.id) * 2.399963)
				d2 = 1.0
			off *= pole / sqrt(d2)
			p = s.flag + off
			if walking:
				p = _round_the_pole(b, s.flag, off, pole, intended - p.distance_to(b.pos))
			break
	# And so do towers.
	for o in _towers:
		var off := p - o.pos
		var d2 := off.length_squared()
		var wide := d.radius * 0.8 + o.def.radius
		if d2 < wide * wide:
			if d2 < 0.0001:
				off = Vector2.from_angle(float(b.id) * 2.399963)
				d2 = 1.0
			off *= wide / sqrt(d2)
			p = o.pos + off
			if walking:
				p = _round_the_pole(b, o.pos, off, wide, intended - p.distance_to(b.pos))
			break
	if d.vehicle:
		for o in _walls:
			if o.side != b.side and tick >= o.stunned_until:
				p = _before_the_wall(b, o, p)

	if p != b.pos:
		# In the open the new place is fine as it is. Only close to walls the
		# navigation mesh has to say where the body may stand.
		b.pos = p if map.is_open(p) else nav.snap(p)

	var actual := b.pos.distance_to(b.prev_pos)
	b.moving = walking and actual > 0.02

	if walking:
		if b.path_i >= b.path.size():
			_arrive(b)
		elif actual < intended * 0.25:
			b.stuck += 1
			if b.stuck >= 6:
				var last := b.path[b.path.size() - 1]
				var left := b.pos.distance_to(Vector2(last.x, last.z))
				if not b.chasing and left < 5.0:
					_arrive(b)  # Close enough, the spot is taken.
				elif b.stuck >= 20:
					b.repaths += 1
					if b.repaths > 3 and not b.chasing:
						_arrive(b)
					else:
						_path_to(b, Vector2(last.x, last.z))
		else:
			b.stuck = maxi(0, b.stuck - 2)


## Whether a body on foot is climbing over a hostile wall.
func _on_a_hostile_wall(b: SimBody) -> bool:
	for o in _walls:
		if o.side != b.side and tick >= o.stunned_until and gap(o, b.pos) < b.def.radius * 0.6:
			return true
	return false


## The place a vehicle gets to when it wants to go to `p` and a hostile wall
## is in the way: it stays on the side it has come from.
func _before_the_wall(b: SimBody, wall: SimBody, p: Vector2) -> Vector2:
	var ahead := Vector2.from_angle(wall.facing)
	var off := p - wall.pos
	if absf(off.dot(ahead.orthogonal())) > wall.half + b.def.radius:
		return p
	var room := wall.def.radius + b.def.radius * 0.8
	var before := (b.pos - wall.pos).dot(ahead)
	var side := 1.0 if before > 0.0 or (before == 0.0 and b.id % 2 == 0) else -1.0
	var after := off.dot(ahead)
	if after * side >= room:
		return p
	b.blocked_by = wall.id
	return p + ahead * (side * room - after)


## A walking troop that touches the pole of a flag at `off` uses up the rest
## of its step along the circle around it, on the shorter side. Corners of
## its way that lie at the pole itself are done with; if the goal is one of
## them, the troop has arrived.
func _round_the_pole(b: SimBody, flag: Vector2, off: Vector2, pole: float, rest: float) -> Vector2:
	var next := Vector2.ZERO
	while b.path_i < b.path.size():
		next = Vector2(b.path[b.path_i].x, b.path[b.path_i].z)
		if next.distance_squared_to(flag) > pole * pole + 0.01:
			break
		b.path_i += 1
	if b.path_i >= b.path.size() or rest <= 0.0:
		return flag + off
	var side := 1.0 if off.cross(next - flag) >= 0.0 else -1.0
	return flag + off.rotated(side * rest / pole)


func _arrive(b: SimBody) -> void:
	b.path = PackedVector3Array()
	b.path_i = 0
	b.stuck = 0
	if b.chasing:
		return  # The chase logic decides what happens next.
	if b.order == ORDER_MOVE or b.order == ORDER_ATTACK_MOVE:
		_set_idle(b)


func _remove_dead() -> void:
	var any := false
	for b in bodies:
		if b.dead:
			any = true
			break
	if not any:
		return
	var alive: Array[SimBody] = []
	for b in bodies:
		if b.dead:
			gangs[b.gang].used_slots = maxf(0.0, gangs[b.gang].used_slots - b.def.slots)
			_by_id.erase(b.id)
		else:
			alive.append(b)
	bodies = alive


# --- Flags -----------------------------------------------------------------------

func _tick_flags() -> void:
	var r := SimDefs.CAPTURE_RADIUS
	for s in sectors:
		# Which sides stand in the flag area, and how fast do they capture?
		var owner_team := gangs[s.owner].team if s.owner != SimDefs.NEUTRAL else SimDefs.NEUTRAL
		var present_gang := SimDefs.NEUTRAL
		var present_rate := 0.0
		var side_count := 0
		var owner_present := false
		var x0 := clampi(int((s.flag.x - r - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
		var x1 := clampi(int((s.flag.x + r - _grid_ox) / GRID_CELL), 0, _grid_w - 1)
		var z0 := clampi(int((s.flag.y - r - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
		var z1 := clampi(int((s.flag.y + r - _grid_oz) / GRID_CELL), 0, _grid_h - 1)
		var seen := 0  # Bit set of teams in the area.
		for cz in range(z0, z1 + 1):
			for cx in range(x0, x1 + 1):
				var cell: Array = _grid[cz * _grid_w + cx]
				for o: SimBody in cell:
					if o.dead or o.def.capture <= 0.0:
						continue
					if o.pos.distance_squared_to(s.flag) > r * r:
						continue
					var team := gangs[o.gang].team
					var bit := 1 << team
					if seen & bit == 0:
						seen |= bit
						side_count += 1
					if team == owner_team:
						owner_present = true
						continue
					present_rate = maxf(present_rate, o.def.capture)
					# Of a team the sector goes to whoever began, or else to the
					# first of them in the row of gangs.
					if present_gang == SimDefs.NEUTRAL or o.gang == s.cap_gang or (present_gang != s.cap_gang and o.gang < present_gang):
						present_gang = o.gang

		s.contested = side_count > 1
		var is_hq := s.home_of != SimDefs.NEUTRAL and s.owner == s.home_of
		var decay := SimDefs.HQ_CAPTURE_DECAY if is_hq else SimDefs.CAPTURE_DECAY

		if side_count == 1 and not owner_present:
			# One foreign side alone at the flag: the bar fills.
			if s.cap_gang != present_gang:
				if not friends(s.cap_gang, present_gang):
					s.cap_progress = 0.0
				s.cap_gang = present_gang
			if s.cap_progress <= 0.0:
				events.append([EV_CAPTURE_STARTED, s.id, present_gang])
				if is_hq:
					var defender := gangs[s.owner]
					if tick - defender.last_alarm_tick > 100:
						defender.last_alarm_tick = tick
						events.append([EV_HQ_ALARM, s.owner])
			var rate := present_rate
			if s.owner != SimDefs.NEUTRAL and not s.supplied:
				rate *= SimDefs.UNSUPPLIED_CAPTURE_FACTOR
			s.cap_progress += SimDefs.TICK * rate
			if s.cap_progress >= s.cap_needed - 0.0001:
				_capture(s, present_gang)
		elif s.cap_progress > 0.0:
			if side_count > 1 and not is_hq:
				pass  # Both sides at the flag: the bar rests.
			else:
				s.cap_progress = maxf(0.0, s.cap_progress - SimDefs.TICK * decay)
				if s.cap_progress <= 0.0:
					s.cap_gang = SimDefs.NEUTRAL


func _capture(s: SimSector, by: int) -> void:
	var old := s.owner
	s.cap_progress = 0.0
	s.cap_gang = SimDefs.NEUTRAL
	if s.home_of != SimDefs.NEUTRAL and old == s.home_of:
		_lose_life(gangs[old], by)
	else:
		s.owner = by
		events.append([EV_CAPTURED, s.id, by, old])
	_supply_dirty = true
	_levels_dirty = true


func _lose_life(g: SimGang, by: int) -> void:
	g.falls += 1
	if by != SimDefs.NEUTRAL:
		gangs[by].been_out = true
	if g.falls < hq_lives:
		_throw_out(g, by)
	else:
		_eliminate(g, by)


## A headquarters with lives left: whoever does not belong into the home
## sector flies out of it, and a few of the gang hop out of the door. So a
## siege costs the attacker what he brought along, and the gang gets a chance
## to come back.
func _throw_out(g: SimGang, by: int) -> void:
	var home := sectors[g.home_sector]
	events.append([EV_THROWN_OUT, g.id, by, hq_lives - g.falls])
	for b in bodies:
		if not b.dead and not friends(b.gang, g.id) and map.sector_at(b.pos) == home.id:
			b.dead = true
			events.append([EV_DEFEATED, b.id, home.flag, g.id])
	var room := int(floor((SimDefs.TROOP_CAP - g.used_slots) / SimDefs.unit(SimDefs.UNIT_RABAUKEN).slots + 0.001))
	var fresh := mini(SimDefs.THROW_OUT_FRESH, room)
	for i in fresh:
		_spawn(g, SimDefs.UNIT_RABAUKEN, home.id, i, fresh)


func _eliminate(g: SimGang, by: int) -> void:
	g.alive = false
	g.siege_left = 0.0
	# The sectors of a fallen gang turn neutral. They do not go to the
	# conqueror, so beating the weakest does not reward the strongest.
	for s in sectors:
		if s.owner == g.id:
			s.owner = SimDefs.NEUTRAL
			s.supplied = false
			s.cap_progress = 0.0
			s.cap_gang = SimDefs.NEUTRAL
			s.cap_needed = SimDefs.CAPTURE_SECONDS
			events.append([EV_CAPTURED, s.id, SimDefs.NEUTRAL, g.id])
	for b in bodies:
		if b.gang == g.id and not b.dead:
			b.dead = true
			events.append([EV_DEFEATED, b.id, sectors[g.home_sector].flag, by])
	events.append([EV_ELIMINATED, g.id, by])
	_remove_dead()
	# The match goes on while more than one side has a headquarters.
	var last := SimDefs.NEUTRAL
	for other in gangs:
		if not other.alive:
			continue
		if last == SimDefs.NEUTRAL:
			last = other.id
		elif not friends(other.id, last):
			return
	_end(last, END_HQ if by != SimDefs.NEUTRAL else END_SIEGE)


# --- Sieges ------------------------------------------------------------------------

func _tick_sieges() -> void:
	for g in gangs:
		if phase == PHASE_ENDED:
			return
		g.been_out = g.been_out or g.owned_count > 1
		if not besieged(g):
			if g.siege_left > 0.0:
				g.siege_left = 0.0
				events.append([EV_SIEGE, g.id, false])
			continue
		if g.siege_left <= 0.0:
			g.siege_left = SimDefs.SIEGE_SECONDS
			events.append([EV_SIEGE, g.id, true])
			continue
		g.siege_left -= SimDefs.TICK
		if g.siege_left <= 0.0001:
			# It goes on: the next life is due as long as nobody breaks out.
			g.siege_left = SimDefs.SIEGE_SECONDS
			_lose_life(g, SimDefs.NEUTRAL)
			_supply_dirty = true
			_levels_dirty = true


# --- Clock -----------------------------------------------------------------------

func _tick_clock() -> void:
	if phase == PHASE_RUNNING and time >= SimDefs.MATCH_SECONDS - 0.0001:
		if leader() != SimDefs.NEUTRAL:
			_end(leader(), END_TIME)
		else:
			phase = PHASE_OVERTIME
			overtime_left = SimDefs.OVERTIME_SECONDS
			events.append([EV_OVERTIME])
	elif phase == PHASE_OVERTIME:
		# Whoever takes the lead wins. Taking just any flag is not enough:
		# with three or four gangs the weakest could win by that.
		overtime_left -= SimDefs.TICK
		if leader() != SimDefs.NEUTRAL:
			_end(leader(), END_SUDDEN_DEATH)
		elif overtime_left <= 0.0:
			_end(SimDefs.NEUTRAL, END_DRAW)


func _end(p_winner: int, reason: int) -> void:
	if phase == PHASE_ENDED:
		return
	phase = PHASE_ENDED
	winner = p_winner
	end_reason = reason
	events.append([EV_MATCH_END, p_winner, reason])
