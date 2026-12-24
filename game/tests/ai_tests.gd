extends RefCounted
## Tests for the gangs the computer plays: they know only what their gang
## sees, answer the doctrines of the others, and use what a doctrine gives
## them. How strong each level is, only whole series tell (tools/series.gd).

const LEVELS: Array[int] = [AiLevels.EASY, AiLevels.MEDIUM, AiLevels.HARD]

var failures: Array[String] = []
var _current: String = ""
var _navs: Array[SimNav] = []


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


# --- Helpers -----------------------------------------------------------------

## The duel yard in fog with all doctrines. Gang 1 holds its whole half.
func yard(rng_seed: int = 5) -> SimWorld:
	var map: SimMapData = load("res://maps/duel_yard.res")
	var nav := SimNav.new()
	nav.setup(map.navmesh)
	_navs.append(nav)
	var w := SimWorld.new()
	w.fog = true
	w.setup(map, nav, rng_seed)
	return w


func half_a_yard() -> SimWorld:
	var w := yard()
	for s in w.sectors:
		if s.flag.x > 5.0:
			s.owner = 1
	w._recompute_supply()
	w.step()
	return w


func opponent(level: int, rng_seed: int = 7) -> GangAi:
	var ai := AiLevels.make(level)
	ai.setup(1, rng_seed)
	return ai


func knows(ai: GangAi, w: SimWorld, b: SimBody) -> bool:
	for f in ai._foes(w):
		if f.id == b.id:
			return true
	return false


func count(events: Array, type: int, gang: int) -> int:
	var n := 0
	for e: Array in events:
		n += 1 if e[0] == type and int(e[1]) == gang else 0
	return n


func clean_up() -> void:
	for nav in _navs:
		nav.free_rids()
	_navs.clear()


# --- What they know ----------------------------------------------------------

func test_they_know_only_what_their_gang_sees() -> void:
	for level in LEVELS:
		var w := yard()
		w.step()
		var ai := opponent(level)
		var other := w.bodies[0]
		var scout: SimBody = null
		for b in w.bodies:
			if b.gang == 1:
				scout = b
		check(other.gang == 0 and ai._foes(w).is_empty(), "level %d knows nobody at the start" % level)
		var base := scout.pos
		_put(w, scout, other.pos + Vector2(12, 0))
		check(knows(ai, w, other), "level %d knows whom a scout has found" % level)
		_put(w, scout, base)
		w.time += 2.0
		check(knows(ai, w, other), "level %d remembers him for a while" % level)
		w.time += GangAi.REMEMBERS
		check(not knows(ai, w, other), "level %d forgets him" % level)
	clean_up()


func _put(w: SimWorld, b: SimBody, at: Vector2) -> void:
	b.pos = at
	b.prev_pos = at
	b.anchor = at
	SimSight.refresh(w)


# --- What they choose --------------------------------------------------------

func test_they_take_what_beats_the_first_doctrine_of_the_others() -> void:
	for level: int in [AiLevels.MEDIUM, AiLevels.HARD]:
		for theirs in SimDefs.DOCTRINE_COUNT:
			for rng_seed in 3:
				var w := half_a_yard()
				w.gangs[0].slots[0] = theirs
				var ai := opponent(level, rng_seed)
				ai._fill_slots(w, w.gangs[1], 1.0)
				w.step()
				var taken := w.gangs[1].slots[0]
				check(SimDefs.beats(taken, theirs), "level %d takes %d against %d" % [level, taken, theirs])
	clean_up()


func test_they_change_a_doctrine_that_has_lost_its_point() -> void:
	var said: Array[String] = []
	var w := half_a_yard()
	var ai := opponent(AiLevels.HARD)
	ai.spoke.connect(func(kind: String) -> void: said.append(kind))
	# Both of theirs beat both of its own.
	w.gangs[0].slots = PackedInt32Array([SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_FESTUNG])
	w.gangs[1].slots = PackedInt32Array([SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_TECHNIK])
	ai._fill_slots(w, w.gangs[1], (ai as AiHard).much)
	w.step()
	check(count(w.events, SimWorld.EV_SLOT, 1) == 1, "one slot gets another doctrine")
	check(said == ["SWITCH"], "and it says so")
	for level in LEVELS:
		for lang in GameSettings.LANGUAGES:
			var t := TranslationServer.get_translation_object(lang)
			var key := AiLevels.text(level, "SWITCH")
			check(t != null and String(t.get_message(key)) != "", "%s in %s" % [key, lang])
	clean_up()


