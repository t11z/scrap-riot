extends RefCounted
## Tests for the rules of the five doctrines: slots and levels, buildings,
## lobbed shots, jammers, abilities, and who sees what.

const ALL: Array[int] = [
	SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_TECHNIK,
	SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_FESTUNG,
]

var failures: Array[String] = []
var _current: String = ""


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


# --- Helpers -----------------------------------------------------------------

## A lane with these buildings, in fog, and nobody on it. Gang 0 holds the
## first `owned` sectors after its headquarters.
func lane(types: Array[int], owned: int = 0, slots: Array[int] = []) -> SimWorld:
	var w := TestMaps.world(TestMaps.lane(types))
	w.fog = true
	w.doctrines = ALL
	for b in w.bodies:
		b.dead = true
	w._remove_dead()
	for g in w.gangs:
		g.build_progress = -100000.0
	for i in owned:
		w.sectors[i + 1].owner = 0
	w._recompute_supply()
	for i in slots.size():
		w.cmd_set_slot(0, i, slots[i])
	w.step()
	return w


func add(w: SimWorld, gang: int, kind: int, pos: Vector2) -> SimBody:
	var b := w._spawn(w.gangs[gang], kind, w.gangs[gang].home_sector, 0, 1)
	b.pos = pos
	b.prev_pos = pos
	b.anchor = pos
	SimSight.refresh(w)
	return b


func run(w: SimWorld, seconds: float) -> Array:
	var all: Array = []
	for i in roundi(seconds / SimDefs.TICK):
		w.step()
		all.append_array(w.events)
	return all


func count(events: Array, type: int) -> int:
	var n := 0
	for e: Array in events:
		if e[0] == type:
			n += 1
	return n


func ids(b: SimBody) -> PackedInt32Array:
	return PackedInt32Array([b.id])


func own(w: SimWorld, sector: int, gang: int) -> Array:
	w.sectors[sector].owner = gang
	w._supply_dirty = true
	w._levels_dirty = true
	w.step()
	return w.events.duplicate()


# --- Slots and levels ----------------------------------------------------------

func test_the_flea_market_lifts_both_doctrines_by_a_level() -> void:
	var types: Array[int] = [SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MOBIL, SimDefs.SECTOR_MARKET]
	var slots: Array[int] = [SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MOBIL]
	var w := lane(types, 2, slots)
	var g := w.gangs[0]
	check(g.levels[slots[0]] == 1 and g.levels[slots[1]] == 1, "a building of each makes level 1")
	check(not w.unit_available(g, SimDefs.UNIT_DOSENWERFER), "no throwers yet")
	var ev := own(w, 3, 0)
	check(g.levels[slots[0]] == 2 and g.levels[slots[1]] == 2, "the market lifts both to level 2")
	check(count(ev, SimWorld.EV_LEVEL) == 2, "and says so for both")
	check(w.unit_available(g, SimDefs.UNIT_DOSENWERFER) and w.unit_available(g, SimDefs.UNIT_ROLLBRETT), "their second kinds are free")
	check(g.levels[SimDefs.DOCTRINE_TECHNIK] == 0, "a doctrine nobody uses stays at nothing")
	ev = own(w, 3, 1)
	check(g.levels[slots[0]] == 1 and g.levels[slots[1]] == 1, "whoever loses it falls back at once")
	check(count(ev, SimWorld.EV_LEVEL) == 2, "and hears it for both")
	# Held, but cut off: worth nothing.
	own(w, 3, 0)
	own(w, 2, 1)
	check(w.sectors[3].owner == 0 and not w.sectors[3].supplied, "the way to the market is cut")
	check(g.levels[slots[0]] == 1 and g.levels[slots[1]] == 0, "it lifts nobody without a way to it")


func test_the_flea_market_needs_a_building_beside_it() -> void:
	var types: Array[int] = [SimDefs.SECTOR_MARKET, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_FESTUNG]
	var w := lane(types, 1)
	var g := w.gangs[0]
	for d in ALL:
		check(not w.doctrine_available(g, d), "the market alone opens no doctrine")
		check(w.strength(g, d) == 0, "and has no level to give")
	own(w, 2, 0)
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_FESTUNG)
	w.step()
	check(g.levels[SimDefs.DOCTRINE_FESTUNG] == 2, "one fort and the market: level 2 from the start")
	own(w, 3, 0)
	check(g.levels[SimDefs.DOCTRINE_FESTUNG] == 3, "with the second fort level 3")
	check(w.strength(g, SimDefs.DOCTRINE_FESTUNG) == SimDefs.MAX_DOCTRINE_LEVEL, "and that is the top")


