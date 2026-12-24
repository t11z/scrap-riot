class_name SimDefs
extends RefCounted
## Static rule data for Scrap Riot. Everything the simulation needs to know
## about timing, doctrines and units lives here, so balancing never touches
## simulation logic. Source of truth: the game design doc.

# --- Timing -----------------------------------------------------------------

## Seconds per simulation step. The simulation runs at a fixed 10 Hz because
## it has to stay cheap in the single-threaded web export; the view
## interpolates between steps.
const TICK := 0.1
const TICKS_PER_SECOND := 10

const MATCH_SECONDS := 900.0
const OVERTIME_SECONDS := 120.0

# --- Production -------------------------------------------------------------

## Identical for every gang, regardless of territory.
const BUILD_SECONDS := 20.0
const TROOP_CAP := 12.0
const START_TROOPS := 3

# --- Fights -----------------------------------------------------------------

## Part by which the time between two shots of a troop varies around the
## value of its kind. A line of troops then does not fire as one, and the
## seed of a match shapes its fights. The average stays the value itself.
const RELOAD_SPREAD := 0.1

# --- Pointing at places -------------------------------------------------------

## A gang may point at this many places in so many seconds.
const PINGS_AT_ONCE := 3
const PING_SECONDS := 4.0

# --- Doctrines --------------------------------------------------------------

const DOCTRINE_NONE := -1
const DOCTRINE_MASSE := 0
const DOCTRINE_MOBIL := 1
const DOCTRINE_TECHNIK := 2
const DOCTRINE_SICHT := 3
const DOCTRINE_FESTUNG := 4
const DOCTRINE_COUNT := 5

## Ring order of the counter wheel: every doctrine beats the next two entries
## and loses to the previous two.
const DOCTRINE_KEYS: Array[StringName] = [&"masse", &"mobil", &"technik", &"sicht", &"festung"]

const SLOT_COUNT := 2
const SLOT_SWITCH_LOCK := 30.0
const MAX_DOCTRINE_LEVEL := 3

## Doctrines that already have units in this build. Slots only offer these.
const PLAYABLE_DOCTRINES: Array[int] = [DOCTRINE_MASSE, DOCTRINE_MOBIL, DOCTRINE_TECHNIK, DOCTRINE_SICHT, DOCTRINE_FESTUNG]

# --- Sectors and flags ------------------------------------------------------

## Sector type of a home sector that holds a headquarters.
const SECTOR_HOME := -1
## Sector type of the flea market, the joker: it builds nothing by itself, but
## it raises every doctrine of the gang by one level, as long as the gang has a
## building of that doctrine at all.
const SECTOR_MARKET := DOCTRINE_COUNT
## Sector type of a building whose doctrine is not played in this match: it is
## boarded up. It counts like any other sector and gives nothing else.
const SECTOR_CLOSED := DOCTRINE_COUNT + 1

const CAPTURE_SECONDS := 5.0
const HQ_CAPTURE_SECONDS := 15.0
## How often a headquarters has to be overrun until its gang is out. While it
## has lives left, the gang throws everybody out of its home sector who does
## not belong there, and so many Rabauken hop out at once. With a single life
## one lucky rush decided a match after some four minutes; with three, most
## matches between equals went on until the time was up. The Rabauken decide
## how well a gang comes back from it, above all one that holds its ground
## better than it wins it.
const HQ_LIVES := 2
const THROW_OUT_FRESH := 4
## The siege: whoever holds nothing but his headquarters for so long loses a
## life. Without it the best thing to do with more lives than the others would
## be to go home and sit on them until the time is up. Nobody is besieged who
## has not been out yet: he is not driven back, he has only not begun.
const SIEGE_SECONDS := 60.0
## Bodies walk around a flag pole and the tyre it stands in.
const FLAG_POLE_RADIUS := 1.1
const CAPTURE_RADIUS := 7.0
## An unsupplied sector is taken twice as fast.
const UNSUPPLIED_CAPTURE_FACTOR := 2.0
## Capture progress drains at this rate when the capturing gang has left.
const CAPTURE_DECAY := 1.0
## A headquarters must be held without interruption: any break drains fast.
const HQ_CAPTURE_DECAY := 5.0

# --- Gangs ------------------------------------------------------------------

const NEUTRAL := -1

# --- Units ------------------------------------------------------------------