func test_whoever_fills_in_for_a_person_leaves_his_slots_alone() -> void:
	for level in LEVELS:
		var w := half_a_yard()
		w.gangs[0].slots = PackedInt32Array([SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_FESTUNG])
		w.gangs[1].slots = PackedInt32Array([SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_NONE])
		w._recompute_supply()
		var ai := opponent(level)
		ai.stands_in = true
		var early := 0
		var changed := 0
		for i in roundi(150.0 / SimDefs.TICK):
			ai.tick(w)
			w.step()
			for e: Array in w.events:
				if e[0] == SimWorld.EV_SLOT and int(e[1]) == 1:
					early += 1 if w.time < GangAi.HIS_CHOICE - 1.0 else 0
					changed += 1 if int(e[2]) == 0 else 0
		check(early == 0, "level %d gives him time to come back" % level)
		check(changed == 0 and w.gangs[1].slots[0] == SimDefs.DOCTRINE_MOBIL, "level %d keeps what he chose" % level)
		check(w.gangs[1].slots[1] != SimDefs.DOCTRINE_NONE, "level %d fills the free slot in the end" % level)
	clean_up()


# --- What they do with it ----------------------------------------------------

func test_they_know_what_hangs_on_a_sector() -> void:
	var w := yard()
	# A row from the headquarters over the press and the flea market to a
	# fort, and the press of the others behind it.
	for id: int in [1, 6, 5, 11]:
		w.sectors[id].owner = 0
	for id: int in [10, 8]:
		w.sectors[id].owner = 1
	w._recompute_supply()
	for level in LEVELS:
		var ai := opponent(level)
		ai._look_at_lines(w)
		check(ai._hangs[6] == 2 and ai._hangs[1] == 3 and ai._hangs[11] == 0, "level %d counts: %s" % [level, ai._hangs])
		check(ai._hangs[12] == 0 and ai._hangs[0] == 0, "nobody cuts off a headquarters")
	var ai := opponent(AiLevels.MEDIUM) as AiMedium
	ai._taste.resize(w.sectors.size())
	ai._taste.fill(1.0)
	check(ai._attack_target(w, w.gangs[1]) == 6, "a wave goes where it cuts off two at once")
	ai.cut = 0.0
	ai.prepare = 0.0
	check(ai._attack_target(w, w.gangs[1]) == 11, "although another one is closer")
	# With a second way over the workshop the fort does not hang on the
	# market any more, but on both of them together.
	w.sectors[3].owner = 0
	w._recompute_supply()
	ai._look_at_lines(w)
	check(ai._hangs[6] == 1 and ai._would_hang[3] == 1, "two sectors ahead: %s %s" % [ai._hangs, ai._would_hang])
	clean_up()


func test_the_hard_one_links_up_what_it_holds() -> void:
	var w := yard()
	# A fort, but nothing between it and the headquarters.
	w.sectors[5].owner = 0
	w._recompute_supply()
	var ai := opponent(AiLevels.HARD) as AiHard
	ai.gang = 0
	ai._look_at_lines(w)
	check(ai._joins[3] == PackedInt32Array([5]) and ai._joins[1].is_empty() and ai._joins[8].is_empty(), "the workshop links it: %s" % [ai._joins])
	w.gangs[0].slots[0] = SimDefs.DOCTRINE_FESTUNG
	var with := ai._worth(w, w.gangs[0], w.sectors[3])
	ai._joins[3] = PackedInt32Array()
	check(with > ai._worth(w, w.gangs[0], w.sectors[3]) + 1.0, "and is worth more for it")
	clean_up()


