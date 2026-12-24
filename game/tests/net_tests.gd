extends RefCounted
## Tests for what travels between the server and the browser: the tables are
## complete, a mirrored match is the same as the real one, nobody can break
## the server with an order, and frames are shown evenly.

const CLASSES := {
	"SimWorld": [NetCodec.WORLD],
	"SimBody": [NetCodec.BODY],
	"SimSector": [NetCodec.SECTOR],
	"SimGang": [NetCodec.GANG, NetCodec.GANG_OWN],
}
## Enough land for everything there is: the first gang has towers, walls,
## cranes, noise and a short circuit, the second one buggies and catapults.
const RICH := ["2,3,4,5,6,7,9/2,4", "8,10,11/1,3"]
const FILES := {
	"SimWorld": "res://sim/sim_world.gd",
	"SimBody": "res://sim/sim_body.gd",
	"SimSector": "res://sim/sim_sector.gd",
	"SimGang": "res://sim/sim_gang.gd",
}

var failures: Array[String] = []
var _current: String = ""


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


# --- Helpers -----------------------------------------------------------------

## A world on the server and what one gang sees of it.
class Pair:
	var real: SimWorld
	var mirror := NetWorld.new()
	var known := {}
	var gang := 0
	var ais: Array[GangAi] = []
	## Orders on their way to the server while `slow` is on.
	var under_way: Array[PackedByteArray] = []
	var slow := false
	var dealt_with := 0

	func _init(map: SimMapData, p_gang: int, teams: Array[int] = []) -> void:
		gang = p_gang
		real = TestMaps.world(map, 5, PackedInt32Array(teams))
		mirror.setup(map, real.nav, 0, PackedInt32Array(teams))
		mirror.send = func(data: PackedByteArray) -> void: under_way.append(data)
		for g in real.gangs:
			var ai := AiLevels.make(g.id % AiLevels.COUNT)
			ai.setup(g.id, 5)
			ais.append(ai)

	## All five doctrines are in play, and both gangs have some.
	func enrich() -> void:
		for w: SimWorld in [real, mirror]:
			w.doctrines = HeadStart.doctrines("all")
		for g in RICH.size():
			HeadStart.give(real, g, RICH[g])

	## One troop of every kind for each gang, within reach of the others.
	func muster() -> void:
		for d in SimDefs.units():
			for g in real.gangs:
				if d.structure:
					continue
				var b := real._spawn(g, d.kind, g.home_sector, 0, 1)
				b.pos = Vector2(-16.0 if g.id == 0 else 16.0, float(d.kind) * 4.0 - 16.0)
				b.prev_pos = b.pos
				b.anchor = b.pos

	func frame() -> PackedByteArray:
		return NetCodec.pack_frame(real, gang, known, dealt_with)

	func step(with_ais: bool = true) -> void:
		while not slow and not under_way.is_empty():
			var cmd := NetCodec.unpack_order(under_way.pop_front())
			cmd["g"] = gang
			real.command(cmd)
			dealt_with += 1
		if with_ais:
			for ai in ais:
				ai.tick(real)
		real.step()
		mirror.waiting.append(frame())
		mirror.step()


func same(a: Variant, b: Variant) -> bool:
	if a is float:
		return absf(a - b) < 0.001 + absf(a) * 0.00001
	if a is Vector2:
		return (a as Vector2).is_equal_approx(b)
	return a == b


func count(events: Array, type: int) -> int:
	return events.filter(func(e: Array) -> bool: return e[0] == type).size()


## The fields of a list of tables in which two objects differ.
func differences(tables: Array, a: Object, b: Object) -> PackedStringArray:
	var out := PackedStringArray()
	for table: Array in tables:
		for f: Array in table:
			if not same(a.get(f[0]), b.get(f[0])):
				out.append("%s: %s, not %s" % [f[0], b.get(f[0]), a.get(f[0])])
	return out


