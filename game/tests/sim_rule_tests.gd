extends RefCounted
## Rule tests for the simulation. They run without graphics:
##   godot --headless --path game --script res://tests/run_tests.gd

## The three kinds that play rock, paper, scissors among themselves.
const RING: Array[int] = [SimDefs.UNIT_RABAUKEN, SimDefs.UNIT_BLECHKARREN, SimDefs.UNIT_DOSENWERFER]

var failures: Array[String] = []
var _current: String = ""


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


func approx(a: float, b: float, eps: float = 0.11) -> bool:
	return absf(a - b) <= eps


# --- Helpers -----------------------------------------------------------------

func run(w: SimWorld, seconds: float) -> Array:
	var all: Array = []
	var steps := roundi(seconds / SimDefs.TICK)
	for i in steps:
		w.step()
		all.append_array(w.events)
	return all


func has_event(events: Array, type: int) -> bool:
	for e: Array in events:
		if e[0] == type:
			return true
	return false


func bodies_of(w: SimWorld, gang: int) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for b in w.bodies:
		if b.gang == gang:
			out.append(b)
	return out


func ids_of(list: Array[SimBody]) -> PackedInt32Array:
	var out := PackedInt32Array()
	for b in list:
		out.append(b.id)
	return out


## Put a body somewhere without walking, to set up a scene.
func place(b: SimBody, pos: Vector2) -> void:
	b.pos = pos
	b.prev_pos = pos
	b.anchor = pos
	b.path = PackedVector3Array()
	b.path_i = 0


## Give a gang a sector directly.
func give(w: SimWorld, sector: int, gang: int) -> void:
	w.sectors[sector].owner = gang
	w.sectors[sector].cap_progress = 0.0
	w._recompute_supply()
	w._recompute_levels()


## Move every body of a gang far out of the way, into its own corner.
func park(w: SimWorld, gang: int) -> void:
	var x := -110.0 if gang == 0 else 110.0
	var i := 0
	for b in bodies_of(w, gang):
		place(b, Vector2(x, -24.0 + float(i) * 4.0))
		i += 1


# --- Tests -------------------------------------------------------------------

func test_setup_gives_three_troops_and_a_supplied_home() -> void:
	var w := TestMaps.world(TestMaps.line())
	check(w.gangs.size() == 2, "two gangs")
	for g in w.gangs:
		check(bodies_of(w, g.id).size() == 3, "gang %d starts with three troops" % g.id)
		check(approx(g.used_slots, 3.0), "three troop slots in use")
		check(w.sectors[g.home_sector].owner == g.id, "owns its home sector")
		check(w.sectors[g.home_sector].supplied, "home sector is supplied")
		check(g.supplied_count == 1, "one supplied sector")
	check(w.sectors[2].owner == SimDefs.NEUTRAL, "middle sector starts neutral")


func test_counter_wheel_has_ten_relations() -> void:
	var wins := 0
	for a in SimDefs.DOCTRINE_COUNT:
		var beaten := 0
		for b in SimDefs.DOCTRINE_COUNT:
			if SimDefs.beats(a, b):
				beaten += 1
				check(not SimDefs.beats(b, a), "no relation runs both ways")
		check(beaten == 2, "every doctrine beats exactly two")
		wins += beaten
	check(wins == 10, "ten relations in total")
	check(SimDefs.beats(SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_FESTUNG), "Technik beats Festung")
	check(SimDefs.beats(SimDefs.DOCTRINE_FESTUNG, SimDefs.DOCTRINE_MOBIL), "Festung beats Mobilitaet")
	check(SimDefs.beats(SimDefs.DOCTRINE_MOBIL, SimDefs.DOCTRINE_TECHNIK), "Mobilitaet beats Technik")
	check(SimDefs.beats(SimDefs.DOCTRINE_SICHT, SimDefs.DOCTRINE_MASSE), "Sicht beats Masse")


func test_production_builds_every_twenty_seconds_up_to_the_cap() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	run(w, 19.5)
	check(bodies_of(w, 0).size() == 3, "nothing built before 20 s")
	var ev := run(w, 1.0)
	check(bodies_of(w, 0).size() == 4, "fourth troop after 20 s")
	check(has_event(ev, SimWorld.EV_BUILT), "build event")
	for i in 12:
		park(w, 0)
		park(w, 1)
		run(w, 20.0)
	check(approx(w.gangs[0].used_slots, SimDefs.TROOP_CAP), "production rests at 12 troops, got %.1f" % w.gangs[0].used_slots)
	check(bodies_of(w, 0).size() == 12, "twelve bodies")
	# Losing one troop makes room, and the finished cycle delivers at once.
	var victim := bodies_of(w, 0)[0]
	w._damage(victim, 9999.0, 0, 1, Vector2.ZERO)
	run(w, 0.3)
	check(bodies_of(w, 0).size() == 12, "a lost troop is replaced by the waiting cycle")


func test_the_build_cycle_can_be_set_for_a_trial() -> void:
	var w := TestMaps.world(TestMaps.line())
	w.build_seconds = 15.0
	park(w, 0)
	park(w, 1)
	run(w, 14.5)
	check(bodies_of(w, 0).size() == 3, "nothing built before 15 s")
	run(w, 1.0)
	check(bodies_of(w, 0).size() == 4 and bodies_of(w, 1).size() == 4, "both gangs build after 15 s")


func test_capture_takes_five_seconds_and_supplies_the_sector() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 1)
	var mine := bodies_of(w, 0)
	place(mine[0], w.sectors[1].flag + Vector2(2, 0))
	run(w, 4.8)
	check(w.sectors[1].owner == SimDefs.NEUTRAL, "not taken before 5 s")
	check(w.sectors[1].cap_progress > 4.0, "bar is filling")
	var ev := run(w, 0.4)
	check(w.sectors[1].owner == 0, "taken after 5 s")
	check(w.sectors[1].supplied, "adjacent to home, so supplied")
	check(has_event(ev, SimWorld.EV_CAPTURED), "capture event")
	check(w.gangs[0].supplied_count == 2, "two supplied sectors")


