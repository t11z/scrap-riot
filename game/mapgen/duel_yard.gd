class_name MapDuelYard
extends RefCounted
## The duel map: thirteen sectors in three lanes.
##
##   north lane:   Na   Nb | Nc   Nd
##   middle lane: HA  Mb   C   Md  HB
##   south lane:   Sa   Sb | Sc   Sd
##
## Each gang has its headquarters at one end of the middle lane and one
## sector of every type within two steps of it. The flea market in the centre
## belongs to no doctrine and lifts all of them, so both want it.
## Sector types repeat under a half turn of the map, so each lane has two
## different types facing each other at the front.
##
## Which building stands next to the headquarters and which one at the front
## decides whole matches: the garage lies far out, because nobody gets there
## as fast as its own vehicles, and the slow machines of the workshop start
## close to home. The fort belongs to the front, where its towers are needed.

const HA := 0
const MB := 1
const NA := 2
const SA := 3
const NB := 4
const SB := 5
const C := 6
const NC := 7
const SC := 8
const ND := 9
const SD := 10
const MD := 11
const HB := 12


## Half the edge of the square a sector building stands on, and of a
## headquarters. Squares, set on a corner: such a footprint looks the same in
## every mirror, so the buildings of both halves can turn their fronts to the
## camera and to the middle of the map at once.
const YARD := 6.0
const BASE := 7.5


static func define() -> MapBuilder:
	var b := MapBuilder.new()
	b.map_name = &"duel_yard"
	b.play_half = Vector2(120, 80)
	b.rng_seed = 20261221

	# West half: fronts look south-east. East half, its mirror image:
	# fronts look south-west.
	site(b, SimDefs.SECTOR_HOME, Vector2(-96, 0), Vector2(-109, 0), BASE, 1.0, 0)
	site(b, SimDefs.DOCTRINE_MASSE, Vector2(-48, 0), Vector2(-56, 0), YARD, 1.0)
	site(b, SimDefs.DOCTRINE_SICHT, Vector2(-72, -52), Vector2(-92, -58), YARD, 1.0)
	site(b, SimDefs.DOCTRINE_TECHNIK, Vector2(-72, 52), Vector2(-92, 58), YARD, 1.0)
	site(b, SimDefs.DOCTRINE_MOBIL, Vector2(-24, -52), Vector2(-36, -62), YARD, 1.0)
	site(b, SimDefs.DOCTRINE_FESTUNG, Vector2(-24, 52), Vector2(-36, 62), YARD, 1.0)
	market(b)
	site(b, SimDefs.DOCTRINE_FESTUNG, Vector2(24, -52), Vector2(36, -62), YARD, -1.0)
	site(b, SimDefs.DOCTRINE_MOBIL, Vector2(24, 52), Vector2(36, 62), YARD, -1.0)
	site(b, SimDefs.DOCTRINE_TECHNIK, Vector2(72, -52), Vector2(92, -58), YARD, -1.0)
	site(b, SimDefs.DOCTRINE_SICHT, Vector2(72, 52), Vector2(92, 58), YARD, -1.0)
	site(b, SimDefs.DOCTRINE_MASSE, Vector2(48, 0), Vector2(56, 0), YARD, -1.0)
	site(b, SimDefs.SECTOR_HOME, Vector2(96, 0), Vector2(109, 0), BASE, -1.0, 1)

	# Passages. Each headquarters opens onto all three lanes.
	# [headquarters, middle, north corner, south corner, north inner, south inner, side]
	for side: Array in [[HA, MB, NA, SA, NB, SB, -1.0], [HB, MD, ND, SD, NC, SC, 1.0]]:
		var sx: float = side[6]
		b.add_link(side[0], side[1])
		b.add_link(side[0], side[2])
		b.add_link(side[0], side[3])
		# The lanes enter the inner sectors south of the building's line and
		# leave them through the flag: a bend that breaks the straight run.
		b.add_link(side[2], side[4], -1.0, Vector2(48.0 * sx, -44))
		b.add_link(side[3], side[5], -1.0, Vector2(48.0 * sx, 44))
		b.add_link(side[1], C, 16.0)
		b.add_link(side[4], C)
		b.add_link(side[5], C)
	# The two fronts.
	b.add_link(NB, NC, -1.0, Vector2(0, -62))
	b.add_link(SB, SC, -1.0, Vector2(0, 62))

	# The market hill in the centre.
	b.add_plateau(C, 10.0, 1.0, 2.6)

	# Roads that cannot run straight from passage to flag.
	b.manual_roads(MB)
	b.manual_roads(MD)
	b.manual_roads(C)
	# Around the press in the middle lane, on both sides of it.
	b.add_road(PackedVector2Array([Vector2(-72, 0), Vector2(-60, -12.5), Vector2(-52, -12.5), Vector2(-41, -1.0), Vector2(-41, 0), Vector2(-24, 0)]))
	# Up the hill.
	b.add_road(PackedVector2Array([Vector2(-24, 0), Vector2(0, 0)]))
	b.add_road(PackedVector2Array([Vector2(-12, -26), Vector2(-11.5, -14), Vector2(0, 0)]))
	return b


## A building of one half with its flag and the place where its troops
## appear. `side` is 1 in the west half and -1 in the east half. The building
## stands on a corner, turned halfway to the middle of the map; the flag lies
## on the side of that middle, past the corner, and troops appear between
## the two. All three lie on one east-west line, so a half turn of the map
## puts them onto those of the other gang.
static func site(b: MapBuilder, type: int, seed: Vector2, centre: Vector2, half: float, side: float, home: int = -1) -> int:
	var tip := half * sqrt(2.0)
	var facing := PI * 0.25 if side > 0.0 else PI * 0.75
	var flag_gap := 8.4 if home >= 0 else 6.5
	return b.add_sector(type, seed, Vector3(centre.x, centre.y, facing), Vector2(half, half), home,
		centre + Vector2(side * (tip + flag_gap), 0.0), centre + Vector2(side * (tip + 3.0), 0.0))


## The centre. The flea market stands north of the flag and looks straight at
## it, and a yard of pressed cubes as large as the market lies south of it, so
## the hill is the same from all sides.
static func market(b: MapBuilder) -> int:
	b.add_blocker({"shape": &"box", "kind": &"press_yard", "c": Vector2(0, 13), "half": Vector2(YARD, YARD), "rot": PI * 0.5}, &"press_yard")
	return b.add_sector(SimDefs.SECTOR_MARKET, Vector2.ZERO, Vector3(0, -13, PI * 0.5), Vector2(YARD, YARD), -1, Vector2.ZERO, Vector2.ZERO)
