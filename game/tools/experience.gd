extends SceneTree
## Lets every kind of troop fight every other at equal cost, and writes what
## is left into ai/experience.gd: the computer plays by that. To be run again
## when the values of a kind have changed; it takes some fifteen seconds.
##
##   godot --headless --path game --quit-after 3 --script res://tools/experience.gd

const COSTS: Array[int] = [4, 8]
const FIGHTS := 4
const FILE := "res://ai/experience.gd"
const HEAD := """class_name AiExperience
extends RefCounted
## Who does well against whom, the way somebody knows it who has played for a
## while. Written by tools/experience.gd; nothing to change by hand.

## A row and a column for each kind, in the order of SimDefs: what is left of
## the first one after a fight against the second at equal cost, in
## hundredths. Below nought it is the second one who is left.
const LEFT: Array = [
"""
const FOOT := """]


## From 1, beats it without a scratch, to -1.
static func edge(kind: int, other: int) -> float:
	return float(LEFT[kind][other]) * 0.01
"""


func _initialize() -> void:
	var skirmish := Skirmish.new()
	var units := SimDefs.units()
	var left: Array[PackedInt32Array] = []
	for a in units:
		var row := PackedInt32Array()
		row.resize(units.size())
		left.append(row)
	for a in units:
		for b in units:
			# Whoever cannot walk is only visited, and two such never meet.
			if b.kind <= a.kind or a.damage <= 0.0 or b.damage <= 0.0 or a.structure and b.structure:
				continue
			var sum := 0.0
			var n := 0
			for cost in COSTS:
				var mine := Skirmish.of(a.kind, cost / a.cycles)
				var theirs := Skirmish.of(b.kind, cost / b.cycles)
				if not a.structure:
					var r := skirmish.series(&"far", mine, theirs, FIGHTS)
					sum += r[0] / float(mine.size() * FIGHTS) - r[1] / float(theirs.size() * FIGHTS)
					n += 1
				if not b.structure:
					var r := skirmish.series(&"far", theirs, mine, FIGHTS)
					sum += r[1] / float(mine.size() * FIGHTS) - r[0] / float(theirs.size() * FIGHTS)
					n += 1
			left[a.kind][b.kind] = roundi(sum / float(n) * 100.0)
			left[b.kind][a.kind] = -left[a.kind][b.kind]
	skirmish.finish()
	var text := HEAD
	for a in units:
		text += "\t[" + ", ".join(Array(left[a.kind]).map(func(v: int) -> String: return str(v))) + "],  # %s\n" % SimDefs.UNIT_KEYS[a.kind]
	FileAccess.open(FILE, FileAccess.WRITE).store_string(text + FOOT)
	print(text)
	quit()