func test_capture_rests_while_both_sides_stand_at_the_flag() -> void:
	var w := TestMaps.world(TestMaps.line())
	var a := bodies_of(w, 0)[0]
	var b := bodies_of(w, 1)[0]
	place(a, w.sectors[2].flag + Vector2(-3, 0))
	run(w, 2.0)
	var before := w.sectors[2].cap_progress
	check(before > 1.5, "bar filled for two seconds")
	# The enemy steps in. Keep both from shooting each other to bits.
	a.hp = 100000.0
	b.hp = 100000.0
	place(b, w.sectors[2].flag + Vector2(3, 0))
	run(w, 3.0)
	check(w.sectors[2].contested, "flag is contested")
	check(approx(w.sectors[2].cap_progress, before, 0.21), "bar rests while contested")
	check(w.sectors[2].owner == SimDefs.NEUTRAL, "nobody takes a contested flag")


func test_capture_progress_drains_after_leaving() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 1)
	var a := bodies_of(w, 0)[0]
	place(a, w.sectors[2].flag)
	run(w, 3.0)
	place(a, Vector2(-110, 20))
	run(w, 1.0)
	check(approx(w.sectors[2].cap_progress, 2.0, 0.21), "bar drains at one second per second")
	run(w, 3.0)
	check(w.sectors[2].cap_progress <= 0.0, "bar is empty again")
	check(w.sectors[2].cap_gang == SimDefs.NEUTRAL, "nobody is capturing")


func test_cut_off_sector_is_unsupplied_and_falls_twice_as_fast() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	give(w, 1, 0)
	give(w, 2, 0)
	run(w, 0.2)
	check(w.sectors[2].supplied, "chain home-1-2 is supplied")
	check(w.gangs[0].supplied_count == 3, "three supplied sectors")
	# The enemy takes the link in the middle of the chain.
	give(w, 1, 1)
	check(has_event(w.events, SimWorld.EV_SUPPLY), "supply event")
	run(w, 0.2)
	check(not w.sectors[2].supplied, "sector 2 lost its supply line")
	check(w.gangs[0].supplied_count == 1, "only the home sector still counts")
	check(not w.sectors[1].supplied, "enemy sector 1 has no line to its own home either")
	# An unsupplied sector is taken in half the time.
	var raider := bodies_of(w, 1)[0]
	place(raider, w.sectors[2].flag)
	run(w, 2.3)
	check(w.sectors[2].owner == 0, "not yet taken after 2.3 s")
	run(w, 0.4)
	check(w.sectors[2].owner == 1, "taken after 2.5 s instead of 5")


func test_masse_slot_unlocks_carts_and_levels_follow_sectors() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var g := w.gangs[0]
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_MASSE)
	run(w, 0.2)
	check(g.slots[0] == SimDefs.DOCTRINE_NONE, "no slot without a scrap press")
	give(w, 1, 0)
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_MASSE)
	var ev := run(w, 0.2)
	check(g.slots[0] == SimDefs.DOCTRINE_MASSE, "slot takes Masse with one press")
	check(g.levels[SimDefs.DOCTRINE_MASSE] == 1, "level 1")
	check(has_event(ev, SimWorld.EV_LEVEL), "level event")
	check(w.unit_available(g, SimDefs.UNIT_BLECHKARREN), "carts unlocked")
	check(not w.unit_available(g, SimDefs.UNIT_DOSENWERFER), "throwers need level 2")
	# Carts come two per cycle and take half a slot each.
	w.cmd_set_build(0, SimDefs.UNIT_BLECHKARREN)
	var before := g.used_slots
	run(w, 20.2)
	var carts := 0
	for b in bodies_of(w, 0):
		if b.kind == SimDefs.UNIT_BLECHKARREN:
			carts += 1
	check(carts == 2, "two carts per build cycle, got %d" % carts)
	check(approx(g.used_slots, before + 1.0), "two carts take one troop slot")
	give(w, 2, 0)
	run(w, 0.2)
	check(g.levels[SimDefs.DOCTRINE_MASSE] == 2, "level 2 with two presses")
	check(w.unit_available(g, SimDefs.UNIT_DOSENWERFER), "throwers unlocked")
	give(w, 3, 0)
	run(w, 0.2)
	check(g.levels[SimDefs.DOCTRINE_MASSE] == 3, "level 3 with three presses")
	check(w.batch_size(g, SimDefs.UNIT_RABAUKEN) == 2, "Nachschubwelle doubles every batch")
	check(w.batch_size(g, SimDefs.UNIT_BLECHKARREN) == 4, "four carts per cycle at level 3")
	# Losing the supply line takes the level away again.
	give(w, 1, 1)
	run(w, 0.2)
	check(g.levels[SimDefs.DOCTRINE_MASSE] == 0, "no supplied press, no level")
	check(not w.unit_available(g, SimDefs.UNIT_BLECHKARREN), "carts locked again")


func test_doctrine_units_can_appear_at_their_sector() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	give(w, 1, 0)
	give(w, 2, 0)
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_MASSE)
	w.cmd_set_build(0, SimDefs.UNIT_BLECHKARREN)
	w.cmd_set_spawn(0, SimDefs.DOCTRINE_MASSE, 2)
	run(w, 0.2)
	w.cmd_set_build(0, SimDefs.UNIT_BLECHKARREN)
	run(w, 20.2)
	var near := 0
	for b in bodies_of(w, 0):
		if b.kind == SimDefs.UNIT_BLECHKARREN and b.pos.distance_to(w.sectors[2].spawn) < 6.0:
			near += 1
	check(near == 2, "carts appear at the chosen press, got %d" % near)
	check(w.spawn_sector_for(w.gangs[0], SimDefs.UNIT_RABAUKEN) == w.gangs[0].home_sector, "base troops appear at home")


func test_move_order_walks_and_arrives() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 1)
	var mine := bodies_of(w, 0)
	var goal := Vector2(-40, 10)
	w.cmd_move(0, ids_of(mine), goal)
	run(w, 1.0)
	check(mine[0].moving, "troops walk after a move order")
	run(w, 14.0)
	for b in mine:
		check(b.pos.distance_to(goal) < 6.0, "troop %d reached the goal area" % b.id)
		check(b.order == SimWorld.ORDER_IDLE, "troop %d is idle after arriving" % b.id)
	# Nobody stands inside somebody else.
	for i in mine.size():
		for j in range(i + 1, mine.size()):
			check(w.hull_distance(mine[i], mine[j]) > -0.4, "troops do not overlap")