func compare(p: Pair) -> PackedStringArray:
	var out := differences([NetCodec.WORLD], p.real, p.mirror)
	for g in p.real.gangs:
		var own := p.gang < 0 or p.real.friends(g.id, p.gang)
		out.append_array(differences(CLASSES["SimGang"] if own else [NetCodec.GANG], g, p.mirror.gangs[g.id]))
	for s in p.real.sectors:
		out.append_array(differences([NetCodec.SECTOR], s, p.mirror.sectors[s.id]))
	if p.real.bodies.size() != p.mirror.bodies.size():
		out.append("%d troops, not %d" % [p.mirror.bodies.size(), p.real.bodies.size()])
		return out
	for b in p.real.bodies:
		var m := p.mirror.body(b.id)
		if m == null:
			out.append("troop %d is missing" % b.id)
			continue
		out.append_array(differences([NetCodec.BODY], b, m))
		# A new troop has already taken its first step when it is first seen.
		if m.def != b.def or not (same(b.prev_pos, m.prev_pos) or p.real.events.has([SimWorld.EV_SPAWN, b.id])):
			out.append("troop %d comes from somewhere else" % b.id)
	return out


# --- The tables ----------------------------------------------------------------

func test_net_every_field_of_the_rules_is_in_a_table() -> void:
	for name: String in CLASSES:
		var there: Array[StringName] = []
		for p: Dictionary in (load(FILES[name]) as GDScript).get_script_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(p["name"]).begins_with("_"):
				there.append(StringName(p["name"]))
		var listed: Array = (NetCodec.NOT_SENT[name] as Array).duplicate()
		for table: Array in CLASSES[name]:
			for f: Array in table:
				listed.append(f[0])
		for field in there:
			check(listed.count(field) == 1, "%s.%s has to be in one table of NetCodec: does the browser need it (then one line in %s), or not (NOT_SENT)?" % [name, field, name.trim_prefix("Sim").to_upper()])
		for field: StringName in listed:
			check(there.has(field), "%s.%s is in a table of NetCodec, but not in the rules any more" % [name, field])


func test_net_every_event_and_order_is_in_a_table() -> void:
	var constants := (load(FILES["SimWorld"]) as GDScript).get_script_constant_map()
	for name: String in constants:
		if name.begins_with("EV_"):
			check(NetCodec.EVENTS.has(constants[name]), "SimWorld.%s is missing in NetCodec.EVENTS" % name)
		elif name.begins_with("CMD_"):
			check(NetCodec.ORDERS.has(constants[name]), "SimWorld.%s is missing in NetCodec.ORDERS" % name)
	check(NetCodec.fingerprint().length() == 12, "the tables have a fingerprint")
	check(NetProtocol.yards().has("duel_yard"), "the yards are in it")


# --- The mirror ------------------------------------------------------------------

func test_net_a_mirrored_match_is_the_same() -> void:
	_mirror(Pair.new(TestMaps.duel(), 0), 200.0, Callable())


func test_net_a_match_with_all_doctrines_is_the_same() -> void:
	# Somebody who only watches gets to know everything.
	var p := Pair.new(TestMaps.duel(), -1)
	p.enrich()
	p.muster()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var seen := _mirror(p, 150.0, _press_buttons.bind(p.real, rng))
	for e: int in [SimWorld.EV_SLOT, SimWorld.EV_LEVEL, SimWorld.EV_LOB, SimWorld.EV_IMPACT, SimWorld.EV_SITE, SimWorld.EV_ABILITY, SimWorld.EV_MENDED, SimWorld.EV_SCRAPPED]:
		check(seen.has(e), "event %d has happened" % e)


