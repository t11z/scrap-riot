class_name MapTriYard
extends RefCounted
## The yard for three gangs: nineteen sectors, a headquarters in the north, in
## the south-east and in the south-west.
##
##            H0
##       dish     workshop
##    G     press      G
##       fort     fort
##   w     p  M  p     d
##   H2                H1
##     d     fort    w
##            G
##
## A third of a turn carries every gang onto the next one, so all three have
## the same yard before them. The ground plan of a third is its own mirror
## image as well: what a gang meets on its left it meets on its right, only
## the dish stands on one side and the workshop on the other.
##
## A gang has its press, its dish and its workshop to itself, like in the
## duel. Between two gangs lie a fort, further in, and a garage at the rim.
## The flea market in the centre has one way in for each of them, through its
## press.
##
## The headquarters lie where they do because the camera looks north: seen
## from a flag every building stands in the north, the south-east or the
## south-west, never between the flag and the camera.

const HOME := [0, 1, 2]

## Distance of the flags from the centre of the yard.
const HOME_OUT := 100.0
const PRESS_OUT := 46.0
const FORT_OUT := 56.0
const GARAGE_OUT := 108.0
## From a flag to the middle of its building, on a line with it.
const YARD_BACK := 15.0
const BASE_BACK := 19.0


static func define() -> MapBuilder:
	var b := MapBuilder.new()
	b.map_name = &"tri_yard"
	b.symmetry = MapBuilder.SIXTHS
	b.play_half = Vector2(122, 128)
	b.outline = _outline()
	b.rng_seed = 20261224

	var home: Array[int] = []
	var press: Array[int] = []
	var dish: Array[int] = []
	var workshop: Array[int] = []
	var fort: Array[int] = []
	var garage: Array[int] = []
	for g in 3:
		home.append(_site(b, g, SimDefs.SECTOR_HOME, Vector2(0, -104), Vector2(0, -HOME_OUT), MapDuelYard.BASE, BASE_BACK, 0.0, g))
	for g in 3:
		press.append(_site(b, g, SimDefs.DOCTRINE_MASSE, Vector2(0, -48), Vector2(0, -PRESS_OUT), MapDuelYard.YARD, YARD_BACK))
	for g in 3:
		dish.append(_site(b, g, SimDefs.DOCTRINE_SICHT, Vector2(-51, -79), Vector2(-57, -83), MapDuelYard.YARD, YARD_BACK, -15.0))
	for g in 3:
		workshop.append(_site(b, g, SimDefs.DOCTRINE_TECHNIK, Vector2(51, -79), Vector2(57, -83), MapDuelYard.YARD, YARD_BACK, 15.0))
	# Between this gang and the next one: buildings on the side of the centre,
	# flags on the other.
	for g in 3:
		fort.append(_site(b, g, SimDefs.DOCTRINE_FESTUNG, _between(54.0), _between(FORT_OUT), MapDuelYard.YARD, YARD_BACK))
	for g in 3:
		garage.append(_site(b, g, SimDefs.DOCTRINE_MOBIL, _between(104.0), _between(GARAGE_OUT), MapDuelYard.YARD, YARD_BACK))
	var centre := _market(b)

	for g in 3:
		var before := (g + 2) % 3
		b.add_link(home[g], press[g])
		b.add_link(home[g], dish[g])
		b.add_link(home[g], workshop[g])
		b.add_link(press[g], fort[g])
		b.add_link(press[g], fort[before])
		b.add_link(press[g], centre, 16.0)
		b.add_link(workshop[g], garage[g])
		b.add_link(dish[g], garage[before])
		b.add_link(fort[g], garage[g])

	b.add_plateau(centre, 10.0, 1.0, 2.6)

	# Roads that cannot run straight from passage to flag: they go around the
	# building on both sides.
	for g in 3:
		b.manual_roads(press[g])
		b.manual_roads(fort[g])
		b.manual_roads(garage[g])
	b.manual_roads(centre)
	b.add_road(PackedVector2Array([Vector2(0, -76), Vector2(-11.5, -68), Vector2(-11.5, -56), Vector2(0, -PRESS_OUT), Vector2(0, -24), Vector2(0, 0)]))
	b.add_road(PackedVector2Array([Vector2(0, -PRESS_OUT), _between(39.0, -20.8), _between(FORT_OUT)]))
	b.add_road(PackedVector2Array([_between(33.0), _between(35.0, 11.0), _between(46.0, 11.0), _between(FORT_OUT), _between(79.0), _between(86.0, 11.0), _between(98.0, 11.0), _between(GARAGE_OUT)]))
	b.add_road(PackedVector2Array([Vector2(70.5, -65.5), _between(GARAGE_OUT)]))
	return b