func test_nobody_steps_out_of_the_flea_market() -> void:
	var types: Array[int] = [SimDefs.DOCTRINE_MASSE, SimDefs.SECTOR_MARKET, SimDefs.DOCTRINE_MASSE]
	var slots: Array[int] = [SimDefs.DOCTRINE_MASSE]
	var w := lane(types, 2, slots)
	w.cmd_set_rally(0, w.sectors[2].flag, true)
	w.cmd_set_build(0, SimDefs.UNIT_BLECHKARREN)
	w.step()
	w.gangs[0].build_progress = w.build_time(w.gangs[0]) - SimDefs.TICK
	var ev := run(w, 0.3)
	var where := -1
	for e: Array in ev:
		if e[0] == SimWorld.EV_BUILT:
			where = int(e[4])
	check(where == 1, "carts come out of the press next to it, not out of sector %d" % where)


func test_each_doctrine_opens_its_kinds_level_by_level() -> void:
	for doctrine in ALL:
		var types: Array[int] = [doctrine, doctrine, doctrine]
		for owned in 4:
			var w := lane(types, owned, [doctrine])
			var g := w.gangs[0]
			check(g.levels[doctrine] == owned, "%s at level %d with %d sectors" % [SimDefs.DOCTRINE_KEYS[doctrine], g.levels[doctrine], owned])
			for d in SimDefs.units():
				if d.doctrine == doctrine:
					check(w.unit_available(g, d.kind) == (owned >= d.level), "%s with %d sectors" % [SimDefs.UNIT_KEYS[d.kind], owned])
				else:
					check(w.unit_available(g, d.kind) == (d.doctrine == SimDefs.DOCTRINE_NONE), "%s needs its own doctrine" % SimDefs.UNIT_KEYS[d.kind])


func test_a_slot_that_changes_rests_for_half_a_minute() -> void:
	var w := lane([SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_SICHT], 2, [SimDefs.DOCTRINE_MOBIL])
	var g := w.gangs[0]
	var buggy := add(w, 0, SimDefs.UNIT_BUGGY, Vector2(-90, 10))
	w.cmd_set_slot(0, 1, SimDefs.DOCTRINE_MOBIL)
	w.step()
	check(g.slots[1] == SimDefs.DOCTRINE_NONE, "no doctrine twice")
	w.cmd_set_slot(0, 1, SimDefs.DOCTRINE_SICHT)
	w.step()
	check(g.slots[1] == SimDefs.DOCTRINE_NONE, "none without its sector")
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_TECHNIK)
	w.step()
	check(g.levels[SimDefs.DOCTRINE_TECHNIK] == 0 and g.levels[SimDefs.DOCTRINE_MOBIL] == 0, "nothing while it changes")
	check(not w.unit_available(g, SimDefs.UNIT_BUGGY), "no new buggies")
	run(w, SimDefs.SLOT_SWITCH_LOCK - 0.5)
	check(g.levels[SimDefs.DOCTRINE_TECHNIK] == 0, "still nothing just before")
	run(w, 1.0)
	check(g.levels[SimDefs.DOCTRINE_TECHNIK] == 1, "then the new doctrine")
	check(w.body(buggy.id) != null, "the old buggy stays")
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_NONE)
	w.step()
	check(g.slots[0] == SimDefs.DOCTRINE_TECHNIK, "emptying a slot is no way around the wait")
	w.cmd_set_slot(0, 1, SimDefs.DOCTRINE_MOBIL)
	w.step()
	check(g.levels[SimDefs.DOCTRINE_MOBIL] == 1, "an empty slot is filled at once")


func test_a_crane_takes_two_cycles() -> void:
	var w := lane([SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_MASSE], 2, [SimDefs.DOCTRINE_TECHNIK])
	var g := w.gangs[0]
	g.build_progress = 0.0
	w.cmd_set_build(0, SimDefs.UNIT_MAGNETKRAN)
	run(w, SimDefs.BUILD_SECONDS + 1.0)
	check(w.bodies.is_empty(), "nothing after one cycle")
	run(w, SimDefs.BUILD_SECONDS)
	check(w.bodies.size() == 1 and w.bodies[0].kind == SimDefs.UNIT_MAGNETKRAN, "a crane after two")
	check(is_equal_approx(g.used_slots, 2.0), "it takes two slots")
	w.cmd_set_build(0, SimDefs.UNIT_STOERSENDER)
	run(w, SimDefs.BUILD_SECONDS + 0.2)
	check(w.bodies.size() == 2, "a jammer after one more")