## Some button of the display, at random: slots, troops, buildings, abilities.
func _press_buttons(w: SimWorld, rng: RandomNumberGenerator) -> void:
	if rng.randf() > 0.15:
		return
	var gang := rng.randi_range(0, 1)
	var own := w.sectors.filter(func(s: SimSector) -> bool: return s.owner == gang)
	if own.is_empty():
		return
	var at: Vector2 = own[rng.randi_range(0, own.size() - 1)].flag + Vector2.from_angle(rng.randf() * TAU) * 12.0
	# A slot that changes gives nothing for half a minute, so not too often.
	if rng.randf() < 0.02:
		w.cmd_set_slot(gang, rng.randi_range(0, 1), rng.randi_range(0, SimDefs.DOCTRINE_COUNT - 1))
	match rng.randi_range(1, 7):
		1, 2:
			w.cmd_set_build(gang, rng.randi_range(0, SimDefs.UNIT_COUNT - 1))
		3:
			w.cmd_place(gang, SimDefs.UNIT_TOASTERTURM, at)
		4:
			w.cmd_place(gang, SimDefs.UNIT_REIFENWALL, w.map.link_gates[rng.randi_range(0, w.map.link_gates.size() - 1)])
		5:
			w.cmd_cancel_site(gang, at)
		6:
			for b in w.bodies:
				if b.gang == gang and b.def.structure:
					w.cmd_scrap(gang, PackedInt32Array([b.id]))
					break
		7:
			var foe := w.bodies[rng.randi_range(0, w.bodies.size() - 1)]
			for d in SimDefs.DOCTRINE_COUNT:
				w.cmd_ability(gang, d, foe.pos)


## Lets a match run on the server and in the mirror and looks for any
## difference, with every step. Returns the kinds of events there were.
func _mirror(p: Pair, seconds: float, meanwhile: Callable) -> Dictionary:
	var wrong := PackedStringArray()
	var events := 0
	var kinds := {}
	while p.real.time < seconds and wrong.is_empty():
		if meanwhile.is_valid():
			meanwhile.call()
		p.step()
		wrong = compare(p)
		# Nobody is told what the others plan.
		var told := p.real.events.filter(func(e: Array) -> bool:
			return e[0] != SimWorld.EV_SITE or p.gang < 0 or p.real.friends(int(e[1]), p.gang))
		if told.size() != p.mirror.events.size():
			wrong.append("%d events, not %d" % [p.mirror.events.size(), told.size()])
		else:
			for i in told.size():
				var a: Array = told[i]
				var b: Array = p.mirror.events[i]
				kinds[a[0]] = true
				events += 1
				if a.size() != b.size():
					wrong.append("event %d has %d values, not %d" % [a[0], b.size(), a.size()])
					continue
				for k in a.size():
					if not same(a[k], b[k]):
						wrong.append("value %d of event %d: %s, not %s" % [k, a[0], b[k], a[k]])
	check(wrong.is_empty(), "after %.1f s: %s" % [p.real.time, ", ".join(wrong.slice(0, 5))])
	check(events > 200 and kinds.size() >= 9, "a lot has happened (%d events of %d kinds)" % [events, kinds.size()])
	return kinds


func test_net_fog_hides_what_the_gang_does_not_see() -> void:
	var p := Pair.new(TestMaps.duel(), 0)
	p.real.fog = true
	p.mirror.fog = true
	var rng := RandomNumberGenerator.new()
	var wrong := PackedStringArray()
	var hidden := 0
	var shown := 0
	while p.real.time < 150.0 and wrong.is_empty():
		p.step()
		for b in p.real.bodies:
			var there := p.mirror.body(b.id) != null
			if there != p.real.sees_body(0, b):
				wrong.append("troop %d is %s" % [b.id, "shown" if there else "missing"])
			if b.gang != 0:
				hidden += int(not there)
				shown += int(there)
		if p.real.tick % 10 == 0:
			# The rules look before everybody walks, the mirror afterwards.
			SimSight._open_eyes(p.real)
			for i in 20:
				var at := Vector2(rng.randf_range(-120, 120), rng.randf_range(-80, 80))
				if p.real.sees(0, at) != p.mirror.sees(0, at):
					wrong.append("%s is %s" % [at, "open" if p.mirror.sees(0, at) else "in the fog"])
	check(wrong.is_empty(), "after %.1f s: %s" % [p.real.time, ", ".join(wrong.slice(0, 5))])
	check(hidden > 200 and shown > 200, "both happen: %d times hidden, %d times shown" % [hidden, shown])


