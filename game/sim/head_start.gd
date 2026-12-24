class_name HeadStart
extends RefCounted
## For check runs: a match that begins with more than the headquarters, and
## with other doctrines than usual. The texts are those of the options --hold
## and --doctrines.


## A gang holds sectors from the start, and has doctrines in its slots:
## `1,2,6/0,3`.
static func give(world: SimWorld, gang: int, text: String) -> void:
	for id in text.get_slice("/", 0).split_floats(",", false):
		if id >= 0 and id < world.sectors.size():
			world.sectors[int(id)].owner = gang
	world._supply_dirty = true
	var slots := text.get_slice("/", 1).split_floats(",", false) if text.contains("/") else PackedFloat64Array()
	for i in mini(slots.size(), world.gangs[gang].slots.size()):
		if slots[i] >= 0 and slots[i] < SimDefs.DOCTRINE_COUNT:
			world.gangs[gang].slots[i] = int(slots[i])


## `all`, or the numbers of some: `0,3`.
static func doctrines(text: String) -> Array[int]:
	var out: Array[int] = []
	for d in SimDefs.DOCTRINE_COUNT:
		if text == "all" or text.contains(str(d)):
			out.append(d)
	return out
