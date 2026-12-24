extends SceneTree
## Plays the computer against itself without graphics, one match for every
## seed, and prints how the matches went: for balancing, and to find matches
## that go wrong.
##
##   godot --headless --path game --quit-after 3 --script res://tools/series.gd -- --from=1 --to=100
##
##   --from=1 --to=100   the seeds to play
##   --map=duel_yard
##   --level=medium      how well both sides play: easy, medium, hard, or
##                       casual and beginner for guesses at how people play
##                       (see stand_in.gd), or holder and holder2, which sit
##                       on their lead (see holder.gd); --level0 and --level1
##                       set the two sides apart
##   --swap              play every seed a second time with the sides changed,
##                       or another seed if both sides are alike
##   --doctrines=all     what both sides may play: all, or some as in 0,3
##   --only0=0 --only1=3 one doctrine for each level and nothing else, to see
##                       in whole matches who beats whom
##   --fog[=off]         with or without fog
##   --ai0=NAME:VALUE    another value for something in the head of the first
##                       level, several with commas; --ai1 the same for the
##                       second one
##   --lives=3           how often a headquarters has to be overrun until its
##                       gang is out, 3 as in the game
##   --build=15          seconds of a build cycle
##   --set=1:plate:0.5   other values for a kind of troop, several with commas
##   --quiet             only the summary
##
## "Orders" are those that each side gave in a minute of play.
##
## A lead is counted in supplied sectors, as the display shows it. A lull is
## a time in which nobody is hit and no flag is fought for.

const StandIn := preload("res://tools/stand_in.gd")
const Holder := preload("res://tools/holder.gd")
const PEOPLE: Array[String] = ["casual", "beginner"]

var _doctrines: Array[int] = SimDefs.PLAYABLE_DOCTRINES.duplicate()
var _fog := SimDefs.FOG