const UNIT_RABAUKEN := 0
const UNIT_BLECHKARREN := 1
const UNIT_DOSENWERFER := 2
const UNIT_BUGGY := 3
const UNIT_ROLLBRETT := 4
const UNIT_STOERSENDER := 5
const UNIT_MAGNETKRAN := 6
const UNIT_DROHNE := 7
const UNIT_KATAPULT := 8
const UNIT_REIFENWALL := 9
const UNIT_TOASTERTURM := 10
const UNIT_COUNT := 11

const UNIT_KEYS: Array[StringName] = [
	&"rabauken", &"blechkarren", &"dosenwerfer", &"buggy", &"rollbrett", &"stoersender",
	&"magnetkran", &"drohne", &"katapult", &"reifenwall", &"toasterturm",
]

# --- Buildings --------------------------------------------------------------

## Buildings a gang can plan ahead.
const SITES := 3
## A wall goes into the passage that is this close to the place pointed at.
const GATE_REACH := 9.0
## Room between buildings, hull to hull, so that every troop gets through.
const SITE_GAP := 4.6
const SITE_FROM_FLAG := 4.0
const SITE_FROM_SPAWN := 3.5
const SITE_FROM_GATE := 3.0
## Pace of troops on foot while they climb over a hostile wall.
const CLIMB := 0.4

# --- Sight ------------------------------------------------------------------

## Whether troops of the others are hidden where nobody looks.
const FOG := true
## How far a supplied sector and a headquarters see, from their flags.
const FLAG_SIGHT := 26.0
const HOME_SIGHT := 34.0
## Doctrine Sicht lets the whole gang see farther.
const SICHT_FACTOR := 1.25
## Hostile eyes see no farther than this into the noise of a jammer or out of
## it, and hostile weapons lose a part of their range in there.
const JAM_SIGHT := 8.0
const JAM_RANGE := 0.6
## Whoever hits somebody is seen by that side for a moment, long enough for
## a catapult that keeps firing to stay in sight.
const SHOWN_SECONDS := 3.5

# --- Abilities --------------------------------------------------------------

## Seconds until an ability can be used again.
const ABILITY_SECONDS := 60.0
const MARK_SECONDS := 10.0
const TURBO_SECONDS := 6.0
const TURBO_FACTOR := 1.6
const SHORT_SECONDS := 5.0
const SHORT_RADIUS := 13.0
## Part of its health that Flickschuster gives back to a body every second.
const MEND_PER_SECOND := 0.02

static var _units: Array[SimUnitDef] = []


static func beats(a: int, b: int) -> bool:
	if a < 0 or b < 0:
		return false
	var d := (b - a + DOCTRINE_COUNT) % DOCTRINE_COUNT
	return d == 1 or d == 2


static func unit(kind: int) -> SimUnitDef:
	if _units.is_empty():
		_build_units()
	return _units[kind]


## Kinds a gang can get with the doctrines that are in play.
static func kinds_in_play(doctrines: Array[int] = PLAYABLE_DOCTRINES) -> Array[int]:
	var out: Array[int] = []
	for d in units():
		if d.doctrine == DOCTRINE_NONE or d.doctrine in doctrines:
			out.append(d.kind)
	return out


## Kinds of troops that beat this one at equal cost.
static func beaten_by(kind: int) -> Array[int]:
	var out: Array[int] = []
	for d in units():
		if kind in d.strong:
			out.append(d.kind)
	return out


static func units() -> Array[SimUnitDef]:
	if _units.is_empty():
		_build_units()
	return _units


