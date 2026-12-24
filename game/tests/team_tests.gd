extends RefCounted
## Rules for more than two gangs: everybody for himself, and in teams.

const PAIRS: Array[int] = [0, 0, 1, 1]

var failures: Array[String] = []
var _current: String = ""


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


# --- Helpers -----------------------------------------------------------------

## The map with four corners; gangs 0 and 1 (the upper row) against 2 and 3.
func pairs() -> SimWorld:
	return TestMaps.world(TestMaps.four(), 1, PackedInt32Array(PAIRS))


func run(w: SimWorld, seconds: float) -> Array:
	var all: Array = []
	for i in roundi(seconds / SimDefs.TICK):
		w.step()
		all.append_array(w.events)
	return all


func count(events: Array, type: int) -> int:
	return events.filter(func(e: Array) -> bool: return e[0] == type).size()


func bodies_of(w: SimWorld, gang: int) -> Array[SimBody]:
	var out: Array[SimBody] = []
	for b in w.bodies:
		if b.gang == gang:
			out.append(b)
	return out


func place(list: Array[SimBody], at: Vector2) -> void:
	for i in list.size():
		var b := list[i]
		b.pos = at + Vector2(float(i) * 1.6, 0.0)
		b.prev_pos = b.pos
		b.anchor = b.pos
		b.path = PackedVector3Array()
		b.path_i = 0


func give(w: SimWorld, sector: int, gang: int) -> void:
	w.sectors[sector].owner = gang
	w._recompute_supply()
	w._recompute_levels()


# --- Tests -------------------------------------------------------------------

func test_teams_without_them_everybody_is_alone() -> void:
	var w := TestMaps.world(TestMaps.four())
	check(w.gangs.size() == 4, "four gangs")
	check(w.friends(2, 2), "a gang is its own friend")
	check(not w.friends(0, 1), "and nobody else's")
	check(not w.friends(SimDefs.NEUTRAL, SimDefs.NEUTRAL), "neutral ground is nobody's friend")


func test_teams_do_not_fight_each_other() -> void:
	var w := pairs()
	place(bodies_of(w, 0), Vector2(0, -20))
	place(bodies_of(w, 1), Vector2(0, -23))
	check(count(run(w, 3.0), SimWorld.EV_FIRE) == 0, "partners leave each other alone")
	w.cmd_attack(0, PackedInt32Array([bodies_of(w, 0)[0].id]), bodies_of(w, 1)[0].id)
	check(count(run(w, 3.0), SimWorld.EV_FIRE) == 0, "even when told to attack")
	place(bodies_of(w, 2), Vector2(0, -26))
	check(count(run(w, 3.0), SimWorld.EV_FIRE) > 0, "but both fight the others")


func test_teams_hold_a_flag_together() -> void:
	var w := pairs()
	give(w, 1, 0)
	place(bodies_of(w, 1), w.sectors[1].flag + Vector2(0, 3))
	run(w, 8.0)
	check(w.sectors[1].owner == 0, "nobody takes a sector from his partner")
	check(w.sectors[1].cap_progress == 0.0, "nor begins to")
	# The partner's troops at the flag keep the others from taking it.
	for b in bodies_of(w, 1) + bodies_of(w, 2):
		b.reload = 1000
	place(bodies_of(w, 2), w.sectors[1].flag + Vector2(0, -3))
	run(w, 8.0)
	check(w.sectors[1].owner == 0 and w.sectors[1].contested, "a partner at the flag defends it")


func test_teams_take_a_flag_together() -> void:
	var w := pairs()
	place([bodies_of(w, 1)[0]] as Array[SimBody], w.sectors[4].flag + Vector2(0, 3))
	run(w, 3.0)
	var bar := w.sectors[4].cap_progress
	check(w.sectors[4].cap_gang == 1 and bar > 2.0, "gang 1 has begun")
	place([bodies_of(w, 0)[0]] as Array[SimBody], w.sectors[4].flag + Vector2(0, -3))
	run(w, 1.0)
	check(w.sectors[4].cap_gang == 1 and w.sectors[4].cap_progress > bar, "a partner beside it changes nothing")
	place([bodies_of(w, 1)[0]] as Array[SimBody], Vector2(60, -60))
	run(w, 0.1)
	check(w.sectors[4].cap_gang == 0 and w.sectors[4].cap_progress > bar, "he goes on when the first one leaves")


func test_teams_share_their_supply_lines() -> void:
	var w := pairs()
	# 0 | 1 | 2 are the upper row: the middle one belongs to the partner.
	give(w, 1, 1)
	give(w, 4, 0)
	check(w.sectors[4].supplied, "the chain may lead over a partner's land")
	give(w, 1, SimDefs.NEUTRAL)
	check(not w.sectors[4].supplied, "but not over neutral ground")
	var alone := TestMaps.world(TestMaps.four())
	give(alone, 1, 1)
	give(alone, 4, 0)
	check(not alone.sectors[4].supplied, "and without teams not over anybody's")


func test_a_partner_next_door_keeps_a_siege_away() -> void:
	var w := pairs()
	for g in w.gangs:
		g.been_out = true
	give(w, 1, 1)
	give(w, 7, 2)
	run(w, 0.2)
	check(w.gangs[0].siege_left <= 0.0, "the way out leads over the partner's land")
	check(w.gangs[3].siege_left <= 0.0, "and so for the other team")
	give(w, 1, SimDefs.NEUTRAL)
	run(w, 0.2)
	check(w.gangs[0].siege_left > 0.0 and w.gangs[1].siege_left > 0.0, "without it both are besieged")