func test_equal_troops_trade_damage_and_numbers_win() -> void:
	var w := TestMaps.world(TestMaps.line())
	var a := bodies_of(w, 0)
	var b := bodies_of(w, 1)
	park(w, 0)
	park(w, 1)
	# Two against one, well inside weapon range.
	place(a[0], Vector2(0, -3))
	place(a[1], Vector2(0, 3))
	place(b[0], Vector2(8, 0))
	var ev := run(w, 12.0)
	check(has_event(ev, SimWorld.EV_FIRE), "shots were fired")
	check(has_event(ev, SimWorld.EV_HIT), "shots hit")
	check(has_event(ev, SimWorld.EV_DEFEATED), "somebody was beaten")
	check(w.body(b[0].id) == null, "the single troop lost")
	check(w.body(a[0].id) != null and w.body(a[1].id) != null, "both of the pair survived")
	check(approx(w.gangs[1].used_slots, 2.0), "the loser's slot is free again")


func test_the_kinds_of_troops_form_a_ring() -> void:
	# What the display says about strong and weak has to be true in a fight.
	var duel := Duel.new()
	for kind in RING:
		var d := SimDefs.unit(kind)
		var beaten := d.strong.filter(func(k: int) -> bool: return k in RING)
		check(beaten.size() == 1 and SimDefs.beaten_by(d.kind).filter(func(k: int) -> bool: return k in RING).size() == 1,
				"%s beats one kind and loses to one" % SimDefs.UNIT_KEYS[d.kind])
		for other: int in beaten:
			for cost: int in [1, 3, 6]:
				var r := duel.series(d.kind, other, cost, 4)
				check(is_equal_approx(r[0], 4.0), "%s beat %s at cost %d in %d of 4 fights" % [
					SimDefs.UNIT_KEYS[d.kind], SimDefs.UNIT_KEYS[other], cost, int(r[0])])
				var left := r[1] / 4.0
				check(left > 0.15 and left < 0.8, "%s keep %.0f %% against %s at cost %d" % [
					SimDefs.UNIT_KEYS[d.kind], left * 100.0, SimDefs.UNIT_KEYS[other], cost])
	duel.finish()


func test_the_ring_holds_the_way_fights_happen() -> void:
	# Open ground flatters whoever has to get close. In a match one side holds
	# its place, reinforcements come one after the other, and walls stand in
	# the way.
	var skirmish := Skirmish.new()
	for kind in RING:
		var d := SimDefs.unit(kind)
		for other: int in d.strong.filter(func(k: int) -> bool: return k in RING):
			var sum := 0.0
			var n := 0
			for scene: StringName in [&"far", &"walk", &"holding", &"walls", &"trickle"]:
				for cost: int in [3, 6]:
					# Whoever feeds a few troops one by one into a group may end
					# about even, and with many of them may well fail.
					if scene == &"trickle" and cost > 3:
						continue
					var least := -0.15 if scene == &"trickle" else 0.0
					var r := skirmish.series(scene, Skirmish.of(d.kind, cost), Skirmish.of(other, cost), 2)
					var ahead := (r[0] - r[1]) / 2.0 / float(cost)
					check(ahead > least, "%s come out ahead of %s in '%s' at cost %d, by %.0f %%" % [
						SimDefs.UNIT_KEYS[d.kind], SimDefs.UNIT_KEYS[other], scene, cost, ahead * 100.0])
					sum += ahead
					n += 1
			check(sum / float(n) > 0.2 and sum / float(n) < 0.75, "%s keep %.0f %% against %s on the whole" % [
				SimDefs.UNIT_KEYS[d.kind], sum / float(n) * 100.0, SimDefs.UNIT_KEYS[other]])
	skirmish.finish()


func test_two_that_meet_head_on_pass_each_other() -> void:
	for kind: int in [SimDefs.UNIT_RABAUKEN, SimDefs.UNIT_BLECHKARREN, SimDefs.UNIT_KATAPULT]:
		var w := TestMaps.world(TestMaps.line())
		park(w, 0)
		park(w, 1)
		var here := Vector2(-12, 14)
		var there := Vector2(12, 14)
		var one := w._spawn(w.gangs[0], kind, 0, 0, 1)
		var two := w._spawn(w.gangs[0], kind, 0, 0, 1)
		place(one, here)
		place(two, there)
		w.cmd_move(0, PackedInt32Array([one.id]), there)
		w.cmd_move(0, PackedInt32Array([two.id]), here)
		for i in 160:
			w.step()
		check(one.pos.distance_to(there) < 2.0 and two.pos.distance_to(here) < 2.0, "two %s that meet head-on get past each other, they stand at %s and %s" % [
			SimDefs.UNIT_KEYS[kind], one.pos, two.pos])


func test_stones_glance_off_the_front_of_a_cart() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var cart := w._spawn(w.gangs[0], SimDefs.UNIT_BLECHKARREN, 0, 0, 1)
	place(cart, Vector2.ZERO)
	cart.facing = 0.0
	var stone := SimDefs.unit(SimDefs.UNIT_RABAUKEN)
	var can := SimDefs.unit(SimDefs.UNIT_DOSENWERFER)
	check(stone.glances and not can.glances, "stones glance off, cans do not")
	var full := cart.hp
	w._damage(cart, 10.0, 0, 1, Vector2(8, 2), stone.glances)
	check(is_equal_approx(full - cart.hp, 10.0 * (1.0 - cart.def.plate)), "a stone from the front loses its force")
	full = cart.hp
	w._damage(cart, 10.0, 0, 1, Vector2(-8, 2), stone.glances)
	check(is_equal_approx(full - cart.hp, 10.0), "a stone from behind does not")
	full = cart.hp
	w._damage(cart, 10.0, 0, 1, Vector2(8, 2), can.glances)
	check(is_equal_approx(full - cart.hp, 10.0), "a can does not either")


