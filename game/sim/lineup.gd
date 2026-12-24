class_name Lineup
extends RefCounted
## Who plays against whom, and on which yard. People choose one of these;
## computers take the seats that nobody has.

const DUEL := 0
const THREE := 1
const FOUR := 2
const TEAMS := 3
const COUNT := 4

## What the options, the saved settings and the line to the server call them.
const KEYS: Array[String] = ["duel", "three", "four", "teams"]
const YARDS: Array[String] = ["duel_yard", "tri_yard", "quad_yard", "quad_yard"]
## The side every gang is on.
const SIDES: Array[Array] = [[0, 1], [0, 1, 2], [0, 1, 2, 3], [0, 0, 1, 1]]


static func yard(which: int) -> String:
	return YARDS[which]


static func sides(which: int) -> PackedInt32Array:
	return PackedInt32Array(SIDES[which])


## The sides as an option names them, such as "0,0,1,1", or as they are.
static func read_sides(from: Variant) -> PackedInt32Array:
	if not from is String:
		return from as PackedInt32Array
	var out := PackedInt32Array()
	for side in (from as String).split(",", false):
		out.append(int(side))
	return out


## The first seat that plays against seat 0. Without sides everybody does.
static func first_foe(of_sides: PackedInt32Array) -> int:
	for seat in range(1, of_sides.size()):
		if of_sides[seat] != of_sides[0]:
			return seat
	return 1


static func seats(which: int) -> int:
	return SIDES[which].size()


## Whether anybody has a partner.
static func in_teams(which: int) -> bool:
	return which == TEAMS


## Key of its name in the language file.
static func text(which: int) -> String:
	return "LINEUP_" + KEYS[which].to_upper()


## The lineup a word stands for, or `otherwise`.
static func parse(word: String, otherwise: int = DUEL) -> int:
	var at := KEYS.find(word)
	return at if at >= 0 else otherwise