func test_a_tower_goes_where_somebody_may_come() -> void:
	var w := half_a_yard()
	w.cmd_set_slot(1, 0, SimDefs.DOCTRINE_FESTUNG)
	w.step()
	var ai := opponent(AiLevels.HARD)
	for i in 40:
		ai.tick(w)
		w.step()
	w.gangs[1].site_kinds.clear()
	w.gangs[1].site_places.clear()
	check(ai._plan_site(w, SimDefs.UNIT_TOASTERTURM, GangAi.NOBODY), "it finds a place")
	w.step()
	var g := w.gangs[1]
	check(g.site_kinds.size() == 1, "and the rules take it")
	if not g.site_kinds.is_empty():
		var s := w.sectors[w.map.sector_at(g.site_places[0])]
		var front := false
		for n in s.neighbors:
			front = front or w.sectors[n].owner != 1
		check(s.owner == 1 and front, "in an own sector at the front")
	clean_up()


func test_with_more_than_two_sides_they_go_for_headquarters() -> void:
	var map: SimMapData = load("res://maps/quad_yard.res")
	var nav := SimNav.new()
	nav.setup(map.navmesh)
	_navs.append(nav)
	var w := SimWorld.new()
	w.setup(map, nav, 5)
	var ai := opponent(AiLevels.MEDIUM)
	var homes: Array[SimSector] = []
	for g in w.gangs:
		homes.append(w.sectors[g.home_sector])
	var draws := func() -> Array[float]:
		var out: Array[float] = []
		for h in homes:
			out.append(0.0 if h.owner == ai.gang else ai._storm(w, h))
		return out
	check(draws.call() == [0.0, 0.0, 0.0, 0.0], "nobody storms a headquarters right from the start")
	w.time = GangAi.STORMS_FROM + 1.0
	check(draws.call() == [1.0, 0.0, 1.0, 1.0], "later all the others draw it in alike")
	for s in w.sectors:
		if s.owner == SimDefs.NEUTRAL and s.flag.distance_to(homes[2].flag) < 70.0:
			s.owner = 2
	w._recompute_supply()
	check(w.leader() == 2 and draws.call() == [1.0, 0.0, GangAi.LEADER_DRAWS, 1.0], "but the leader more than the rest")
	w.gangs[0].falls = 1
	check(draws.call()[0] == 0.0 and draws.call()[3] == 1.0, "whoever has lost a life is left alone")
	w.gangs[3].alive = false
	w.gangs[2].falls = 1
	check(draws.call()[0] == 1.0, "unless the others have, too")
	w.gangs[2].falls = 0
	w.time = GangAi.MERCY_UNTIL + 1.0
	check(draws.call()[0] == 1.0, "and near the end nobody is spared")
	var duel := yard()
	duel.time = GangAi.MERCY_UNTIL + 1.0
	check(opponent(AiLevels.HARD)._storm(duel, duel.sectors[duel.gangs[0].home_sector]) == 0.0, "in a duel the way leads there anyhow")


func test_whole_matches_with_everything_there_is() -> void:
	var built := {}
	var cast := 0
	# In the last match both keep to one doctrine, one that has towers and one
	# that has an ability to press.
	for m: Array in [[AiLevels.HARD, AiLevels.MEDIUM, -1, -1], [AiLevels.MEDIUM, AiLevels.EASY, -1, -1],
			[AiLevels.HARD, AiLevels.HARD, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_TECHNIK]]:
		var w := yard(int(m[0]) * 10 + int(m[1]))
		var ais: Array[GangAi] = []
		for g in w.gangs:
			var ai := AiLevels.make(int(m[g.id]))
			ai.setup(g.id, 11)
			ai.only = int(m[2 + g.id])
			ais.append(ai)
		var chose := [0, 0]
		while w.phase != SimWorld.PHASE_ENDED:
			for ai in ais:
				ai.tick(w)
			w.step()
			for e: Array in w.events:
				if e[0] == SimWorld.EV_BUILT:
					built[int(e[2])] = true
				elif e[0] == SimWorld.EV_ABILITY:
					cast += 1
				elif e[0] == SimWorld.EV_SLOT:
					chose[int(e[1])] += 1
		check(chose[0] > 0 and chose[1] > 0, "%s: both chose a doctrine" % [m])
		check(ais[0].orders < w.time and ais[1].orders < w.time, "%s: no more than an order a second" % [m])
	check(built.size() >= 8, "at least eight of the eleven kinds were built, not %d" % built.size())
	check(built.has(SimDefs.UNIT_TOASTERTURM), "towers among it")
	check(cast > 0, "abilities were used")
	clean_up()