func test_new_troops_appear_where_they_are_needed() -> void:
	var w := lane([SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_MOBIL], 3, [SimDefs.DOCTRINE_MOBIL])
	var g := w.gangs[0]
	check(w.spawn_sector_for(g, SimDefs.UNIT_BUGGY) == 0, "at home without a rally point")
	w.cmd_set_rally(0, Vector2(30, 0))
	w.step()
	check(w.spawn_sector_for(g, SimDefs.UNIT_BUGGY) == 3, "at the garage closest to the rally point")
	check(w.spawn_sector_for(g, SimDefs.UNIT_RABAUKEN) == 0, "Rabauken always come from home")
	w.sectors[2].owner = 1
	w._recompute_supply()
	check(w.spawn_sector_for(g, SimDefs.UNIT_BUGGY) == 1, "not at one that is cut off")


# --- Buildings -----------------------------------------------------------------

func test_a_tower_is_planned_built_and_taken_down() -> void:
	var w := lane([SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MASSE], 2, [SimDefs.DOCTRINE_FESTUNG])
	var g := w.gangs[0]
	g.build_progress = 0.0
	w.cmd_set_build(0, SimDefs.UNIT_TOASTERTURM)
	w.cmd_place(0, SimDefs.UNIT_TOASTERTURM, Vector2(-8, 10))
	var ev := run(w, 1.0)
	check(g.build_kind == SimDefs.UNIT_RABAUKEN, "a building is not built over and over like a troop")
	check(count(ev, SimWorld.EV_SITE) == 1 and g.site_kinds.size() == 1, "it is on the plan")
	ev = run(w, SimDefs.BUILD_SECONDS)
	check(count(ev, SimWorld.EV_BUILT) == 1 and w.bodies.size() == 1, "one building after one cycle")
	var tower := w.bodies[0]
	check(tower.kind == SimDefs.UNIT_TOASTERTURM and tower.pos == Vector2(-8, 10), "where it was planned")
	check(g.site_kinds.is_empty() and is_equal_approx(g.used_slots, 0.5), "off the plan, and it takes half a slot")
	run(w, SimDefs.BUILD_SECONDS)
	check(w.bodies.size() == 2 and w.bodies[1].kind == SimDefs.UNIT_RABAUKEN, "then troops again")
	w.cmd_move(0, ids(tower), Vector2(-20, 10))
	run(w, 1.0)
	check(tower.pos == Vector2(-8, 10), "it stays where it is")
	w.cmd_scrap(0, PackedInt32Array([tower.id, w.bodies[1].id]))
	ev = run(w, 0.1)
	check(count(ev, SimWorld.EV_SCRAPPED) == 1 and w.bodies.size() == 1, "taken down, and only the building")
	check(is_equal_approx(g.used_slots, 1.0), "its slot is free")


func test_where_a_tower_may_stand() -> void:
	var w := lane([SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MASSE], 2, [SimDefs.DOCTRINE_FESTUNG])
	var kind := SimDefs.UNIT_TOASTERTURM
	check(w.place_for(0, kind, Vector2(-8, 10)).is_finite(), "in an own sector")
	check(not w.place_for(0, kind, Vector2(48, 12)).is_finite(), "not in one of nobody")
	check(not w.place_for(0, kind, Vector2(1, 1)).is_finite(), "not at the flag")
	check(not w.place_for(0, kind, Vector2(-24, 3)).is_finite(), "not in a passage")
	check(not w.place_for(1, kind, Vector2(90, 12)).is_finite(), "not without the doctrine")
	check(not w.place_for(0, SimDefs.UNIT_RABAUKEN, Vector2(-8, 10)).is_finite(), "no troops")
	check(not w.place_for(0, kind, Vector2(NAN, 0)).is_finite(), "nowhere is no place")
	add(w, 0, kind, Vector2(-8, 10))
	check(not w.place_for(0, kind, Vector2(-5, 10)).is_finite(), "not right beside another")
	check(w.place_for(0, kind, Vector2(-8, 19)).is_finite(), "with a gap it is fine")
	w.cmd_place(0, kind, Vector2(-8, 19))
	w.step()
	check(not w.place_for(0, kind, Vector2(-6, 20)).is_finite(), "nor beside a planned one")
	w.cmd_cancel_site(0, Vector2(-7, 18))
	w.step()
	check(w.gangs[0].site_kinds.is_empty(), "a plan can be taken back")
	for i in 5:
		w.cmd_place(0, kind, Vector2(-60.0 + float(i) * 9.0, 22))
	w.step()
	check(w.gangs[0].site_kinds.size() == SimDefs.SITES, "only so many at a time, %d" % w.gangs[0].site_kinds.size())


