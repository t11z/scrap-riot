class_name Lesson
extends RefCounted
## What the tutorial teaches, step by step (Tutorial shows it). It only looks
## at the rules and at how many troops are picked. So it goes on however
## somebody gets there: with the mouse, over the small map, or in another
## order than meant.
##
## It is played with the rules of the little riot, which most will go on with.
##
## The story: the Crumb Thief has the flea market, and a tyre fort behind it.
## Taking the market cuts the fort off from his headquarters. Then he does
## the same: he steals the press that supplies the market.

signal passed(step: int)
signal began(step: int)

enum { PICK, GO, HOLD, SLOT, BUILD, MARKET, CUT, GUARD, THEIRS, STORM }
## Every step has a text TUTOR_NAME.
const NAMES: Array[String] = ["PICK", "GO", "HOLD", "SLOT", "BUILD", "MARKET", "CUT", "GUARD", "THEIRS", "STORM"]
## What such a match is played with, as options of MatchScene.
const MATCH := {"map": "duel_yard", "gang": 0, "level": "easy", "lives": 1, "build": 10.0, "size": "small"}
## A step stays up for so long at least, and after it there is a moment to
## be glad about it.
const LEAST := 1.2
const BREATH := 1.0
## Nothing has to be done about what CUT says, only read.
const READ := 8.0
## An order that ends this close to a flag is meant for it.
const NEAR := 12.0

var world: SimWorld
var gang: int = 0
var other: int = 1
var partner := AiPractice.new()
var step: int = PICK
## The sectors it is about: the press at home, the flea market, the fort
## behind it that only the market supplies, and the press and the
## headquarters of the other side.
var press: int = -1
var market: int = -1
var branch: int = -1
var their_press: int = -1
var their_home: int = -1

var _age := 0.0
var _rest := 0.0
var _ok := false


## Before the first step of the rules has run or right after it.
func setup(p_world: SimWorld, p_gang: int) -> void:
	world = p_world
	gang = p_gang
	other = (gang + 1) % world.gangs.size()
	their_home = world.gangs[other].home_sector
	press = _next_to(world.gangs[gang].home_sector, SimDefs.DOCTRINE_MASSE)
	their_press = _next_to(their_home, SimDefs.DOCTRINE_MASSE)
	market = _next_to(press, SimDefs.SECTOR_MARKET)
	for n in world.sectors[market].neighbors:
		var s := world.sectors[n]
		if s.type == SimDefs.DOCTRINE_FESTUNG and (branch < 0 or s.flag.distance_to(world.sectors[their_home].flag) < world.sectors[branch].flag.distance_to(world.sectors[their_home].flag)):
			branch = n
	HeadStart.give(world, other, "%d,%d,%d" % [their_press, market, branch])
	partner.setup(other, world.match_seed)
	# On the other side of the yard than the fort, out of everybody's way, and
	# as far from the press as from the market.
	var from := world.sectors[press].flag
	var way := world.sectors[market].flag - from
	partner.hideout = from + way * 0.3 - way.normalized().orthogonal() * signf(way.normalized().orthogonal().dot(world.sectors[branch].flag)) * 45.0


func _next_to(sector: int, type: int) -> int:
	for n in world.sectors[sector].neighbors:
		if world.sectors[n].type == type:
			return n
	return -1


## Called with every picture: `picked` troops are picked right now.
func look(picked: int, delta: float) -> void:
	if step > STORM:
		return
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			_go_on()
		return
	_age += delta
	_ok = _done(picked)
	if _ok and _age >= LEAST:
		_rest = BREATH
		passed.emit(step)


## Whether what was asked for is done and the next step has not begun yet.
func resting() -> bool:
	return _rest > 0.0 or _ok


func _go_on() -> void:
	step += 1
	# What has been done on the way needs no word any more.
	while step < STORM and step != CUT and _done(0):
		passed.emit(step)
		step += 1
	_age = 0.0
	_ok = false
	# While she explains, the thieves set out. Whoever of them is left after
	# the raid goes back into hiding.
	if step == CUT:
		partner.loot = press
	elif step > GUARD:
		partner.loot = -1
	if step <= STORM:
		began.emit(step)


func _done(picked: int) -> bool:
	var g := world.gangs[gang]
	match step:
		PICK:
			return picked >= 2 or under_way(press)
		GO:
			return under_way(press) or holds(press)
		HOLD:
			return holds(press)
		SLOT:
			return new_kind() >= 0
		BUILD:
			return g.build_kind != SimDefs.UNIT_RABAUKEN or new_kind() < 0
		MARKET:
			return holds(market)
		CUT:
			return _age >= READ or thief_near()
		GUARD:
			return holds(press) and not thief_near() and (partner.alive(world).is_empty() or _age > 30.0)
		THEIRS:
			return holds(their_press)
	return world.phase == SimWorld.PHASE_ENDED


func holds(sector: int) -> bool:
	return world.sectors[sector].owner == gang


## The slot a doctrine would go into next, or -1 when both are filled.
func free_slot() -> int:
	return world.gangs[gang].slots.find(SimDefs.DOCTRINE_NONE)


## The first troop a doctrine has brought, or -1.
func new_kind() -> int:
	for kind in SimDefs.kinds_in_play(world.doctrines):
		if kind != SimDefs.UNIT_RABAUKEN and not SimDefs.unit(kind).structure and world.unit_available(world.gangs[gang], kind):
			return kind
	return -1


## Whether some troop is at the flag of a sector or on its way there. Whoever
## has stopped short of it is neither: he has to be sent once more.
func under_way(sector: int) -> bool:
	var flag := world.sectors[sector].flag
	for b in world.bodies:
		if b.gang == gang and not b.def.structure and not b.dead:
			if b.pos.distance_to(flag) < SimDefs.CAPTURE_RADIUS or b.order != SimWorld.ORDER_IDLE and b.order_pos.distance_to(flag) < NEAR:
				return true
	return false


## Whether a thief can be seen from the press.
func thief_near() -> bool:
	return partner.alive(world).any(func(b: SimBody) -> bool: return b.pos.distance_to(world.sectors[press].flag) < SimDefs.FLAG_SIGHT)