func test_net_a_frame_stays_small() -> void:
	var p := Pair.new(TestMaps.four(), 0)
	var largest := 0
	for i in 2400:
		p.step()
		largest = maxi(largest, p.frame().size())
	check(largest < 3000, "no frame of four gangs is larger than 3000 bytes (%d)" % largest)


func test_net_orders_arrive_as_they_were_given() -> void:
	var p := Pair.new(TestMaps.line(), 1)
	p.step(false)
	var mine := PackedInt32Array()
	for b in p.mirror.bodies:
		if b.gang == 1:
			mine.append(b.id)
	check(mine.size() == 3, "three troops of its own")
	p.mirror.cmd_move(1, mine, Vector2(10.5, -4.25), true)
	p.mirror.cmd_set_rally(1, Vector2(-3.0, 7.0))
	check(p.mirror.gangs[1].has_rally, "the rally point shows at once")
	p.step(false)
	check(p.real.gangs[1].has_rally and p.real.gangs[1].rally.is_equal_approx(Vector2(-3.0, 7.0)), "and is where it was put")
	for id in mine:
		check(p.real.body(id).order == SimWorld.ORDER_ATTACK_MOVE, "all three march")
	p.mirror.cmd_stop(1, mine)
	p.mirror.cmd_ping(1, Vector2(5, 5))
	p.step(false)
	check(p.real.body(mine[0]).order == SimWorld.ORDER_IDLE, "and stop when told to")
	check(p.mirror.events.has([SimWorld.EV_PING, 1, Vector2(5, 5)]), "a place pointed at comes back")


func test_net_the_server_has_the_last_word() -> void:
	var p := Pair.new(TestMaps.duel(), 0)
	HeadStart.give(p.real, 0, "1")
	p.step(false)
	p.slow = true
	var g := p.mirror.gangs[0]
	p.mirror.cmd_set_build(0, SimDefs.UNIT_BLECHKARREN)
	check(g.build_kind == SimDefs.UNIT_RABAUKEN, "what is not to be had yet does not even show")
	p.mirror.cmd_set_slot(0, 0, SimDefs.DOCTRINE_MASSE)
	check(g.slots[0] == SimDefs.DOCTRINE_MASSE and g.levels[SimDefs.DOCTRINE_MASSE] == 1, "the slot answers at once, with all it gives")
	p.mirror.cmd_set_build(0, SimDefs.UNIT_BLECHKARREN)
	check(g.build_kind == SimDefs.UNIT_BLECHKARREN, "so does the button next to it")
	for i in 3:
		p.step(false)
		check(g.slots[0] == SimDefs.DOCTRINE_MASSE and g.build_kind == SimDefs.UNIT_BLECHKARREN, "and it stays while the orders are under way")
		check(count(p.mirror.events, SimWorld.EV_SLOT) == 0, "but the news of it is the server's")
	# The scrap press is lost before they arrive.
	p.real.sectors[1].owner = SimDefs.NEUTRAL
	p.slow = false
	p.step(false)
	check(g.slots[0] == SimDefs.DOCTRINE_NONE and g.build_kind == SimDefs.UNIT_RABAUKEN, "the server says no, and nothing is left of it")