func test_the_rules_say_why_a_place_is_no_good() -> void:
	var w := lane([SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MASSE], 2, [SimDefs.DOCTRINE_FESTUNG])
	var g := w.gangs[0]
	var tower := SimDefs.UNIT_TOASTERTURM
	var wall := SimDefs.UNIT_REIFENWALL
	check(SimSites.problem(w, g, tower, Vector2(-8, 10)) == &"", "a good place")
	check(SimSites.problem(w, g, tower, Vector2(48, 12)) == &"ground", "land of nobody")
	check(SimSites.problem(w, g, tower, Vector2(1, 1)) == &"room", "at the flag")
	check(SimSites.problem(w, g, wall, Vector2(24, 0)) == &"", "a passage")
	check(SimSites.problem(w, g, wall, Vector2(0, 0)) == &"gate", "no passage near")
	add(w, 0, wall, Vector2(24, 0)).gate = SimSites.gate_near(w, g, Vector2(24, 0))
	check(SimSites.problem(w, g, wall, Vector2(24, 0)) == &"room", "a passage that is closed already")
	for i in SimDefs.SITES:
		w.cmd_place(0, tower, Vector2(-60.0 + float(i) * 9.0, 22))
	w.step()
	check(SimSites.problem(w, g, tower, Vector2(-8, 10)) == &"full", "enough on the plan")


func test_a_plan_is_given_up_with_its_sector() -> void:
	var w := lane([SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MASSE], 2, [SimDefs.DOCTRINE_FESTUNG])
	w.cmd_place(0, SimDefs.UNIT_TOASTERTURM, w.sectors[1].flag + Vector2(8, 0))
	w.cmd_place(0, SimDefs.UNIT_TOASTERTURM, w.sectors[2].flag + Vector2(8, 0))
	w.step()
	check(w.gangs[0].site_kinds.size() == 2, "two towers planned")
	w.sectors[2].owner = 1
	w._recompute_supply()
	var ev := run(w, 0.1)
	check(w.gangs[0].site_kinds.size() == 1 and w.gangs[0].site_places[0] == w.sectors[1].flag + Vector2(8, 0), "the one in the lost sector is given up")
	check(count(ev, SimWorld.EV_SITE) == 1, "and says so")


func test_a_wall_stops_what_runs_on_wheels() -> void:
	var w := lane([SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MASSE], 2, [SimDefs.DOCTRINE_FESTUNG])
	var g := w.gangs[0]
	g.build_progress = SimDefs.BUILD_SECONDS - 0.2
	w.cmd_place(0, SimDefs.UNIT_REIFENWALL, Vector2(25, 3))
	run(w, 0.5)
	g.build_progress = -100000.0
	var wall := w.bodies[0]
	check(wall.def.wall and wall.pos == Vector2(24, 0) and is_equal_approx(wall.half, 7.0), "it fills the passage")
	check(not w.place_for(0, SimDefs.UNIT_REIFENWALL, Vector2(24, 0)).is_finite(), "one is enough for a passage")
	var cart := add(w, 1, SimDefs.UNIT_BLECHKARREN, Vector2(34, -2))
	var buggy := add(w, 1, SimDefs.UNIT_BUGGY, Vector2(40, 3))
	var stones := add(w, 1, SimDefs.UNIT_RABAUKEN, Vector2(34, 6))
	var drone := add(w, 1, SimDefs.UNIT_DROHNE, Vector2(34, -6))
	for b: SimBody in [cart, buggy, stones, drone]:
		w.cmd_move(1, ids(b), Vector2(10, b.pos.y))
	run(w, 6.0)
	check(cart.pos.x > wall.pos.x and buggy.pos.x > wall.pos.x, "cart at %.1f and buggy at %.1f are held up" % [cart.pos.x, buggy.pos.x])
	check(stones.pos.x < wall.pos.x and drone.pos.x < wall.pos.x, "feet and wings get past it")
	check(wall.hp < wall.def.hp, "they hammer at it, %.0f left" % wall.hp)
	wall.hp = 1.0
	run(w, 6.0)
	check(w.body(wall.id) == null, "until it breaks")
	check(cart.pos.x < 12.0 and buggy.pos.x < 12.0, "and then they go on, to %.1f and %.1f" % [cart.pos.x, buggy.pos.x])