static func _build_units() -> void:
	_units.clear()

	# The three kinds of troops that take part in this build form a ring: at
	# equal cost carts run down Rabauken, Rabauken outlast can throwers, and
	# cans stop carts. It has to hold where fights happen in a match, not only
	# on open ground: against troops that hold their place, one pair after the
	# other, between the walls of the yard. tools/skirmishes.gd prints what is
	# left in each case, and a test watches over it.

	# Rabauken: the base troop. A squad of three with slingshots, medium in
	# everything, always available.
	var r := SimUnitDef.new()
	r.kind = UNIT_RABAUKEN
	r.name_key = &"UNIT_RABAUKEN"
	r.hp = 100.0
	r.speed = 6.0
	r.weapon_range = 10.0
	r.damage = 10.0
	r.cooldown = 1.0
	r.shot_speed = 40.0
	r.radius = 1.5
	r.acquire = 14.0
	r.figures = 3
	r.glances = true
	_units.append(r)

	# Masse, level 1. Shopping cart rammers: many bodies, little health each.
	# Two bodies per build cycle, half a troop slot each. Whoever has to get
	# close needs help on the way: most of a stone's force glances off the
	# sheet metal in front, and on the last metres a cart goes at twice its
	# pace. Cans do not glance off, and they take its run away: that is what
	# they are for. The blow itself is a light one. Harder ones win no more
	# fights than they should, but end them so fast that nobody can come to
	# help, and then whoever is ahead stays ahead for the rest of the match.
	var c := SimUnitDef.new()
	c.kind = UNIT_BLECHKARREN
	c.name_key = &"UNIT_BLECHKARREN"
	c.doctrine = DOCTRINE_MASSE
	c.level = 1
	c.hp = 50.0
	c.speed = 5.5
	c.weapon_range = 1.5
	c.damage = 4.5
	c.cooldown = 0.5
	c.slots = 0.5
	c.batch = 2
	c.light = true
	c.vehicle = true
	c.sight = 18.0
	c.plate = 0.6
	c.charge = 10.0
	c.charge_speed = 11.0
	c.radius = 1.2
	c.acquire = 12.0
	_units.append(c)

	# Masse, level 2. Cheap ranged thrower, two per build cycle. Cans get
	# between the wheels: more damage to light vehicles, and no charge.
	var d := SimUnitDef.new()
	d.kind = UNIT_DOSENWERFER
	d.name_key = &"UNIT_DOSENWERFER"
	d.doctrine = DOCTRINE_MASSE
	d.level = 2
	d.hp = 40.0
	d.speed = 6.0
	d.weapon_range = 12.0
	d.damage = 5.0
	d.vs_light = 1.7
	d.brakes = 1.5
	d.cooldown = 1.0
	d.shot_speed = 26.0
	d.slots = 0.5
	d.batch = 2
	d.radius = 1.0
	d.acquire = 15.0
	_units.append(d)

	_build_doctrine_units()

	for v: SimUnitDef in _units:
		assert(v.kind == _units.find(v))


