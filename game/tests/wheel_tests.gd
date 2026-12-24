extends RefCounted
## Watches the counter wheel of the design doc: each doctrine beats the next
## two. Few fights, so only the direction counts here; tools/wheel.gd
## measures how clearly.

## Who has to come out ahead of whom.
const PAIRS: Array[Vector2i] = [
	Vector2i(SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MOBIL), Vector2i(SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_TECHNIK),
	Vector2i(SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_TECHNIK), Vector2i(SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_SICHT),
	Vector2i(SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_SICHT), Vector2i(SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_FESTUNG),
	Vector2i(SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_FESTUNG), Vector2i(SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE),
	Vector2i(SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MASSE), Vector2i(SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MOBIL),
]
const COST := 6
const FIGHTS := 2

var failures: Array[String] = []
var _current: String = ""


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


func test_the_wheel_holds_with_the_first_kinds() -> void:
	_turn(1)


func test_the_wheel_holds_with_both_kinds() -> void:
	_turn(2)


## The cards in the game tell who is strong against whom. That has to be so.
func test_the_cards_tell_the_truth() -> void:
	var skirmish := Skirmish.new()
	for d in SimDefs.units():
		check(d.strong.size() <= 3 and SimDefs.beaten_by(d.kind).size() <= 3, "%s has room on its card" % SimDefs.UNIT_KEYS[d.kind])
		for other in d.strong:
			var o := SimDefs.unit(other)
			# A building cannot come along. Everybody else comes, or waits.
			var scenes: Array[StringName] = [&"far"]
			if not d.structure and not o.structure:
				scenes.append(&"holding")
			var sum := 0.0
			for cost: int in [4, 6]:
				for scene in scenes:
					var mine := Skirmish.of(d.kind, cost / d.cycles)
					var theirs := Skirmish.of(other, cost / o.cycles)
					var r := skirmish.series(scene, theirs, mine, FIGHTS) if d.structure else skirmish.series(scene, mine, theirs, FIGHTS)
					if d.structure:
						r = PackedFloat32Array([r[1], r[0]])
					sum += (r[0] / float(mine.size()) - r[1] / float(theirs.size())) / float(FIGHTS * scenes.size() * 2)
			check(sum > 0.08, "%s against %s: %+.0f of 100" % [SimDefs.UNIT_KEYS[d.kind], SimDefs.UNIT_KEYS[other], sum * 100.0])
	skirmish.finish()


func _turn(level: int) -> void:
	var wheel := Wheel.new()
	for p in PAIRS:
		var sum := 0.0
		var n := 0
		for scene in Wheel.SCENES:
			# A fortress holds and never comes; whoever fights it, attacks.
			if p.x == SimDefs.DOCTRINE_FESTUNG and scene != &"defend" or p.y == SimDefs.DOCTRINE_FESTUNG and scene != &"attack":
				continue
			sum += wheel.series(scene, Wheel.army(p.x, COST, level), Wheel.army(p.y, COST, level), COST, FIGHTS, p)[0]
			n += 1
		check(sum / float(n) > 0.0, "%s against %s at level %d: %+.0f of 100" % [SimDefs.DOCTRINE_KEYS[p.x], SimDefs.DOCTRINE_KEYS[p.y], level, sum / float(n) * 100.0])
	wheel.finish()