func test_a_cart_charges_on_the_last_metres() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var cart := w._spawn(w.gangs[0], SimDefs.UNIT_BLECHKARREN, 0, 0, 1)
	var victim := w._spawn(w.gangs[1], SimDefs.UNIT_RABAUKEN, 4, 0, 1)
	place(cart, Vector2(-20, 14))
	place(victim, Vector2(10, 14))
	w.cmd_attack(0, PackedInt32Array([cart.id]), victim.id)
	var fastest_far := 0.0
	var fastest_near := 0.0
	for i in 60:
		w.step()
		var step := cart.pos.distance_to(cart.prev_pos) / SimDefs.TICK
		if w.hull_distance(cart, victim) > cart.def.charge + 1.5:
			fastest_far = maxf(fastest_far, step)
		else:
			fastest_near = maxf(fastest_near, step)
	check(absf(fastest_far - cart.def.speed) < 0.2, "at its pace from afar: %.1f" % fastest_far)
	check(absf(fastest_near - cart.def.charge_speed) < 0.2, "at full tilt close by: %.1f" % fastest_near)


func test_a_can_takes_the_run_out_of_a_charge() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var cart := w._spawn(w.gangs[0], SimDefs.UNIT_BLECHKARREN, 0, 0, 1)
	var victim := w._spawn(w.gangs[1], SimDefs.UNIT_RABAUKEN, 4, 0, 1)
	place(cart, Vector2(0, 14))
	place(victim, Vector2(11, 14))
	w.cmd_attack(0, PackedInt32Array([cart.id]), victim.id)
	run(w, 0.2)
	check(cart.charging, "it charges")
	var stone := SimDefs.unit(SimDefs.UNIT_RABAUKEN)
	var can := SimDefs.unit(SimDefs.UNIT_DOSENWERFER)
	w._damage(cart, 1.0, 0, 1, victim.pos, stone.glances, stone.brakes)
	w.step()
	check(cart.charging, "a stone does not stop it")
	w._damage(cart, 1.0, 0, 1, victim.pos, can.glances, can.brakes)
	var last: Array = w.events[w.events.size() - 1]
	check(last[0] == SimWorld.EV_HIT and last[4] == SimWorld.HIT_BRAKED, "the display hears of it")
	w.step()
	check(not cart.charging and cart.pos.distance_to(cart.prev_pos) < cart.def.speed * SimDefs.TICK + 0.05, "a can does")


func test_a_cart_rams_what_is_in_its_way() -> void:
	# On a plain order to walk it goes for whoever stands ahead, and for
	# nobody it has left behind.
	for ahead: bool in [true, false]:
		var w := TestMaps.world(TestMaps.line())
		park(w, 0)
		park(w, 1)
		var cart := w._spawn(w.gangs[0], SimDefs.UNIT_BLECHKARREN, 0, 0, 1)
		var other := w._spawn(w.gangs[1], SimDefs.UNIT_RABAUKEN, 4, 0, 1)
		place(cart, Vector2(-10, 14))
		place(other, Vector2(2, 14) if ahead else Vector2(-17, 14))
		w.cmd_move(0, PackedInt32Array([cart.id]), Vector2(30, 14))
		var struck := false
		for i in 40:
			w.step()
			struck = struck or cart.target_id == other.id
		check(struck == ahead, "%s is %s" % ["one ahead" if ahead else "one behind", "rammed" if ahead else "left alone"])


func test_guards_help_a_neighbour_under_fire() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var hit := w._spawn(w.gangs[0], SimDefs.UNIT_RABAUKEN, 0, 0, 1)
	var near := w._spawn(w.gangs[0], SimDefs.UNIT_RABAUKEN, 0, 0, 1)
	var away := w._spawn(w.gangs[0], SimDefs.UNIT_RABAUKEN, 0, 0, 1)
	var foe := w._spawn(w.gangs[1], SimDefs.UNIT_DOSENWERFER, 4, 0, 1)
	place(hit, Vector2(0, 14))
	place(near, Vector2(-3, 14))
	place(away, Vector2(-24, 14))
	place(foe, Vector2(14.4, 14))
	run(w, 1.6)
	check(near.target_id == foe.id, "the neighbour turns on the attacker")
	check(away.target_id == 0, "one far away does not")


func test_troops_walk_around_a_flag_pole() -> void:
	for kind in SimDefs.UNIT_COUNT:
		if SimDefs.unit(kind).speed <= 0.0 or SimDefs.unit(kind).flies:
			continue
		var w := TestMaps.world(TestMaps.line())
		park(w, 0)
		park(w, 1)
		var b := w._spawn(w.gangs[0], kind, 0, 0, 1)
		place(b, Vector2(-20, 0))
		# Straight through the pole of the middle sector.
		w.cmd_move(0, PackedInt32Array([b.id]), Vector2(20, 0))
		var straight := 40.0 / b.def.speed
		run(w, straight + 0.6)
		check(b.pos.distance_to(Vector2(20, 0)) < 0.5, "%s got past the pole without a stop, now at %s" % [SimDefs.UNIT_KEYS[kind], b.pos])
		# To the pole itself: it stops beside it.
		w.cmd_move(0, PackedInt32Array([b.id]), Vector2.ZERO)
		run(w, 20.0 / b.def.speed + 0.6)
		check(b.order == SimWorld.ORDER_IDLE, "%s stands at the pole" % SimDefs.UNIT_KEYS[kind])
		check(b.pos.length() < 3.0, "and close to it, %.1f away" % b.pos.length())


func test_both_gangs_start_alike() -> void:
	var w := TestMaps.world(TestMaps.duel())
	var a := bodies_of(w, 0)
	var b := bodies_of(w, 1)
	for i in a.size():
		check(a[i].pos.distance_to(-b[i].pos) < 0.01, "troop %d stands at %s, its twin at %s" % [i, a[i].pos, b[i].pos])
	# The same order for both: they reach the first flag at the same time.
	var goal := w.sectors[1].flag
	w.cmd_move(0, PackedInt32Array([a[0].id]), goal)
	w.cmd_move(1, PackedInt32Array([b[0].id]), -goal)
	var first := [-1.0, -1.0]
	for step in 200:
		w.step()
		for side in 2:
			var troop: SimBody = a[0] if side == 0 else b[0]
			var flag := goal if side == 0 else -goal
			if first[side] < 0.0 and troop.pos.distance_to(flag) < SimDefs.CAPTURE_RADIUS:
				first[side] = w.time
	check(first[0] > 0.0 and approx(first[0], first[1], 0.25), "at the flag after %.1f and %.1f seconds" % [first[0], first[1]])