func test_teams_play_on_until_both_headquarters_are_down() -> void:
	var w := pairs()
	w._eliminate(w.gangs[2], 0)
	check(w.phase == SimWorld.PHASE_RUNNING, "gang 3 still stands")
	check(bodies_of(w, 2).is_empty() and w.sectors[6].owner == SimDefs.NEUTRAL, "gang 2 is out")
	w._eliminate(w.gangs[0], 3)
	check(w.phase == SimWorld.PHASE_RUNNING, "one against one")
	w._eliminate(w.gangs[3], 1)
	check(w.phase == SimWorld.PHASE_ENDED and w.end_reason == SimWorld.END_HQ, "that was it")
	check(w.won_by(0) and w.won_by(1), "both of the team have won, also the one that fell")
	check(not w.won_by(2) and not w.won_by(3), "the others have not")


func test_everybody_for_himself_plays_on_until_one_is_left() -> void:
	var w := TestMaps.world(TestMaps.four())
	w._eliminate(w.gangs[1], 0)
	w._eliminate(w.gangs[2], 0)
	check(w.phase == SimWorld.PHASE_RUNNING, "two are left")
	w._eliminate(w.gangs[0], 3)
	check(w.phase == SimWorld.PHASE_ENDED and w.winner == 3, "one is left")


func test_teams_count_their_sectors_together() -> void:
	var w := pairs()
	give(w, 1, 0)
	give(w, 3, 2)
	give(w, 7, 2)
	check(w.supplied_by_side(0) == 3 and w.supplied_by_side(3) == 4, "three to four")
	check(w.leader() == 2, "the lower team is ahead")
	give(w, 5, 1)
	check(w.leader() == SimDefs.NEUTRAL, "four to four is a tie")
	w.time = SimDefs.MATCH_SECONDS
	give(w, 4, 1)
	run(w, 0.1)
	check(w.won_by(0) and w.won_by(1), "five to four wins at the end of the time")


func test_teams_count_their_lives_together() -> void:
	var w := pairs()
	w.hq_lives = 3
	give(w, 1, 0)
	w.gangs[0].falls = 2
	w.gangs[2].falls = 1
	w.gangs[3].falls = 1
	check(w.lives_by_side(1) == 4 and w.lives_by_side(2) == 4, "one and three are as many as two and two")
	check(w.leader() == 0, "so the sectors count")
	w.gangs[1].falls = 1
	check(w.leader() == 2, "one life outweighs a sector")
	w._eliminate(w.gangs[2], 0)
	check(w.lives_by_side(3) == 2 and w.leader() == 0, "whoever is out has no lives left")


func test_everybody_for_himself_needs_the_lead_in_overtime() -> void:
	var w := TestMaps.world(TestMaps.four())
	give(w, 1, 0)
	give(w, 3, 2)
	w.time = SimDefs.MATCH_SECONDS
	run(w, 0.1)
	check(w.phase == SimWorld.PHASE_OVERTIME, "two sides are equal")
	give(w, 7, 3)
	run(w, 0.1)
	check(w.phase == SimWorld.PHASE_OVERTIME, "a third one that catches up wins nothing")
	give(w, 4, 2)
	run(w, 0.1)
	check(w.phase == SimWorld.PHASE_ENDED and w.winner == 2, "whoever gets ahead of all others does")


func test_teams_throw_only_strangers_out() -> void:
	var w := pairs()
	place(bodies_of(w, 1), w.sectors[0].flag + Vector2(4, 0))
	place(bodies_of(w, 2), w.sectors[0].flag + Vector2(-4, 0))
	w._throw_out(w.gangs[0], 2)
	check(bodies_of(w, 1).all(func(b: SimBody) -> bool: return not b.dead), "the partner may stay")
	check(bodies_of(w, 2).all(func(b: SimBody) -> bool: return b.dead), "the others fly")


func test_teams_of_the_computer_play_a_match() -> void:
	for teams: Array[int] in [PAIRS, [] as Array[int]]:
		var w := TestMaps.world(TestMaps.four(), 7, PackedInt32Array(teams))
		var ais: Array[GangAi] = []
		for g in w.gangs:
			var ai := AiLevels.make([AiLevels.EASY, AiLevels.MEDIUM, AiLevels.HARD, AiLevels.HARD][g.id])
			ai.setup(g.id, 7)
			ais.append(ai)
		var wasted := 0
		var taken := 0
		while w.phase != SimWorld.PHASE_ENDED and w.time < 240.0:
			for ai in ais:
				ai.tick(w)
			w.step()
			taken += count(w.events, SimWorld.EV_CAPTURED)
			for e: Array in w.events:
				if e[0] == SimWorld.EV_FIRE and w.body(e[1]) != null and w.body(e[2]) != null:
					wasted += int(w.friends(w.body(e[1]).gang, w.body(e[2]).gang))
		check(taken >= 5, "all five sectors between them are taken (%d)" % taken)
		check(wasted == 0, "nobody shoots at his own side")


func test_teams_who_is_out_may_still_point_for_the_partner() -> void:
	var w := pairs()
	run(w, 0.3)
	w._eliminate(w.gangs[0], 2)
	w.cmd_ping(0, Vector2(10, 10))
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_MASSE)
	w.cmd_set_rally(0, Vector2(5, 5), true)
	var all := run(w, 0.2)
	check(count(all, SimWorld.EV_PING) == 1, "the partner sees where to look")
	check(w.gangs[0].slots[0] < 0 and not w.gangs[0].has_rally, "nothing else is heard of him")