func _initialize() -> void:
	var first := 1
	var last := 100
	var levels: Array[String] = ["medium", "medium"]
	var swap := false
	var map_name := "duel_yard"
	var quiet := false
	var lives := SimDefs.HQ_LIVES
	var only: Array[int] = [-1, -1]
	var heads: Array[String] = ["", ""]
	var types := ""
	var build := SimDefs.BUILD_SECONDS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			first = int(a.substr(7))
		elif a.begins_with("--to="):
			last = int(a.substr(5))
		elif a.begins_with("--level="):
			levels = [a.substr(8), a.substr(8)]
		elif a.begins_with("--level0="):
			levels[0] = a.substr(9)
		elif a.begins_with("--level1="):
			levels[1] = a.substr(9)
		elif a == "--swap":
			swap = true
		elif a.begins_with("--lives="):
			lives = maxi(1, int(a.substr(8)))
		elif a.begins_with("--build="):
			build = maxf(1.0, float(a.substr(8)))
		elif a.begins_with("--map="):
			map_name = a.substr(6)
		elif a.begins_with("--set="):
			for part in a.substr(6).split(",", false):
				var bits := part.split(":")
				if not SimDefs.unit(int(bits[0])).change(bits[1], bits[2]):
					printerr("no such value: ", bits[1])
					quit(1)
					return
		elif a == "--quiet":
			quiet = true
		elif a.begins_with("--doctrines="):
			_doctrines.assign(range(SimDefs.DOCTRINE_COUNT) if a.ends_with("all") else Array(a.substr(12).split_floats(",", false)).map(func(d: float) -> int: return int(d)))
		elif a.begins_with("--types="):
			types = a.substr(8)
		elif a.begins_with("--fog"):
			_fog = not a.ends_with("off")
		elif a.begins_with("--only"):
			only[int(a.substr(6, 1))] = int(a.substr(8))
		elif a.begins_with("--ai"):
			heads[int(a.substr(4, 1))] = a.substr(6)
	for level in levels:
		if not PEOPLE.has(level) and not level.begins_with("holder") and not AiLevels.KEYS.has(level):
			printerr("no such level: ", level)
			quit(1)
			return
	var map: SimMapData = load("res://maps/%s.res" % map_name)
	if types != "":
		# Buildings of one kind stand where others were: --types=2:3,3:2
		var moved := map.sector_types.duplicate()
		for pair in types.split(",", false):
			for i in moved.size():
				if map.sector_types[i] == int(pair.get_slice(":", 0)):
					moved[i] = int(pair.get_slice(":", 1))
		map.sector_types = moved
	if map == null:
		print("no such map: ", map_name)
		quit(1)
		return

	var wins: Array[int] = [0, 0]
	var draws := 0
	var reasons := {}
	var lengths: Array[float] = []
	var all_captures := 0
	var all_lead_changes := 0
	var turned := 0
	var lulls: Array[float] = []
	var odd: Array[String] = []
	var all_orders: Array[float] = [0.0, 0.0]
	var all_falls := 0
	var all_sieges := 0
	var saved := 0
	## For each level the matches in which it was the first to be ahead by a
	## life, and how many of these it won.
	var ahead: Array[int] = [0, 0]
	var ahead_won: Array[int] = [0, 0]
	## Matches won on time: by lives, and by lives with fewer sectors.
	var by_lives := 0
	var by_lives_alone := 0
	## For each level what it did in all matches together (see _count).
	var used: Array[Dictionary] = [{}, {}]
	var started := Time.get_ticks_msec()
	var rounds: Array[int] = []
	# Two alike would play the very same match again with the sides changed.
	var alike := levels[0] == levels[1] and only[0] == only[1] and heads[0] == heads[1]
	for match_seed in range(first, last + 1):
		rounds.append(match_seed)
		if swap:
			rounds.append(match_seed + 1000 if alike else -match_seed)
	for round_seed in rounds:
		# Counted for the levels, wherever they sat.
		var match_seed := absi(round_seed)
		var m := _play(map, match_seed, levels, only, heads, round_seed < 0, lives, build)
		if not quiet:
			print("seed %4d: %4.0f s, winner %2d (%s), sectors %d:%d, most %d:%d, taken %2d, lead changed %d times (last at %3.0f s), beaten %2d:%2d, longest lull %2.0f s (until %3.0f s)" % [
				match_seed, m.seconds, m.winner, _reason(m.reason), m.sectors[0], m.sectors[1], m.most[0], m.most[1],
				m.captures, m.lead_changes, m.last_change, m.beaten[0], m.beaten[1], m.lull, m.lull_until])
		if m.winner == 0 or m.winner == 1:
			wins[m.winner] += 1
			saved += int(m.falls[m.winner] > 0)
			if m.first_fall >= 0:
				ahead[1 - m.first_fall] += 1
				ahead_won[1 - m.first_fall] += int(m.winner != m.first_fall)
			if m.reason == SimWorld.END_TIME and m.falls[m.winner] < m.falls[1 - m.winner]:
				by_lives += 1
				by_lives_alone += int(m.sectors[m.winner] <= m.sectors[1 - m.winner])
			if m.first_lead >= 0 and m.first_lead != m.winner:
				turned += 1
		else:
			draws += 1
		reasons[_reason(m.reason)] = int(reasons.get(_reason(m.reason), 0)) + 1
		lengths.append(m.seconds)
		lulls.append(m.lull)
		all_captures += m.captures
		all_falls += m.falls[0] + m.falls[1]
		all_sieges += m.sieges
		all_lead_changes += m.lead_changes
		for i in 2:
			all_orders[i] += float(m.orders[i]) / maxf(float(m.seconds) / 60.0, 0.1)
		for line: String in m.odd:
			odd.append("seed %d: %s" % [match_seed, line])
		for i in 2:
			for key: String in m.used[i]:
				used[i][key] = float(used[i].get(key, 0.0)) + float(m.used[i][key])

	var count := lengths.size()
	if count == 0:
		quit()
		return
	lengths.sort()
	lulls.sort()
	print("")
	print("%d matches on %s, %s against %s%s, in %.0f s" % [count, map_name, levels[0], levels[1], " with changed sides" if swap else "", float(Time.get_ticks_msec() - started) / 1000.0])
	print("won: %s %d, %s %d, nobody %d" % [levels[0] if swap else "first gang", wins[0], levels[1] if swap else "second gang", wins[1], draws])
	print("orders a minute: %.0f and %.0f" % [all_orders[0] / float(count), all_orders[1] / float(count)])
	print("ended by: %s" % str(reasons))
	print("length: shortest %.0f s, middle %.0f s, longest %.0f s" % [lengths[0], lengths[count / 2], lengths[count - 1]])
	print("flags taken per match: %.1f   lead changes per match: %.1f" % [float(all_captures) / float(count), float(all_lead_changes) / float(count)])
	if lives > 1:
		print("headquarters overrun per match: %.1f   won by a gang whose own had been overrun: %d" % [float(all_falls) / float(count), saved])
		print("first ahead by a life: %s %d times and won %d, %s %d times and won %d" % [levels[0], ahead[0], ahead_won[0], levels[1], ahead[1], ahead_won[1]])
		print("won on time by lives: %d, of these without more sectors: %d" % [by_lives, by_lives_alone])
		print("lives lost by siege per match: %.2f" % (float(all_sieges) / float(count)))
	print("won by the side that was behind first: %d of %d decided matches" % [turned, wins[0] + wins[1]])
	print("longest lull of a match: middle %.0f s, longest %.0f s" % [lulls[count / 2], lulls[count - 1]])
	for i in 2:
		var line := "per match, %s:" % levels[i]
		var keys: Array = used[i].keys()
		keys.sort()
		for key: String in keys:
			line += " %s %.1f" % [key, float(used[i][key]) / float(count)]
		print(line)
	if odd.is_empty():
		print("nothing odd")
	else:
		print("odd:")
		for line in odd:
			print("  ", line)
	quit()