## The edge of the yard: twelve sides.
static func _outline() -> PackedVector2Array:
	var sides: Array[Vector2] = []  # [angle, distance from the centre]
	for g in 3:
		for side: Array in [[-90.0, 128.0], [-60.0, 122.0], [-30.0, 126.0], [0.0, 122.0]]:
			sides.append(Vector2(deg_to_rad(float(side[0]) + 120.0 * g), side[1]))
	var out := PackedVector2Array()
	for i in sides.size():
		var a := sides[i]
		var c := sides[(i + 1) % sides.size()]
		out.append(Geometry2D.line_intersects_line(
			Vector2.from_angle(a.x) * a.y, Vector2.from_angle(a.x).orthogonal(),
			Vector2.from_angle(c.x) * c.y, Vector2.from_angle(c.x).orthogonal()))
	return out


## A place on the line between the first gang and the next one: so far out,
## and so far to the side of that line.
static func _between(out: float, aside: float = 0.0) -> Vector2:
	return Vector2(out, aside).rotated(deg_to_rad(-30.0))


## A sector as the first gang would see it, turned to gang `g`. The building
## stands `back` metres from the flag, away from the camera for the first
## gang, or towards the centre if the flag lies between two gangs. Troops
## appear between the two. `turned` turns the ground plan of the building; of
## its four sides the one that looks most to the camera becomes the front.
static func _site(b: MapBuilder, g: int, type: int, seed: Vector2, flag: Vector2, half: float, back: float, turned: float = 0.0, home: int = -1) -> int:
	var turn := MapBuilder.THIRD * float(g)
	var off := Vector2(0, -1)
	if absf(seed.angle_to(_between(1.0))) < 0.01:
		off = -_between(1.0)
	off = off.rotated(turn)
	var at := flag.rotated(turn)
	var middle := at + off * back
	var front := _to_camera(off.angle() + deg_to_rad(turned))
	return b.add_sector(type, seed.rotated(turn), Vector3(middle.x, middle.y, front), Vector2(half, half), home, at, middle - off * (half + 3.4))


## Of the four ways a square can look the one nearest to south.
static func _to_camera(angle: float) -> float:
	var step := PI * 0.5
	return step + wrapf(angle, -step * 0.5, step * 0.5)


## The centre: the flea market stands north-west of its flag, and two yards of
## pressed cubes as large as it make the hill the same for all three. The gaps
## between them face the three ways in.
static func _market(b: MapBuilder) -> int:
	var at := Vector2.ZERO
	for k in 3:
		var place := _between(16.0).rotated(MapBuilder.THIRD * float(k))
		if place.x < -1.0:
			at = place
	b.add_blocker({"shape": &"box", "kind": &"press_yard", "c": _between(16.0), "half": Vector2.ONE * MapDuelYard.YARD, "rot": deg_to_rad(15.0)}, &"press_yard")
	return b.add_sector(SimDefs.SECTOR_MARKET, Vector2.ZERO, Vector3(at.x, at.y, _to_camera(at.angle() + PI * 0.25)), Vector2.ONE * MapDuelYard.YARD, -1, Vector2.ZERO, Vector2.ZERO)