func test_enemies_that_touch_fight() -> void:
	for kind in SimDefs.UNIT_COUNT:
		var d := SimDefs.unit(kind)
		if d.damage <= 0.0 or d.min_range > 0.0:
			continue
		var w := TestMaps.world(TestMaps.line())
		park(w, 0)
		park(w, 1)
		var a := w._spawn(w.gangs[0], kind, 0, 0, 1)
		var b := w._spawn(w.gangs[1], SimDefs.UNIT_RABAUKEN, 0, 0, 1)
		# Pushed into each other a little, as in a crowd at a flag.
		place(a, Vector2(0, 0))
		place(b, Vector2(d.radius + b.def.radius - 0.15, 0))
		a.facing = 0.0
		b.facing = PI
		var full := b.hp
		var hit := 0
		for i in roundi(6.0 / SimDefs.TICK):
			# Nobody makes room.
			a.pos = a.anchor
			b.pos = b.anchor
			w.step()
			for e: Array in w.events:
				hit += int(e[0] == SimWorld.EV_HIT)
			if b.dead or a.dead:
				break
		check(b.dead or b.hp < full, "%s hits whoever stands against it (%d hits)" % [d.name_key, hit])


func test_only_shots_reach_what_flies() -> void:
	for kind: int in [SimDefs.UNIT_BLECHKARREN, SimDefs.UNIT_DOSENWERFER, SimDefs.UNIT_RABAUKEN]:
		var w := TestMaps.world(TestMaps.line())
		park(w, 0)
		park(w, 1)
		var a := w._spawn(w.gangs[0], kind, 0, 0, 1)
		var drone := w._spawn(w.gangs[1], SimDefs.UNIT_DROHNE, 0, 0, 1)
		place(a, Vector2(-12, 0))
		place(drone, Vector2(0, 0))
		var full := drone.hp
		w.cmd_attack(0, PackedInt32Array([a.id]), drone.id)
		run(w, 5.0)
		var hit := drone.dead or drone.hp < full
		check(hit == (kind != SimDefs.UNIT_BLECHKARREN), "%s against a drone" % SimDefs.unit(kind).name_key)
		if kind == SimDefs.UNIT_BLECHKARREN:
			check(a.pos.distance_to(Vector2.ZERO) < 4.0, "it still goes where it was sent, %s" % a.pos)


func test_idle_troops_chase_but_return_to_their_post() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var guard := bodies_of(w, 0)[0]
	var runner := bodies_of(w, 1)[0]
	place(guard, Vector2(0, 0))
	runner.hp = 100000.0
	place(runner, Vector2(13, 0))
	run(w, 0.5)
	check(guard.target_id == runner.id, "guard notices the enemy")
	# The enemy walks away for good.
	w.cmd_move(1, ids_of([runner]), Vector2(100, 20))
	run(w, 20.0)
	check(guard.pos.distance_to(Vector2(0, 0)) < 3.0, "guard is back at its post, at %s" % guard.pos)


func test_carts_ram_in_melee() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	give(w, 1, 0)
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_MASSE)
	run(w, 0.2)
	w.cmd_set_build(0, SimDefs.UNIT_BLECHKARREN)
	run(w, 20.2)
	var carts: Array[SimBody] = []
	for b in bodies_of(w, 0):
		if b.kind == SimDefs.UNIT_BLECHKARREN:
			carts.append(b)
	check(carts.size() == 2, "two carts")
	var victim := bodies_of(w, 1)[0]
	place(victim, Vector2(20, 0))
	victim.hp = 100000.0
	place(carts[0], Vector2(0, -2))
	place(carts[1], Vector2(0, 2))
	w.cmd_attack(0, ids_of(carts), victim.id)
	var start_hp := victim.hp
	run(w, 8.0)
	check(victim.hp < start_hp - 50.0, "carts did damage in melee, %.0f" % (start_hp - victim.hp))
	for c in carts:
		if w.body(c.id) != null:
			check(w.hull_distance(c, victim) < 2.0, "cart is at its target")


func test_headquarters_falls_after_fifteen_seconds_alone() -> void:
	var w := TestMaps.world(TestMaps.line())
	w.hq_lives = 1
	park(w, 0)
	park(w, 1)
	var raiders := bodies_of(w, 1)
	var home := w.sectors[w.gangs[0].home_sector]
	place(raiders[0], home.flag + Vector2(2, 0))
	var ev := run(w, 14.5)
	check(has_event(ev, SimWorld.EV_HQ_ALARM), "the defender is warned")
	check(w.phase == SimWorld.PHASE_RUNNING, "not fallen before 15 s")
	ev = run(w, 1.0)
	check(w.phase == SimWorld.PHASE_ENDED, "match is over")
	check(w.winner == 1, "the raider wins")
	check(w.end_reason == SimWorld.END_HQ, "won by taking the headquarters")
	check(not w.gangs[0].alive, "the fallen gang is out")
	check(bodies_of(w, 0).is_empty(), "its troops are gone")
	check(home.owner == SimDefs.NEUTRAL, "its sectors turn neutral, they do not go to the conqueror")


func test_a_headquarters_with_lives_left_throws_everybody_out() -> void:
	var w := TestMaps.world(TestMaps.line())
	check(w.hq_lives == 2, "two lives, as the design says")
	park(w, 0)
	park(w, 1)
	var own := bodies_of(w, 0).size()
	var raiders := bodies_of(w, 1)
	var home := w.sectors[w.gangs[0].home_sector]
	place(raiders[0], home.flag + Vector2(2, 0))
	place(raiders[1], home.flag + Vector2(12, 0))
	var watcher := raiders[2]
	check(w.map.sector_at(watcher.pos) != home.id, "one raider stays outside")
	var ev := run(w, 15.2)
	check(has_event(ev, SimWorld.EV_THROWN_OUT), "the gang throws them out")
	for e: Array in ev:
		if e[0] == SimWorld.EV_THROWN_OUT:
			check(e[1] == 0 and e[2] == 1 and e[3] == 1, "says whose headquarters, by whom and that one life is left")
	check(w.phase == SimWorld.PHASE_RUNNING and w.gangs[0].alive, "the match goes on")
	check(home.owner == 0 and home.cap_progress <= 0.0, "the home sector stays with its gang")
	var left := bodies_of(w, 1)
	check(left.size() == 1 and left[0].id == watcher.id, "whoever stood in the sector is gone, not only at the flag")
	check(approx(w.gangs[1].used_slots, watcher.def.slots), "their places are free again")
	check(bodies_of(w, 0).size() >= own + SimDefs.THROW_OUT_FRESH, "fresh Rabauken hop out")

	park(w, 0)
	var next := w._spawn(w.gangs[1], SimDefs.UNIT_RABAUKEN, home.id, 0, 1)
	place(next, home.flag + Vector2(2, 0))
	next.hp = 100000.0
	for i in 160:
		# Nobody gets home in time.
		park(w, 0)
		w.step()
		if w.gangs[0].falls == 2:
			break
	check(w.gangs[0].falls == 2, "overrun once more")
	check(w.phase == SimWorld.PHASE_ENDED and w.winner == 1, "the second time is the last")
	check(w.end_reason == SimWorld.END_HQ, "won by taking the headquarters")