## One match. With `swapped` the second level sits on the first gang's side;
## what comes back is still in the order of the levels.
func _play(map: SimMapData, match_seed: int, levels: Array[String], only: Array[int], heads: Array[String], swapped: bool, lives: int, build: float) -> Dictionary:
	var nav := SimNav.new()
	nav.setup(map.navmesh)
	var w := SimWorld.new()
	w.hq_lives = lives
	w.build_seconds = build
	w.fog = _fog
	w.doctrines = _doctrines
	w.setup(map, nav, match_seed)
	var ais: Array[GangAi] = []
	for g in w.gangs:
		var side := mini(g.id, 1) if not swapped else 1 - mini(g.id, 1)
		var level := levels[side]
		var ai: GangAi = null
		if level.begins_with("holder"):
			ai = Holder.new(level == "holder2")
		elif PEOPLE.has(level):
			ai = StandIn.new(level == "beginner")
		else:
			ai = AiLevels.make(AiLevels.parse(level))
		ai.only = only[side]
		for part in heads[side].split(",", false):
			var bits := part.split(":")
			if ai.get(bits[0]) == null:
				printerr("nothing of that name in its head: ", bits[0])
			ai.set(bits[0], float(bits[1]))
		ai.setup(g.id, match_seed)
		ais.append(ai)

	var m := {
		"captures": 0, "beaten": [0, 0], "most": [0, 0], "sectors": [0, 0],
		"lead_changes": 0, "last_change": 0.0, "first_lead": -1, "odd": [],
		"lull": 0.0, "lull_until": 0.0, "first_fall": -1, "sieges": 0, "used": [{}, {}],
	}
	var lead := -1
	var last_action := 0.0
	var odd: Array = m.odd
	# Far more steps than the clock and the overtime allow.
	var limit := int((SimDefs.MATCH_SECONDS + SimDefs.OVERTIME_SECONDS) / SimDefs.TICK) + 100
	var steps := 0
	while w.phase != SimWorld.PHASE_ENDED and steps < limit:
		steps += 1
		for ai in ais:
			ai.tick(w)
		w.step()
		for e: Array in w.events:
			if e[0] == SimWorld.EV_HIT or e[0] == SimWorld.EV_CAPTURED or e[0] == SimWorld.EV_CAPTURE_STARTED:
				if w.time - last_action > float(m.lull):
					m.lull = w.time - last_action
					m.lull_until = w.time
				last_action = w.time
			_count(m.used, e)
			if e[0] == SimWorld.EV_CAPTURED and int(e[2]) >= 0 and int(e[3]) >= 0:
				_count_cut(w, m.used[int(e[2])], int(e[3]))
			if e[0] == SimWorld.EV_CAPTURED and int(e[2]) >= 0:
				m.captures += 1
			elif e[0] == SimWorld.EV_THROWN_OUT or e[0] == SimWorld.EV_ELIMINATED:
				if int(m.first_fall) < 0:
					m.first_fall = int(e[1])
				if int(e[2]) < 0:
					m.sieges += 1
			elif e[0] == SimWorld.EV_DEFEATED:
				var by := int(e[3])
				if by == 0 or by == 1:
					m.beaten[1 - by] += 1
		var held: Array[int] = [w.gangs[0].supplied_count, w.gangs[1].supplied_count]
		for i in 2:
			m.most[i] = maxi(m.most[i], held[i])
		if held[0] != held[1]:
			var now := 0 if held[0] > held[1] else 1
			if now != lead:
				if lead >= 0:
					m.lead_changes += 1
					m.last_change = w.time
				else:
					m.first_lead = now
				lead = now
		if steps % 10 == 0:
			for i in 2:
				if _idles(w, w.gangs[i]):
					m.used[i]["idle"] = float(m.used[i].get("idle", 0.0)) + 10.0 * SimDefs.TICK
		if steps % 50 == 0:
			for g in w.gangs:
				if g.used_slots > SimDefs.TROOP_CAP + 0.001 and odd.size() < 3:
					odd.append("gang %d holds %.1f troop slots at %.0f s" % [g.id, g.used_slots, w.time])
			for b in w.bodies:
				if (is_nan(b.pos.x) or is_nan(b.pos.y) or absf(b.pos.x) > map.size.x or absf(b.pos.y) > map.size.y) and odd.size() < 3:
					odd.append("troop %d stands at %s at %.0f s" % [b.id, b.pos, w.time])
	if w.phase != SimWorld.PHASE_ENDED:
		odd.append("did not end within %d steps" % limit)
	if m.captures == 0:
		odd.append("no flag was taken")
	if m.beaten[0] + m.beaten[1] == 0:
		odd.append("nobody was beaten")
	m.seconds = w.time
	m.winner = w.winner
	m.reason = w.end_reason
	m.sectors = [w.gangs[0].supplied_count, w.gangs[1].supplied_count]
	m.orders = [ais[0].orders, ais[1].orders]
	m.falls = [w.gangs[0].falls, w.gangs[1].falls]
	if swapped:
		for key: String in ["sectors", "most", "beaten", "orders", "falls", "used"]:
			(m[key] as Array).reverse()
		m.winner = 1 - w.winner if w.winner >= 0 else w.winner
		m.first_lead = 1 - m.first_lead if m.first_lead >= 0 else m.first_lead
		m.first_fall = 1 - m.first_fall if m.first_fall >= 0 else m.first_fall
	nav.free_rids()
	return m


