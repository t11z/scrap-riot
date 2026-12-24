extends SceneTree
## Writes down for the player guide (site/) what the rules say: the numbers,
## what every troop is good for, and how large the yards are. So the guide
## cannot promise what the game does not keep. To be run after a change of the
## rules, and a test (guide_tests.gd) says when that was forgotten:
##
##   godot --headless --path game --quit-after 3 --script res://tools/tell_rules.gd

const TARGET := "../site/rules.json"


func _initialize() -> void:
	var file := FileAccess.open(path(), FileAccess.WRITE)
	file.store_string(text())
	file.close()
	print("written: ", path())
	quit()


static func path() -> String:
	return ProjectSettings.globalize_path("res://").path_join(TARGET).simplify_path()


static func text() -> String:
	return JSON.stringify(rules(), "\t", false) + "\n"


static func rules() -> Dictionary:
	return {
		"about": "Written by game/tools/tell_rules.gd, nothing to change by hand.",
		"numbers": {
			"match_minutes": roundi(SimDefs.MATCH_SECONDS / 60.0),
			"overtime_minutes": roundi(SimDefs.OVERTIME_SECONDS / 60.0),
			"build_seconds": roundi(SimDefs.BUILD_SECONDS),
			"troops": roundi(SimDefs.TROOP_CAP),
			"first_troops": SimDefs.START_TROOPS,
			"flag_seconds": roundi(SimDefs.CAPTURE_SECONDS),
			"hq_seconds": roundi(SimDefs.HQ_CAPTURE_SECONDS),
			"lives": SimDefs.HQ_LIVES,
			"fresh_troops": SimDefs.THROW_OUT_FRESH,
			"cut_times": roundi(SimDefs.UNSUPPLIED_CAPTURE_FACTOR),
			"siege_seconds": roundi(SimDefs.SIEGE_SECONDS),
			"swap_seconds": roundi(SimDefs.SLOT_SWITCH_LOCK),
			"slots": SimDefs.SLOT_COUNT,
			"rest_seconds": roundi(SimDefs.ABILITY_SECONDS),
			"turbo_seconds": roundi(SimDefs.TURBO_SECONDS),
			"short_seconds": roundi(SimDefs.SHORT_SECONDS),
			"mark_seconds": roundi(SimDefs.MARK_SECONDS),
			"plans": SimDefs.SITES,
			"pings": SimDefs.PINGS_AT_ONCE,
		},
		"doctrines": _doctrines(),
		"troops": _troops(),
		"yards": _yards(),
	}


static func _doctrines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for one in SimDefs.DOCTRINE_COUNT:
		var beats: Array[StringName] = []
		for other in SimDefs.DOCTRINE_COUNT:
			if SimDefs.beats(one, other):
				beats.append(SimDefs.DOCTRINE_KEYS[other])
		out.append({
			"key": SimDefs.DOCTRINE_KEYS[one],
			"beats": beats,
			"in_little_riot": one in RiotSize.SMALL_DOCTRINES,
		})
	return out


static func _troops() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in SimDefs.units():
		out.append({
			"key": SimDefs.UNIT_KEYS[d.kind],
			"doctrine": SimDefs.DOCTRINE_KEYS[d.doctrine] if d.doctrine >= 0 else &"",
			"level": d.level,
			"strong": _keys(d.strong),
			"helps": _keys(d.hampers),
			"weak": _keys(SimDefs.beaten_by(d.kind)),
		})
	return out


static func _keys(kinds: Array[int]) -> Array[StringName]:
	var out: Array[StringName] = []
	for kind in kinds:
		out.append(SimDefs.UNIT_KEYS[kind])
	return out


static func _yards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for which in Lineup.COUNT:
		var yard: SimMapData = load("res://maps/%s.res" % Lineup.yard(which))
		out.append({
			"key": Lineup.KEYS[which],
			"gangs": Lineup.seats(which),
			"sectors": yard.sector_types.size(),
		})
	return out