func test_a_siege_costs_a_life_after_a_minute() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	give(w, 3, 1)
	var g := w.gangs[0]
	w.time = 300.0
	var ev := run(w, 1.0)
	check(not has_event(ev, SimWorld.EV_SIEGE) and g.siege_left <= 0.0, "nobody is besieged who has not been out yet")
	give(w, 1, 0)
	run(w, 0.1)
	give(w, 1, 1)
	ev = run(w, 0.2)
	var said: Array = []
	for e: Array in ev:
		if e[0] == SimWorld.EV_SIEGE:
			said.append([e[1], e[2]])
	check(said == [[0, true]], "but whoever is driven back to the headquarters, not %s" % str(said))
	var raider := bodies_of(w, 1)[0]
	place(raider, w.sectors[0].flag + Vector2(9, 0))
	raider.hp = 100000.0
	run(w, SimDefs.SIEGE_SECONDS - 1.0)
	check(g.falls == 0 and g.siege_left < 1.2, "a minute to break out, %.1f seconds are left" % g.siege_left)
	ev = run(w, 1.4)
	check(g.falls == 1, "then a life is gone")
	for e: Array in ev:
		if e[0] == SimWorld.EV_THROWN_OUT:
			check(e[1] == 0 and e[2] == SimDefs.NEUTRAL and e[3] == 1, "nobody took it, and one is left")
	check(has_event(ev, SimWorld.EV_THROWN_OUT) and w.body(raider.id) == null, "whoever stands in the yard flies out, as after an overrun")
	check(g.siege_left > SimDefs.SIEGE_SECONDS - 2.0, "and the next minute has begun")


func test_any_sector_ends_a_siege() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var g := w.gangs[0]
	g.been_out = true
	run(w, 40.0)
	check(g.siege_left > 0.0 and g.siege_left < 21.0, "the count runs")
	# Not next to the headquarters, and without a way home.
	give(w, 2, 0)
	var ev := run(w, 0.1)
	check(not w.sectors[2].supplied, "the sector is cut off")
	check(g.siege_left <= 0.0 and has_event(ev, SimWorld.EV_SIEGE), "it still ends the siege")
	run(w, 30.0)
	check(g.falls == 0, "no life is lost")
	give(w, 2, 1)
	run(w, 0.2)
	check(g.siege_left > SimDefs.SIEGE_SECONDS - 0.5, "a new siege starts from the beginning")


func test_the_last_life_can_go_in_a_siege() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	give(w, 3, 1)
	w.gangs[0].falls = w.hq_lives - 1
	w.gangs[0].been_out = true
	run(w, SimDefs.SIEGE_SECONDS + 0.4)
	check(w.phase == SimWorld.PHASE_ENDED and w.winner == 1, "the other one has won")
	check(w.end_reason == SimWorld.END_SIEGE, "by a siege")
	check(w.gangs[0].siege_left <= 0.0, "and nothing is counted any more")


func test_fresh_troops_after_a_throw_out_stay_within_the_cap() -> void:
	var w := TestMaps.world(TestMaps.line())
	w.hq_lives = 2
	var g := w.gangs[0]
	while g.used_slots < SimDefs.TROOP_CAP - 1.0 - 0.001:
		w._spawn(g, SimDefs.UNIT_RABAUKEN, g.home_sector, 0, 1)
	var before := g.used_slots
	w._throw_out(g, 1)
	check(g.used_slots <= SimDefs.TROOP_CAP + 0.001, "never more than the cap, %.1f" % g.used_slots)
	check(g.used_slots > before, "what fits comes")


func test_headquarters_bar_drains_fast_when_interrupted() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var raider := bodies_of(w, 1)[0]
	var defender := bodies_of(w, 0)[0]
	var home := w.sectors[w.gangs[0].home_sector]
	raider.hp = 100000.0
	defender.hp = 100000.0
	place(raider, home.flag + Vector2(2, 0))
	run(w, 10.0)
	check(home.cap_progress > 9.0, "bar is two thirds full")
	place(defender, home.flag + Vector2(-2, 0))
	run(w, 2.5)
	check(home.cap_progress <= 0.0, "a defender at the flag empties the bar within seconds")
	check(w.phase == SimWorld.PHASE_RUNNING, "the headquarters holds")


func test_time_runs_out_and_most_supplied_sectors_win() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	give(w, 1, 0)
	w.time = SimDefs.MATCH_SECONDS - 1.0
	var ev := run(w, 1.2)
	check(w.phase == SimWorld.PHASE_ENDED, "match ends at 15 minutes")
	check(w.winner == 0, "two sectors beat one")
	check(w.end_reason == SimWorld.END_TIME, "won on time")
	check(has_event(ev, SimWorld.EV_MATCH_END), "end event")


func test_time_runs_out_and_lives_come_before_sectors() -> void:
	var w := TestMaps.world(TestMaps.line())
	w.hq_lives = 3
	park(w, 0)
	park(w, 1)
	give(w, 1, 0)
	w.gangs[0].falls = 1
	check(w.leader() == 1, "three lives lead over two")
	w.gangs[1].falls = 1
	check(w.leader() == 0, "with two each the sectors count")
	w.gangs[0].falls = 2
	w.time = SimDefs.MATCH_SECONDS - 1.0
	run(w, 1.2)
	check(w.phase == SimWorld.PHASE_ENDED and w.winner == 1, "one more life beats one more sector")
	check(w.end_reason == SimWorld.END_TIME, "won on time")