## Flags taken from the other gang (`theft`), how many of these cut other
## sectors off from its headquarters (`cut`), and how many sectors that were
## (`lost`).
func _count_cut(w: SimWorld, used: Dictionary, from: int) -> void:
	var lost := 0
	for e: Array in w.events:
		if e[0] == SimWorld.EV_SUPPLY and not bool(e[2]) and w.sectors[int(e[1])].owner == from:
			lost += 1
	used["theft"] = float(used.get("theft", 0.0)) + 1.0
	used["cut"] = float(used.get("cut", 0.0)) + float(lost > 0)
	used["lost"] = float(used.get("lost", 0.0)) + float(lost)


## Whether a gang sits on a doctrine that is of no use to it, although it could
## have another one.
func _idles(w: SimWorld, g: SimGang) -> bool:
	var useless := false
	for d in g.slots:
		useless = useless or d != SimDefs.DOCTRINE_NONE and w.strength(g, d) == 0
	if not useless:
		return false
	for d in w.doctrines:
		if not g.slots.has(d) and w.doctrine_available(g, d):
			return true
	return false


## What each side builds, takes and uses: kinds by name, `slot` for every
## doctrine put into a slot, `cast` for every ability. The seconds of `idle`
## are added on the way.
func _count(used: Array, e: Array) -> void:
	var key := ""
	var n := 1.0
	match int(e[0]):
		SimWorld.EV_BUILT:
			key = String(SimDefs.UNIT_KEYS[e[2]])
			n = float(e[3])
		SimWorld.EV_SLOT:
			key = "slot"
		SimWorld.EV_ABILITY:
			key = "cast"
		SimWorld.EV_SCRAPPED:
			return
	if key != "" and int(e[1]) < 2:
		used[int(e[1])][key] = float(used[int(e[1])].get(key, 0.0)) + n


func _reason(reason: int) -> String:
	match reason:
		SimWorld.END_HQ:
			return "headquarters"
		SimWorld.END_TIME:
			return "time"
		SimWorld.END_SUDDEN_DEATH:
			return "overtime"
		SimWorld.END_SIEGE:
			return "siege"
		SimWorld.END_DRAW:
			return "draw"
	return "none"