func test_own_vehicles_pass_their_wall_and_climbers_are_slow() -> void:
	var w := lane([SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MASSE], 2, [SimDefs.DOCTRINE_FESTUNG])
	w.gangs[0].build_progress = SimDefs.BUILD_SECONDS - 0.2
	w.cmd_place(0, SimDefs.UNIT_REIFENWALL, Vector2(24, 0))
	run(w, 0.5)
	w.gangs[0].build_progress = -100000.0
	var cart := add(w, 0, SimDefs.UNIT_BLECHKARREN, Vector2(18, 0))
	w.cmd_move(0, ids(cart), Vector2(30, 0))
	run(w, 2.6)
	check(cart.pos.x > 29.0, "the own cart drives through, to %.1f" % cart.pos.x)
	cart.dead = true
	var climber := add(w, 1, SimDefs.UNIT_DOSENWERFER, Vector2(30, 5))
	w.cmd_move(1, ids(climber), Vector2(18, 5))
	run(w, 2.0)
	check(climber.pos.x > 18.5, "a climber needs longer than on open ground")
	run(w, 1.5)
	check(climber.pos.x < 18.5, "but gets over it, to %.1f" % climber.pos.x)


func test_troops_get_around_a_tower() -> void:
	for kind: int in [SimDefs.UNIT_RABAUKEN, SimDefs.UNIT_BUGGY, SimDefs.UNIT_MAGNETKRAN]:
		var w := lane([SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MASSE], 2, [SimDefs.DOCTRINE_FESTUNG])
		add(w, 0, SimDefs.UNIT_TOASTERTURM, Vector2(-10, 12))
		var b := add(w, 0, kind, Vector2(-20, 12))
		w.cmd_move(0, ids(b), Vector2(2, 12))
		run(w, 22.0 / b.def.speed + 1.5)
		check(b.pos.distance_to(Vector2(2, 12)) < 0.6, "%s got to %s" % [SimDefs.UNIT_KEYS[kind], b.pos])


# --- Weapons ---------------------------------------------------------------------

func test_a_lobbed_shot_lands_where_the_target_stood() -> void:
	var w := lane([SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE], 0)
	add(w, 0, SimDefs.UNIT_DROHNE, Vector2(10, 0)).hp = 100000.0
	var thrower := add(w, 0, SimDefs.UNIT_KATAPULT, Vector2(-14, 0))
	var crowd: Array[SimBody] = []
	for i in 4:
		crowd.append(add(w, 1, SimDefs.UNIT_DOSENWERFER, Vector2(12.0 + float(i % 2) * 2.4, float(i / 2) * 2.4)))
		crowd[i].ignore_until = 100000
	var ev := run(w, 1.6)
	check(count(ev, SimWorld.EV_LOB) == 1 and count(ev, SimWorld.EV_IMPACT) == 1, "one shot, one impact")
	var each := thrower.def.damage * thrower.def.crowd / float(crowd.size())
	for b in crowd:
		check(is_equal_approx(b.hp, b.def.hp - each), "the crowd shares what the shot does, %.0f left" % b.hp)
	for b in crowd:
		b.dead = true
	var quick := add(w, 1, SimDefs.UNIT_BUGGY, Vector2(12, -20))
	w.cmd_move(1, ids(quick), Vector2(12, 24))
	ev = run(w, 2.6)
	check(count(ev, SimWorld.EV_LOB) >= 1, "it fires at the buggy as well")
	check(is_equal_approx(quick.hp, quick.def.hp), "and misses it, %.0f left" % quick.hp)