## The kinds of the other four doctrines. Each doctrine beats the next two in
## the ring at equal cost, and that follows from what its troops can do.
static func _build_doctrine_units() -> void:
	# Mobilitaet: faster than a lobbed shot, and gone before a slow machine
	# has turned round. In an open brawl it runs out of health.
	var b := _new_unit(UNIT_BUGGY, &"UNIT_BUGGY", DOCTRINE_MOBIL, 1)
	b.hp = 115.0
	b.speed = 14.0
	b.weapon_range = 7.0
	b.damage = 8.0
	b.cooldown = 0.5
	b.shot_speed = 45.0
	# Many small nuts and bolts, no better against a shield than stones.
	b.glances = true
	b.light = true
	b.vehicle = true
	b.radius = 1.5
	b.acquire = 14.0
	b.sight = 24.0

	var k := _new_unit(UNIT_ROLLBRETT, &"UNIT_ROLLBRETT", DOCTRINE_MOBIL, 2)
	k.hp = 80.0
	k.speed = 13.0
	k.weapon_range = 1.5
	k.damage = 6.0
	k.cooldown = 0.5
	k.light = true
	k.vehicle = true
	k.capture = 2.0
	k.radius = 1.4
	k.acquire = 12.0
	k.sight = 20.0
	k.figures = 3

	# Technik: few, dear and slow. The jammer takes the sight from everybody
	# hostile around it and a good part of their range; the crane tears down
	# what others only scratch, and hits small quick things badly.
	var s := _new_unit(UNIT_STOERSENDER, &"UNIT_STOERSENDER", DOCTRINE_TECHNIK, 2)
	s.hp = 80.0
	s.speed = 5.0
	s.weapon_range = 8.0
	s.damage = 5.0
	s.cooldown = 1.0
	s.vehicle = true
	s.machine = true
	s.jam = 20.0
	s.radius = 1.7
	s.acquire = 12.0
	s.sight = 20.0

	var m := _new_unit(UNIT_MAGNETKRAN, &"UNIT_MAGNETKRAN", DOCTRINE_TECHNIK, 1)
	m.hp = 520.0
	m.speed = 4.5
	m.weapon_range = 6.0
	m.damage = 45.0
	m.cooldown = 3.0
	m.setup = true
	m.slots = 2.0
	m.cycles = 2
	m.vs_structure = 4.4
	m.vs_light = 0.22
	m.vehicle = true
	m.machine = true
	m.siege = true
	m.radius = 2.2
	m.acquire = 12.0
	m.sight = 18.0

	# Sicht: sees first and hits first. The shot of the catapult takes its
	# time and lands where the target stood, so it is made for what comes
	# slowly and for buildings. A crowd shares what it does. Up close it is
	# helpless.
	var f := _new_unit(UNIT_DROHNE, &"UNIT_DROHNE", DOCTRINE_SICHT, 2)
	f.hp = 40.0
	f.speed = 12.0
	f.weapon_range = 0.0
	f.damage = 0.0
	f.slots = 0.5
	f.capture = 0.0
	f.flies = true
	f.machine = true
	f.radius = 0.9
	f.acquire = 0.0
	f.sight = 40.0

	var w := _new_unit(UNIT_KATAPULT, &"UNIT_KATAPULT", DOCTRINE_SICHT, 1)
	w.hp = 70.0
	w.speed = 3.5
	w.weapon_range = 30.0
	w.min_range = 10.0
	w.damage = 30.0
	w.cooldown = 3.0
	w.splash = 5.5
	w.crowd = 1.3
	w.flight = 0.8
	w.setup = true
	w.vs_structure = 2.0
	w.vehicle = true
	w.machine = true
	w.siege = true
	w.radius = 1.7
	w.acquire = 30.0
	w.sight = 16.0

	# Festung: does not move, and does not give way. The wall closes a passage
	# to everything on wheels, the toasters hit light vehicles hard.
	var t := _new_unit(UNIT_REIFENWALL, &"UNIT_REIFENWALL", DOCTRINE_FESTUNG, 2)
	t.hp = 420.0
	t.speed = 0.0
	t.weapon_range = 0.0
	t.damage = 0.0
	t.slots = 0.5
	t.capture = 0.0
	t.structure = true
	t.wall = true
	t.machine = true
	t.radius = 1.3
	t.acquire = 0.0
	t.sight = 10.0

	var g := _new_unit(UNIT_TOASTERTURM, &"UNIT_TOASTERTURM", DOCTRINE_FESTUNG, 1)
	g.hp = 235.0
	g.speed = 0.0
	g.weapon_range = 16.0
	g.damage = 8.5
	g.cooldown = 1.0
	g.shot_speed = 36.0
	g.vs_light = 1.5
	g.capture = 0.0
	g.slots = 0.5
	g.structure = true
	g.machine = true
	g.radius = 1.6
	g.acquire = 16.0
	g.sight = 20.0
	_tell_strengths()


## What the cards of the display say about each kind. All of it holds in a
## fight at equal cost, and a test watches over that. A card has room for
## three on each side, so these are the clearest ones, and those that show
## how the doctrines beat each other.
static func _tell_strengths() -> void:
	for it: Array in [
		[UNIT_RABAUKEN, [UNIT_DOSENWERFER, UNIT_STOERSENDER]],
		[UNIT_BLECHKARREN, [UNIT_RABAUKEN, UNIT_BUGGY, UNIT_MAGNETKRAN]],
		[UNIT_DOSENWERFER, [UNIT_BLECHKARREN, UNIT_ROLLBRETT]],
		[UNIT_BUGGY, [UNIT_RABAUKEN, UNIT_MAGNETKRAN, UNIT_KATAPULT]],
		[UNIT_ROLLBRETT, [UNIT_MAGNETKRAN, UNIT_KATAPULT, UNIT_STOERSENDER]],
		[UNIT_MAGNETKRAN, [UNIT_TOASTERTURM, UNIT_REIFENWALL, UNIT_DOSENWERFER]],
		[UNIT_KATAPULT, [UNIT_TOASTERTURM, UNIT_REIFENWALL, UNIT_DOSENWERFER]],
		[UNIT_TOASTERTURM, [UNIT_BLECHKARREN, UNIT_BUGGY, UNIT_ROLLBRETT]],
	]:
		_units[it[0]].strong.assign(it[1])
	_units[UNIT_STOERSENDER].hampers.assign([UNIT_KATAPULT, UNIT_TOASTERTURM])
	_units[UNIT_REIFENWALL].hampers.assign([UNIT_BLECHKARREN, UNIT_BUGGY])


static func _new_unit(kind: int, name_key: StringName, doctrine: int, level: int) -> SimUnitDef:
	var d := SimUnitDef.new()
	d.kind = kind
	d.name_key = name_key
	d.doctrine = doctrine
	d.level = level
	_units.append(d)
	return d