func test_tie_goes_to_overtime_and_next_capture_decides() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	w.time = SimDefs.MATCH_SECONDS - 1.0
	var ev := run(w, 1.2)
	check(w.phase == SimWorld.PHASE_OVERTIME, "a tie starts overtime")
	check(has_event(ev, SimWorld.EV_OVERTIME), "overtime event")
	var a := bodies_of(w, 1)[0]
	place(a, w.sectors[3].flag)
	run(w, 5.3)
	check(w.phase == SimWorld.PHASE_ENDED, "the next capture ends the match")
	check(w.winner == 1, "the capturing gang wins")
	check(w.end_reason == SimWorld.END_SUDDEN_DEATH, "won in overtime")


func test_overtime_without_capture_is_a_draw() -> void:
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	w.time = SimDefs.MATCH_SECONDS - 0.5
	run(w, SimDefs.OVERTIME_SECONDS + 1.5)
	check(w.phase == SimWorld.PHASE_ENDED, "overtime ends")
	check(w.winner == SimDefs.NEUTRAL, "nobody wins")
	check(w.end_reason == SimWorld.END_DRAW, "draw")


func test_troops_fire_at_the_pace_of_their_kind() -> void:
	# Over many shots the time between two is the value of the kind, and it
	# is not the same every time.
	for kind: int in [SimDefs.UNIT_RABAUKEN, SimDefs.UNIT_BLECHKARREN, SimDefs.UNIT_DOSENWERFER]:
		var w := TestMaps.world(TestMaps.line())
		park(w, 0)
		park(w, 1)
		var d := SimDefs.unit(kind)
		var shooter := w._spawn(w.gangs[0], kind, 0, 0, 1)
		var victim := bodies_of(w, 1)[0]
		shooter.hp = 1000000.0
		victim.hp = 1000000.0
		place(shooter, Vector2(0, 0))
		place(victim, Vector2(shooter.def.radius + victim.def.radius + minf(d.weapon_range - 0.5, 6.0), 0))
		w.cmd_attack(0, ids_of([shooter]), victim.id)
		var shots: Array[int] = []
		for i in 1200:
			w.step()
			for e: Array in w.events:
				if e[0] == SimWorld.EV_FIRE and e[1] == shooter.id:
					shots.append(w.tick)
		check(shots.size() >= 20, "%s fires, %d shots" % [d.name_key, shots.size()])
		if shots.size() < 20:
			continue
		var gaps := {}
		for i in range(1, shots.size()):
			gaps[shots[i] - shots[i - 1]] = true
		var seconds := float(shots[shots.size() - 1] - shots[0]) * SimDefs.TICK / float(shots.size() - 1)
		check(absf(seconds - d.cooldown) < d.cooldown * 0.03, "%s: %.3f s between shots, its kind says %.2f" % [d.name_key, seconds, d.cooldown])
		check(gaps.size() > 1, "%s: the time between shots varies" % d.name_key)
		TestMaps.cleanup()


func test_blows_that_cross_both_land() -> void:
	# Two carts ram each other in the same step, each with one blow left to
	# take. Neither is first: both fly.
	var w := TestMaps.world(TestMaps.line())
	park(w, 0)
	park(w, 1)
	var a := w._spawn(w.gangs[0], SimDefs.UNIT_BLECHKARREN, 0, 0, 1)
	var b := w._spawn(w.gangs[1], SimDefs.UNIT_BLECHKARREN, 4, 0, 1)
	a.hp = 1.0
	b.hp = 1.0
	place(a, Vector2(-1.5, 0))
	place(b, Vector2(1.5, 0))
	w.cmd_attack(0, ids_of([a]), b.id)
	w.cmd_attack(1, ids_of([b]), a.id)
	run(w, 0.3)
	check(w.body(a.id) == null, "the cart of the first gang is beaten")
	check(w.body(b.id) == null, "the cart of the second gang is beaten")


func test_same_seed_and_commands_give_the_same_match() -> void:
	var hashes: Array[int] = []
	for attempt in 2:
		var w := TestMaps.world(TestMaps.line(), 77)
		w.cmd_move(0, ids_of(bodies_of(w, 0)), Vector2(0, 0), true)
		w.cmd_move(1, ids_of(bodies_of(w, 1)), Vector2(0, 0), true)
		run(w, 60.0)
		hashes.append(w.state_hash())
	check(hashes[0] == hashes[1], "two runs with the same seed match")


func test_another_seed_gives_another_fight() -> void:
	var hashes := {}
	for world_seed: int in [77, 78, 79]:
		var w := TestMaps.world(TestMaps.line(), world_seed)
		w.cmd_move(0, ids_of(bodies_of(w, 0)), Vector2(0, 0), true)
		w.cmd_move(1, ids_of(bodies_of(w, 1)), Vector2(0, 0), true)
		run(w, 20.0)
		hashes[w.state_hash()] = true
		TestMaps.cleanup()
	check(hashes.size() == 3, "three seeds give three fights, got %d" % hashes.size())


func test_every_opponent_follows_the_seed() -> void:
	# The computer against itself: the same seed plays the same match again,
	# another seed plays another one.
	for level in AiLevels.COUNT:
		var hashes: Array[int] = []
		for world_seed: int in [5, 5, 6]:
			var w := TestMaps.world(TestMaps.duel(), world_seed)
			_let_play(w, level, level, 90.0)
			hashes.append(w.state_hash())
			TestMaps.cleanup()
		check(hashes[0] == hashes[1], "%s: the same seed gives the same match" % AiLevels.KEYS[level])
		check(hashes[0] != hashes[2], "%s: another seed gives another match" % AiLevels.KEYS[level])


func test_no_opponent_orders_faster_than_hands() -> void:
	# About what a quick player manages at a mouse, over a whole match.
	for level in AiLevels.COUNT:
		var w := TestMaps.world(TestMaps.duel(), 3)
		var ais := _let_play(w, level, AiLevels.MEDIUM, 240.0)
		var a_minute := float(ais[0].orders) / (w.time / 60.0)
		check(ais[0].orders > 0, "%s plays at all" % AiLevels.KEYS[level])
		check(a_minute <= 90.0, "%s gives %.0f orders a minute" % [AiLevels.KEYS[level], a_minute])
		TestMaps.cleanup()