func test_a_catapult_fires_only_when_standing_and_not_at_its_feet() -> void:
	var w := lane([SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE], 0)
	add(w, 0, SimDefs.UNIT_DROHNE, Vector2(8, 0)).hp = 100000.0
	var thrower := add(w, 0, SimDefs.UNIT_KATAPULT, Vector2(-14, 0))
	var foe := add(w, 1, SimDefs.UNIT_REIFENWALL, Vector2(12, 0))
	w.cmd_move(0, ids(thrower), Vector2(-14, 14))
	check(count(run(w, 3.0), SimWorld.EV_LOB) == 0, "not on the march")
	check(count(run(w, 5.0), SimWorld.EV_LOB) > 0, "but as soon as it stands, also at walls")
	foe.dead = true
	var near := add(w, 1, SimDefs.UNIT_DOSENWERFER, thrower.pos + Vector2(6, 0))
	near.hp = 100000.0
	run(w, 1.0)
	check(count(run(w, 5.0), SimWorld.EV_LOB) == 0, "nothing at what is too close")


func test_a_catapult_needs_somebody_who_sees() -> void:
	var w := lane([SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE], 0)
	add(w, 0, SimDefs.UNIT_KATAPULT, Vector2(-14, 0))
	var foe := add(w, 1, SimDefs.UNIT_TOASTERTURM, Vector2(13, 0))
	check(count(run(w, 5.0), SimWorld.EV_LOB) == 0, "it does not see that far itself")
	add(w, 0, SimDefs.UNIT_DROHNE, Vector2(-10, 5))
	check(count(run(w, 5.0), SimWorld.EV_LOB) > 0, "with a drone it hits")
	check(foe.hp < foe.def.hp, "%.0f left" % foe.hp)


func test_a_drone_is_hit_by_shots_only() -> void:
	var w := lane([SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE], 0)
	var drone := add(w, 0, SimDefs.UNIT_DROHNE, Vector2(0, 14))
	var cart := add(w, 1, SimDefs.UNIT_BLECHKARREN, Vector2(4, 14))
	run(w, 3.0)
	check(is_equal_approx(drone.hp, drone.def.hp), "a cart cannot reach it")
	cart.dead = true
	add(w, 1, SimDefs.UNIT_RABAUKEN, Vector2(6, 14))
	run(w, 6.0)
	check(w.body(drone.id) == null, "stones bring it down")
	# And it takes no flags.
	drone = add(w, 0, SimDefs.UNIT_DROHNE, Vector2(48, 2))
	run(w, 1.0)
	check(w.sectors[3].cap_progress == 0.0, "it takes no flag")


# --- Sight -----------------------------------------------------------------------

func test_everybody_sees_only_where_somebody_looks() -> void:
	var w := lane([SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE], 1)
	var scout := add(w, 0, SimDefs.UNIT_RABAUKEN, Vector2(0, 9))
	var foe := add(w, 1, SimDefs.UNIT_RABAUKEN, Vector2(40, 9))
	run(w, 0.5)
	check(not w.sees_body(0, foe) and not w.sees_body(1, scout), "too far away for both")
	check(w.sees_body(0, scout) and w.sees_body(1, foe), "everybody sees himself")
	check(w.sees(0, Vector2(-48, 20)), "a supplied sector sees for its gang")
	check(w.sees(0, Vector2(-96, 30)), "and so does the headquarters")
	check(not w.sees(1, Vector2(-48, 20)), "but not for the others")
	w.sectors[1].owner = 0
	w.sectors[1].supplied = false
	SimSight.refresh(w)
	check(not w.sees(0, Vector2(-48, 20)), "a sector that is cut off sees nothing")
	foe.pos = Vector2(20, 9)
	SimSight.refresh(w)
	check(w.sees_body(0, foe), "close by it is seen")
	foe.pos = Vector2(23, 9)
	SimSight.refresh(w)
	check(w.sees_body(0, foe), "at the very edge it does not flicker")
	foe.pos = Vector2(26, 9)
	SimSight.refresh(w)
	check(not w.sees_body(0, foe), "and then it is gone")
	w.fog = false
	check(w.sees_body(0, foe) and w.sees(0, Vector2(90, 0)), "without fog everything is seen")


func test_doctrine_sicht_sees_farther() -> void:
	var w := lane([SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MASSE], 1)
	var b := add(w, 0, SimDefs.UNIT_RABAUKEN, Vector2(0, 0))
	check(not w.sees(0, Vector2(25, 0)), "too far without it")
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_SICHT)
	run(w, 0.5)
	check(w.sees(0, Vector2(25, 0)), "with it that is close enough")
	check(is_equal_approx(SimSight.sight_of(w, b), b.def.sight * SimDefs.SICHT_FACTOR), "every eye gets better")


