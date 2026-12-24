class_name MapQuadYard
extends RefCounted
## The yard for four gangs: seventeen sectors, a headquarters in each corner.
##
##   A       No       B
##      dA   Ni   dB
##   Wo  Wi   M   Ei  Eo
##      dD   Si   dC
##   D       So       C
##
## The two mirrors of the map carry every gang onto every other one, and
## sectors that are mirror images of each other have the same type. So all
## four corners are worth the same. A gang has one sector to itself, on its
## way to the flea market in the centre, and shares two with each neighbour:
## one between the two headquarters and one further in.
##
## Partners sit on the same short side: gangs 0 and 1 in the west, 2 and 3 in
## the east.

const HOME := [0, 1, 2, 3]


static func define() -> MapBuilder:
	var b := MapBuilder.new()
	b.map_name = &"quad_yard"
	b.play_half = Vector2(126, 112)
	b.rng_seed = 20261223

	var home: Array[int] = []
	var own: Array[int] = []
	# North-west, south-west, north-east, south-east: the order of the gangs.
	for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
		home.append(MapDuelYard.site(b, SimDefs.SECTOR_HOME, Vector2(92, 84) * corner, Vector2(107, 90) * corner, MapDuelYard.BASE, -corner.x, home.size()))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
		own.append(MapDuelYard.site(b, SimDefs.DOCTRINE_MASSE, Vector2(52, 44) * corner, Vector2(63, 50) * corner, MapDuelYard.YARD, -corner.x))
	# Between two headquarters, and further in: on the long sides and on the
	# short ones.
	var long_out: Array[int] = []
	var long_in: Array[int] = []
	var short_out: Array[int] = []
	var short_in: Array[int] = []
	for way: float in [-1.0, 1.0]:
		long_out.append(_across(b, SimDefs.DOCTRINE_SICHT, Vector2(0, 96 * way), 93 * way, way))
		long_in.append(_across(b, SimDefs.DOCTRINE_MOBIL, Vector2(0, 58 * way), 52 * way, way))
		short_out.append(MapDuelYard.site(b, SimDefs.DOCTRINE_TECHNIK, Vector2(108 * way, 0), Vector2(113 * way, 0), MapDuelYard.YARD, -way))
		short_in.append(MapDuelYard.site(b, SimDefs.DOCTRINE_FESTUNG, Vector2(66 * way, 0), Vector2(74 * way, 0), MapDuelYard.YARD, -way))
	var centre := MapDuelYard.market(b)

	for i in 4:
		var side := i / 2
		var row := i % 2
		b.add_link(home[i], own[i])
		b.add_link(home[i], long_out[row])
		b.add_link(home[i], short_out[side])
		b.add_link(own[i], long_in[row])
		b.add_link(own[i], short_in[side])
		b.add_link(own[i], centre)
	for i in 2:
		b.add_link(long_out[i], long_in[i])
		b.add_link(short_out[i], short_in[i])

	b.add_plateau(centre, 10.0, 1.0, 2.6)
	b.manual_roads(centre)
	b.add_road(PackedVector2Array([Vector2(-26, -22), Vector2(-14, -4), Vector2(0, 0)]))
	return b


## A sector on the line between north and south. Its building stands on one
## side of the flag and a yard of pressed cubes as large as it on the other,
## so the way to the flag is the same for whoever comes from the west and
## from the east.
static func _across(b: MapBuilder, type: int, seed: Vector2, z: float, way: float) -> int:
	var off := MapDuelYard.YARD * sqrt(2.0) + 6.5
	b.add_blocker({"shape": &"box", "kind": &"press_yard", "c": Vector2(-off * way, z), "half": Vector2.ONE * MapDuelYard.YARD, "rot": PI * 0.25}, &"press_yard")
	return MapDuelYard.site(b, type, seed, Vector2(off * way, z), MapDuelYard.YARD, -way)
