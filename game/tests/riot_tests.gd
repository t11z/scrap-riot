extends RefCounted
## Tests for the little riot (see RiotSize): what it leaves out, what stays as
## it is, and who gets to play it first.

var failures: Array[String] = []
var _current: String = ""
var _navs: Array[SimNav] = []


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


## A little riot on some yard.
func little(map: SimMapData, rng_seed: int = 5) -> SimWorld:
	var nav := SimNav.new()
	nav.setup(map.navmesh)
	_navs.append(nav)
	var w := SimWorld.new()
	RiotSize.apply(w, RiotSize.SMALL)
	w.setup(map, nav, rng_seed)
	return w


func clean_up() -> void:
	for nav in _navs:
		nav.free_rids()
	_navs.clear()


func test_it_leaves_out_what_it_says_and_nothing_else() -> void:
	var fresh := SimWorld.new()
	var w := SimWorld.new()
	RiotSize.apply(w, RiotSize.BIG)
	check(w.doctrines == fresh.doctrines and w.slot_count == fresh.slot_count and w.fog == fresh.fog, "the big riot is the game as it is without a word")
	RiotSize.apply(w, RiotSize.SMALL)
	check(w.doctrines.size() == 3 and w.slot_count == 1 and not w.fog, "three doctrines, one slot, no dust")
	check(w.hq_lives == fresh.hq_lives and w.build_seconds == fresh.build_seconds, "lives and building stay")
	# Each of the three beats one of the others and loses to the third.
	for d in w.doctrines:
		check(DoctrineLook.beats(d, w.doctrines).size() == 1 and DoctrineLook.beaten_by(d, w.doctrines).size() == 1, "doctrine %d has one to beat and one to fear" % d)
		check(DoctrineLook.beats(d, w.doctrines) != DoctrineLook.beaten_by(d, w.doctrines), "and they are not the same")


func test_boarded_up_buildings_are_sectors_and_nothing_else() -> void:
	var w := little(TestMaps.lane([SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_SICHT]))
	var g := w.gangs[0]
	check(w.sectors[1].type == SimDefs.SECTOR_CLOSED and w.sectors[3].type == SimDefs.SECTOR_CLOSED, "garage and dish are closed")
	check(w.sectors[2].type == SimDefs.DOCTRINE_MASSE, "the press is not")
	for i: int in [1, 2]:
		w.sectors[i].owner = 0
	w._recompute_supply()
	check(g.owned_count == 3, "a closed one counts as a sector")
	check(w.sectors[2].supplied and w.strength(g, SimDefs.DOCTRINE_MASSE) == 1, "and lets supplies through")
	check(w.strength(g, SimDefs.DOCTRINE_MOBIL) == 0, "but has nothing to give")
	clean_up()


func test_there_is_one_slot_and_an_order_for_another_is_ignored() -> void:
	var w := little(TestMaps.lane([SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_FESTUNG]))
	var g := w.gangs[0]
	for i: int in [1, 2, 3]:
		w.sectors[i].owner = 0
	w._recompute_supply()
	w.cmd_set_slot(0, 1, SimDefs.DOCTRINE_MASSE)
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_MOBIL)
	w.step()
	check(g.slots.size() == 1 and g.slot_lock.size() == 1, "one slot")
	check(g.slots[0] == SimDefs.DOCTRINE_NONE, "nothing in it that is not played")
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_MASSE)
	w.step()
	check(g.slots[0] == SimDefs.DOCTRINE_MASSE and g.levels[SimDefs.DOCTRINE_MASSE] == 1, "it takes one of the three")
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_FESTUNG)
	w.step()
	check(g.slots[0] == SimDefs.DOCTRINE_FESTUNG and g.levels[SimDefs.DOCTRINE_MASSE] == 0, "another one takes its place")
	check(g.slot_lock[0] > 0.0, "and that costs some time")
	clean_up()


func test_the_computer_plays_it_at_every_level() -> void:
	for pair: Array in [[AiLevels.HARD, AiLevels.MEDIUM], [AiLevels.EASY, AiLevels.HARD]]:
		var w := little(TestMaps.duel(), 3)
		var known := SimDefs.kinds_in_play(w.doctrines)
		var ais: Array[GangAi] = []
		for g in w.gangs:
			var ai := AiLevels.make(int(pair[g.id]))
			ai.setup(g.id, 11)
			ais.append(ai)
		var chose := [0, 0]
		var strange := 0
		while w.phase != SimWorld.PHASE_ENDED:
			for ai in ais:
				ai.tick(w)
			w.step()
			for e: Array in w.events:
				if e[0] == SimWorld.EV_BUILT:
					strange += 0 if int(e[2]) in known else 1
				elif e[0] == SimWorld.EV_SLOT:
					chose[int(e[1])] += 1
					strange += 0 if int(e[2]) == 0 and int(e[3]) in w.doctrines else 1
		check(chose[0] > 0 and chose[1] > 0, "%s: both choose a doctrine" % [pair])
		check(strange == 0, "%s: and build only what there is" % [pair])
	clean_up()


func test_whoever_is_new_begins_with_it() -> void:
	var was := GameSettings.riot
	var cfg := ConfigFile.new()
	check(GameSettings.riot_in(cfg) == RiotSize.SMALL, "at a new computer it is the little one")
	cfg.set_value("match", "beaten", PackedStringArray(["easy"]))
	check(GameSettings.riot_in(cfg) == RiotSize.BIG, "whoever has won before there was a choice stays with the big one")
	cfg.set_value("match", "size", "small")
	check(GameSettings.riot_in(cfg) == RiotSize.SMALL, "what was chosen last counts")
	cfg.set_value("match", "beaten", PackedStringArray())
	cfg.set_value("match", "size", "big")
	check(GameSettings.riot_in(cfg) == RiotSize.BIG, "whoever dares may begin with the big one")
	GameSettings.riot = was


func test_the_switch_says_what_was_chosen() -> void:
	var told: Array[int] = []
	var s := SizeSwitch.new()
	s.shown = RiotSize.SMALL
	s.chosen.connect(func(size: int) -> void: told.append(size))
	s.choose(RiotSize.SMALL)
	check(told.is_empty(), "nothing new, nothing said")
	s.choose(RiotSize.BIG)
	check(told == [RiotSize.BIG] and s.shown == RiotSize.BIG, "the other one is marked and told")
	s.locked = true
	s.choose(RiotSize.SMALL)
	check(told.size() == 1 and s.shown == RiotSize.BIG, "a guest only looks at it")
	s.free()


func test_its_words_are_there_in_both_languages() -> void:
	var rows := {}
	var file := FileAccess.open("res://i18n/strings.csv", FileAccess.READ)
	while file != null and not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() > 1:
			rows[row[0]] = row
	for key: String in [RiotSize.text(RiotSize.SMALL), RiotSize.text(RiotSize.BIG), "BUILDING_CLOSED", "HELP_CHOICE_ONE", "HELP_CLOSED", "HELP_NEWS", "HELP_MORE", "HELP_TWO"]:
		var row: PackedStringArray = rows.get(key, PackedStringArray())
		check(row.size() == 3 and not row[1].is_empty() and not row[2].is_empty(), "%s in both languages" % key)