func test_a_troop_does_not_aim_at_what_nobody_sees() -> void:
	var w := lane([SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MASSE], 0)
	var a := add(w, 0, SimDefs.UNIT_RABAUKEN, Vector2(0, 0))
	var b := add(w, 1, SimDefs.UNIT_RABAUKEN, Vector2(60, 0))
	w.cmd_attack(0, ids(a), b.id)
	run(w, 1.0)
	check(a.order == SimWorld.ORDER_IDLE, "no order on somebody out of sight")
	b.pos = Vector2(18, 0)
	b.hp = 100000.0
	SimSight.refresh(w)
	w.cmd_attack(0, ids(a), b.id)
	run(w, 0.3)
	check(a.order == SimWorld.ORDER_ATTACK, "but on one in sight")
	b.pos = Vector2(70, 0)
	b.anchor = b.pos
	run(w, 8.0)
	check(a.order == SimWorld.ORDER_IDLE and a.pos.x > 12.0 and a.pos.x < 24.0, "it looks where he was last and stays there, at %.1f" % a.pos.x)


func test_whoever_hits_somebody_shows_himself() -> void:
	var w := lane([SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE], 0)
	add(w, 0, SimDefs.UNIT_DROHNE, Vector2(-16, 0))
	var thrower := add(w, 0, SimDefs.UNIT_KATAPULT, Vector2(-14, 0))
	var victim := add(w, 1, SimDefs.UNIT_TOASTERTURM, Vector2(14, 0))
	check(not w.sees_body(1, thrower), "the tower does not see the catapult")
	while victim.hp >= victim.def.hp and w.time < 10.0:
		w.step()
	w.step()
	check(w.sees_body(1, thrower), "but once it has been hit")
	thrower.dead = false
	thrower.reload = 100000
	run(w, SimDefs.SHOWN_SECONDS + 0.5)
	check(not w.sees_body(1, thrower), "for a moment only")


func test_a_jammer_blinds_and_shortens() -> void:
	var w := lane([SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_MASSE, SimDefs.DOCTRINE_MASSE], 0)
	var tower := add(w, 1, SimDefs.UNIT_TOASTERTURM, Vector2(0, 14))
	var guest := add(w, 0, SimDefs.UNIT_RABAUKEN, Vector2(-15, 14))
	check(w.sees_body(1, guest), "the tower sees a guest")
	check(is_equal_approx(w.range_of(tower), 16.0), "and reaches him")
	var jammer := add(w, 0, SimDefs.UNIT_STOERSENDER, Vector2(-14, 10))
	jammer.reload = 100000
	check(not w.sees_body(1, guest) and not w.sees_body(1, jammer), "not in the noise")
	check(tower.jammed and w.range_of(tower) < 10.0, "and its range is down to %.1f" % w.range_of(tower))
	check(not guest.jammed and is_equal_approx(w.range_of(guest), 10.0), "the own side is not disturbed")
	guest.pos = Vector2(-7, 14)
	SimSight.refresh(w)
	check(w.sees_body(1, guest), "right in front of its nose it does see him")
	jammer.stunned_until = w.tick + 100
	SimSight.refresh(w)
	check(not tower.jammed, "a jammer without current jams nobody")


# --- Abilities -------------------------------------------------------------------

func _with_level_3(doctrine: int) -> SimWorld:
	return lane([doctrine, doctrine, doctrine], 3, [doctrine])


func test_the_mark_lays_a_sector_open() -> void:
	var w := _with_level_3(SimDefs.DOCTRINE_SICHT)
	var foe := add(w, 1, SimDefs.UNIT_RABAUKEN, Vector2(108, 20))
	run(w, 0.4)
	check(not w.sees_body(0, foe), "hidden at home")
	w.cmd_ability(0, SimDefs.DOCTRINE_SICHT, Vector2(90, -5))
	var ev := run(w, 0.4)
	check(count(ev, SimWorld.EV_ABILITY) == 1 and w.gangs[0].mark_sector == 4, "the sector is marked")
	check(w.sees_body(0, foe), "and lies open")
	run(w, SimDefs.MARK_SECONDS + 0.4)
	check(not w.sees_body(0, foe), "for ten seconds")
	w.cmd_ability(0, SimDefs.DOCTRINE_SICHT, Vector2(90, -5))
	check(count(run(w, 0.4), SimWorld.EV_ABILITY) == 0, "not twice in a row")
	run(w, SimDefs.ABILITY_SECONDS)
	w.cmd_ability(0, SimDefs.DOCTRINE_SICHT, Vector2(90, -5))
	check(count(run(w, 0.4), SimWorld.EV_ABILITY) == 1, "but after a while again")