func test_net_a_plan_shows_at_once() -> void:
	var p := Pair.new(TestMaps.duel(), 0)
	p.enrich()
	p.step(false)
	p.slow = true
	var g := p.mirror.gangs[0]
	var at := p.real.sectors[2].flag + Vector2(9, 9)
	var gate := p.real.map.link_gates[1]
	p.mirror.cmd_place(0, SimDefs.UNIT_TOASTERTURM, at)
	p.mirror.cmd_place(0, SimDefs.UNIT_REIFENWALL, gate + Vector2(1, 2))
	p.mirror.cmd_place(0, SimDefs.UNIT_TOASTERTURM, at)
	p.mirror.cmd_ability(0, SimDefs.DOCTRINE_TECHNIK, Vector2(90, 0))
	for i in 4:
		check(g.site_places == PackedVector2Array([at, gate]), "a tower and a wall are on the plan, each of them once (%s)" % g.site_places)
		check(g.ability_wait[SimDefs.DOCTRINE_TECHNIK] > SimDefs.ABILITY_SECONDS - 1.0, "and the short circuit is used up")
		p.step(false)
	p.slow = false
	p.step(false)
	check(g.site_places == PackedVector2Array([at, gate]) and p.real.gangs[0].site_places == g.site_places, "the server has the same plan")
	check(count(p.mirror.events, SimWorld.EV_SITE) == 2 and count(p.mirror.events, SimWorld.EV_ABILITY) == 1, "and tells of it once")
	p.slow = true
	p.mirror.cmd_cancel_site(0, at + Vector2(1, 0))
	for i in 3:
		check(g.site_places == PackedVector2Array([gate]), "whatever is taken off is gone at once")
		p.step(false)
	p.slow = false
	p.step(false)
	check(p.real.gangs[0].site_places == PackedVector2Array([gate]) and g.site_places == p.real.gangs[0].site_places, "on the server as well")


func test_net_everybody_sees_the_turbo() -> void:
	var p := Pair.new(TestMaps.duel(), 0)
	p.enrich()
	p.real.gangs[1].turbo_left = 5.0
	p.step(false)
	check(p.mirror.gangs[1].turbo_left > 4.0, "the buggies of the others spit fire here, too")


func test_net_what_others_plan_stays_secret() -> void:
	var p := Pair.new(TestMaps.four(), 0, [0, 0, 1, 1])
	p.step(false)
	for g in p.real.gangs:
		p.real.cmd_set_rally(g.id, Vector2(3, 4))
		p.real.cmd_ping(g.id, Vector2(float(g.id), 0))
	p.step(false)
	check(p.mirror.gangs[1].has_rally, "a partner's rally point is known")
	check(not p.mirror.gangs[2].has_rally and not p.mirror.gangs[3].has_rally, "that of the others is not")
	var pings := p.mirror.events.filter(func(e: Array) -> bool: return e[0] == SimWorld.EV_PING)
	check(pings.map(func(e: Array) -> int: return e[1]) == [0, 1], "nor where they point")
	# Neither to be seen nor to be heard: a sound would give it away as well.
	p = Pair.new(TestMaps.duel(), 1)
	p.enrich()
	p.step(false)
	p.real.cmd_place(0, SimDefs.UNIT_TOASTERTURM, p.real.sectors[2].flag + Vector2(9, 9))
	p.step(false)
	check(p.real.gangs[0].site_places.size() == 1 and count(p.real.events, SimWorld.EV_SITE) == 1, "the other one plans a tower")
	check(count(p.mirror.events, SimWorld.EV_SITE) == 0 and p.mirror.gangs[0].site_places.is_empty(), "and nobody here gets to know")


func test_net_a_gap_is_jumped() -> void:
	var p := Pair.new(TestMaps.duel(), 0)
	p.step()
	check(not p.mirror.jumped, "one step after the other")
	for i in 80:
		for ai in p.ais:
			ai.tick(p.real)
		p.real.step()
	p.step()
	check(p.mirror.jumped, "eight seconds are missing")
	check(p.mirror.bodies.all(func(b: SimBody) -> bool: return b.prev_pos == b.pos), "nobody slides across the yard")
	check(p.mirror.bodies.size() == p.real.bodies.size() and p.mirror.tick == p.real.tick, "and all is as it should be")


# --- Whoever means ill ---------------------------------------------------------------

