extends SceneTree
## How much work the server has with one match, and how much goes over the
## line: two people who play as well as the hard computer, minute by minute.
## With --computer the second one is the server's own hard computer, whose
## thinking counts as well. With --four there are four, each against all.
##
##   godot --headless --path game --script res://tests/server_load.gd [-- --minutes=6 --computer --four]
##
## Only the server's part is counted. The rooms a computer can carry are
## about 100 ms divided by the time for a step, for each of its cores one
## server can use, which is one.

const Rooms := preload("res://tests/server_tests.gd")


func _initialize() -> void:
	var minutes := 6
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--minutes="):
			minutes = int(a.substr(10))
	var computer := "--computer" in OS.get_cmdline_user_args()
	var t := Rooms.new()
	var maps := ServerHall.load_maps()
	var lineup := Lineup.FOUR if "--four" in OS.get_cmdline_user_args() else Lineup.DUEL
	t.open_hall([maps[Lineup.yard(lineup)][0]])
	var anna: Rooms.Listener = t.come()
	var people: Array[Rooms.Listener] = [anna]
	for seat in range(1, Lineup.seats(lineup)):
		if computer:
			t.say(anna, "fill", {"seat": seat, "level": AiLevels.HARD})
		else:
			people.append(t.come(t.code_of(anna)))
	t.into_the_match(anna, people.slice(1))
	var minds: Array[GangAi] = []
	for i in people.size():
		var ai := AiLevels.make(AiLevels.HARD)
		ai.setup(i, 5 + i)
		minds.append(ai)
	print("minute  squads  ms a step  longest  KB a second to each")
	for minute in minutes:
		var spent := 0
		var longest := 0
		var bytes := 0
		var steps := 0
		while steps < 600 and anna.room.state == NetProtocol.PLAYING:
			t.now += 100
			var from := Time.get_ticks_usec()
			t.hall.poll(t.now)
			var took := Time.get_ticks_usec() - from
			spent += took
			longest = maxi(longest, took)
			steps += 1
			for i in people.size():
				var guest := people[i]
				for frame in guest.frames:
					bytes += frame.size()
				guest.world.waiting.append_array(guest.frames)
				guest.frames.clear()
				while not guest.world.waiting.is_empty():
					guest.world.step()
				minds[i].tick(guest.world)
				t.hall.take(guest, NetCodec.pack_seen(guest.world.tick))
		if steps == 0:
			break
		print("%6d  %6d  %9.2f  %7.1f  %5.1f" % [minute + 1, anna.room.world.bodies.size(), spent / 1000.0 / steps, longest / 1000.0, bytes / 1000.0 / people.size() / (steps / 10.0)])
	quit()