func test_the_turbo_speeds_up_what_runs_on_wheels() -> void:
	var w := _with_level_3(SimDefs.DOCTRINE_MOBIL)
	var buggy := add(w, 0, SimDefs.UNIT_BUGGY, Vector2(-60, 14))
	var stones := add(w, 0, SimDefs.UNIT_RABAUKEN, Vector2(-60, 20))
	w.cmd_ability(0, SimDefs.DOCTRINE_MOBIL)
	w.step()
	w.cmd_move(0, ids(buggy), Vector2(60, 14))
	w.cmd_move(0, ids(stones), Vector2(60, 20))
	run(w, 2.0)
	check(absf(buggy.pos.x + 60.0 - buggy.def.speed * SimDefs.TURBO_FACTOR * 2.0) < 2.0, "the buggy got %.0f metres far" % (buggy.pos.x + 60.0))
	check(absf(stones.pos.x + 60.0 - stones.def.speed * 2.0) < 1.0, "Rabauken have no wheels")


func test_a_short_circuit_stops_machines_and_buildings() -> void:
	var w := _with_level_3(SimDefs.DOCTRINE_TECHNIK)
	var tower := add(w, 1, SimDefs.UNIT_TOASTERTURM, Vector2(0, 14))
	var far := add(w, 1, SimDefs.UNIT_TOASTERTURM, Vector2(40, 14))
	var stones := add(w, 1, SimDefs.UNIT_RABAUKEN, Vector2(4, 14))
	var guest := add(w, 0, SimDefs.UNIT_RABAUKEN, Vector2(-8, 14))
	guest.hp = 100000.0
	stones.reload = 100000
	w.cmd_ability(0, SimDefs.DOCTRINE_TECHNIK, Vector2(-2, 14))
	w.step()
	check(tower.stunned_until > w.tick and far.stunned_until == 0 and stones.stunned_until == 0, "the machine in the circle, nobody else")
	var ev := run(w, SimDefs.SHORT_SECONDS - 0.5)
	var shots := 0
	for e: Array in ev:
		if e[0] == SimWorld.EV_FIRE and e[1] == tower.id:
			shots += 1
	check(shots == 0, "it does not fire")
	run(w, 2.0)
	check(guest.hp < 100000.0, "after five seconds it does")


func test_everything_mends_itself_in_a_fortress() -> void:
	var w := _with_level_3(SimDefs.DOCTRINE_FESTUNG)
	var tower := add(w, 0, SimDefs.UNIT_TOASTERTURM, Vector2(0, 14))
	var away := add(w, 0, SimDefs.UNIT_RABAUKEN, Vector2(90, 20))
	tower.hp = 100.0
	away.hp = 50.0
	var ev := run(w, 10.0)
	check(is_equal_approx(tower.hp, 100.0 + tower.def.hp * SimDefs.MEND_PER_SECOND * 10.0), "the tower is at %.0f" % tower.hp)
	check(count(ev, SimWorld.EV_MENDED) == 10, "and one can see it")
	check(is_equal_approx(away.hp, 50.0), "not in the land of others")


# --- All together ----------------------------------------------------------------

func test_the_same_orders_give_the_same_match() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var w := TestMaps.world(TestMaps.duel(), 77)
		w.fog = true
		w.doctrines = ALL
		for b in w.bodies:
			w.cmd_move(b.gang, ids(b), Vector2(0, 0), true)
		for g in w.gangs:
			for kind in range(1, SimDefs.UNIT_COUNT):
				if not SimDefs.unit(kind).structure:
					var b := w._spawn(g, kind, g.home_sector, kind, SimDefs.UNIT_COUNT)
					w.cmd_move(g.id, ids(b), Vector2(0, 0), true)
		run(w, 60.0)
		hashes.append(w.state_hash())
	check(hashes[0] == hashes[1], "both runs end alike")