func test_opponents_get_harder() -> void:
	for level in AiLevels.COUNT - 1:
		var won := 0
		for world_seed: int in [1, 2, 3]:
			var w := TestMaps.world(TestMaps.duel(), world_seed)
			_let_play(w, level, level + 1, 420.0)
			# Not over yet: whoever holds more has the better of it.
			var harder := w.winner == 1 if w.winner >= 0 else w.gangs[1].supplied_count > w.gangs[0].supplied_count
			won += int(harder)
			TestMaps.cleanup()
		check(won >= 2, "%s beats %s, got %d of 3" % [AiLevels.KEYS[level + 1], AiLevels.KEYS[level], won])


func test_the_medium_opponent_rests_after_a_wave() -> void:
	# Against somebody who does nothing at all: after a wave the whole gang
	# goes home, says so, and leaves every other flag alone for a while.
	var w := TestMaps.world(TestMaps.duel(), 5)
	var ai: AiMedium = AiLevels.make(AiLevels.MEDIUM)
	ai.setup(1, 5)
	var said: Array[String] = []
	ai.spoke.connect(func(kind: String) -> void: said.append(kind))
	while said.is_empty() and w.time < 400.0:
		ai.tick(w)
		w.step()
	check(said.size() == 1 and said[0] == "BREAK", "takes a break after its first wave, at %.0f s" % w.time)
	var home := w.gangs[1].home_sector
	var began := w.time
	var strayed := 0
	while w.time < began + (ai as AiMedium).break_from - 2.0:
		ai.tick(w)
		w.step()
		for b in bodies_of(w, 1):
			# Those that came out of the door since its last look have no task yet.
			strayed += int(ai._task.has(b.id) and int(ai._task[b.id]) != home)
	check(strayed == 0, "nobody is sent anywhere else")
	var calm := w.time
	while w.time < calm + 90.0 and strayed == 0:
		ai.tick(w)
		w.step()
		for b in bodies_of(w, 1):
			strayed += int(ai._task.has(b.id) and int(ai._task[b.id]) != home)
	check(strayed > 0, "and then it goes on")


func test_the_easy_opponent_leaves_a_beginner_alone() -> void:
	# Somebody who only looks around for five minutes still has his
	# headquarters after that.
	var w := TestMaps.world(TestMaps.duel(), 4)
	var ai := AiLevels.make(AiLevels.EASY)
	ai.setup(1, 4)
	var home := w.sectors[w.gangs[0].home_sector]
	var touched := false
	while w.time < 300.0 and w.phase != SimWorld.PHASE_ENDED:
		ai.tick(w)
		w.step()
		touched = touched or home.cap_progress > 0.0
	check(w.gangs[0].alive and not touched, "nobody was after the headquarters")


func test_every_opponent_has_its_texts() -> void:
	var rows := {}
	var file := FileAccess.open("res://i18n/strings.csv", FileAccess.READ)
	while file != null and not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() > 1:
			rows[row[0]] = row
	for level in AiLevels.COUNT:
		for kind in AiLevels.TEXTS:
			var key := AiLevels.text(level, kind)
			var row: PackedStringArray = rows.get(key, PackedStringArray())
			check(row.size() == 3 and not row[1].is_empty() and not row[2].is_empty(), "%s in both languages" % key)


## Lets the computer play both sides of a match for a while.
func _let_play(w: SimWorld, first: int, second: int, seconds: float) -> Array[GangAi]:
	var ais: Array[GangAi] = []
	for g in w.gangs:
		var ai := AiLevels.make(first if g.id == 0 else second)
		ai.setup(g.id, w.match_seed)
		ais.append(ai)
	while w.time < seconds and w.phase != SimWorld.PHASE_ENDED:
		for ai in ais:
			ai.tick(w)
		w.step()
	return ais


func test_commands_for_foreign_troops_are_ignored() -> void:
	var w := TestMaps.world(TestMaps.line())
	var theirs := bodies_of(w, 1)
	var before := theirs[0].pos
	w.cmd_move(0, ids_of(theirs), Vector2(0, 0))
	run(w, 2.0)
	check(theirs[0].pos.distance_to(before) < 0.5, "a gang cannot order enemy troops")


func test_pointing_at_a_place_is_told_to_all_and_changes_nothing() -> void:
	var quiet := TestMaps.world(TestMaps.line(), 9)
	var loud := TestMaps.world(TestMaps.line(), 9)
	var told: Array = []
	for i in 300:
		if i % 25 == 0:
			loud.cmd_ping(i / 25 % 2, Vector2(float(i) * 0.1, -2.0))
		quiet.step()
		loud.step()
		for e: Array in loud.events:
			if int(e[0]) == SimWorld.EV_PING:
				told.append(e)
	check(told.size() == 12, "every one of the 12 places is told, not %d" % told.size())
	if told.size() == 12:
		check(int(told[3][1]) == 1, "with the gang that points")
		check((told[3][2] as Vector2).is_equal_approx(Vector2(7.5, -2.0)), "and the place")
	check(quiet.state_hash() == loud.state_hash(), "the match goes on as without it")


func test_pointing_without_end_is_not_heard_without_end() -> void:
	var w := TestMaps.world(TestMaps.line(), 9)
	var counts := PackedInt32Array([0, 0])
	w.cmd_ping(1, Vector2(5000.0, 0.0))
	for i in int(SimDefs.PING_SECONDS * SimDefs.TICKS_PER_SECOND):
		w.cmd_ping(0, Vector2.ZERO)
		w.step()
		for e: Array in w.events:
			if int(e[0]) == SimWorld.EV_PING:
				counts[int(e[1])] += 1
				check(absf((e[2] as Vector2).x) <= w.map.play_half.x, "no place outside the yard")
	check(counts[0] == SimDefs.PINGS_AT_ONCE, "%d at once, not %d" % [SimDefs.PINGS_AT_ONCE, counts[0]])
	check(counts[1] == 1, "the other gang is not held back by that")
	w.cmd_ping(0, Vector2.ZERO)
	w.step()
	check(has_event(w.events, SimWorld.EV_PING), "after a while it works again")