func test_net_garbage_is_no_order() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var good := NetCodec.pack_order({"t": SimWorld.CMD_MOVE, "ids": PackedInt32Array([1, 2, 2, 2]), "pos": Vector2(1, 2), "am": true})
	var read := NetCodec.unpack_order(good)
	check(read.get("ids") == PackedInt32Array([1, 2]), "every troop counts once")
	for size in good.size():
		check(NetCodec.unpack_order(good.slice(0, size)).is_empty(), "cut off after %d bytes" % size)
	check(NetCodec.unpack_order(good + PackedByteArray([0])).is_empty(), "one byte too many")
	var nan := NetCodec.pack_order({"t": SimWorld.CMD_PING, "pos": Vector2(NAN, 0)})
	check(NetCodec.unpack_order(nan).is_empty(), "a place that is no place")
	check(NetCodec.unpack_order(NetCodec.pack_order({"t": SimWorld.CMD_PING, "pos": Vector2(0, INF)})).is_empty(), "nor is the end of the world")
	var p := Pair.new(TestMaps.duel(), 0)
	p.enrich()
	var through := 0
	var types := {}
	for i in 20000:
		var data := PackedByteArray([NetCodec.ORDER, rng.randi_range(0, NetCodec.ORDERS.size() + 1)])
		for k in rng.randi_range(0, 24):
			data.append(rng.randi() & 255)
		var cmd := NetCodec.unpack_order(data)
		if not cmd.is_empty():
			cmd["g"] = rng.randi_range(0, 1)
			p.real.command(cmd)
			through += 1
			types[cmd["t"]] = true
		if i % 100 == 0:
			p.step(false)
	check(through > 50 and types.size() == NetCodec.ORDERS.size(), "some of it even makes sense (%d, %d kinds)" % [through, types.size()])
	for b in p.real.bodies:
		check(b.pos.is_finite() and p.real.map.sector_at(b.pos) >= 0, "and everybody still stands in the yard")


# --- Showing frames in time ------------------------------------------------------------

## Plays frames of a line that delivers them late now and then, and counts
## what comes of it: [seconds stood still, rest at the end].
func _play_line(delay: Callable, seconds: float) -> Array:
	var p := Pair.new(TestMaps.line(), 0)
	var feed := NetFeed.new(p.mirror)
	var under_way: Array = []
	var now := 0.0
	var next := 0.0
	var free := 0.0
	var stood := 0.0
	while now < seconds:
		now += 1.0 / 60.0
		if now >= next:
			p.real.step()
			# One after the other: a late frame holds up those behind it.
			free = maxf(free, next + float(delay.call(p.real.tick)))
			under_way.append([free, p.frame()])
			next += SimDefs.TICK
		while not under_way.is_empty() and under_way[0][0] <= now:
			feed.arrived(under_way.pop_front()[1])
		for i in feed.advance(1.0 / 60.0):
			p.mirror.step()
		if now > 5.0 and feed.starved > 0.0:
			stood += 1.0 / 60.0
	return [stood, float(p.real.tick - p.mirror.tick) * SimDefs.TICK]


func test_net_a_steady_line_is_shown_without_a_stop() -> void:
	var got := _play_line(func(_tick: int) -> float: return 0.04, 30.0)
	check(got[0] == 0.0, "nothing stands still (%.2f s)" % got[0])
	check(got[1] <= 0.31, "and it is not far behind (%.2f s)" % got[1])


func test_net_a_shaky_line_is_shown_almost_without_a_stop() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var got := _play_line(func(_tick: int) -> float: return 0.04 + rng.randf() * 0.08, 60.0)
	check(got[0] < 0.4, "it hardly ever stands still (%.2f s)" % got[0])
	check(got[1] <= 0.41, "and is not far behind (%.2f s)" % got[1])


func test_net_a_hiccup_is_caught_up_with() -> void:
	var got := _play_line(func(tick: int) -> float: return 0.7 if tick == 200 else 0.04, 60.0)
	check(got[0] > 0.2, "the hiccup is felt (%.2f s)" % got[0])
	check(got[1] <= 0.41, "but later it is made up for (%.2f s behind)" % got[1])
