extends SceneTree
## Lets equal costs of two kinds of troops fight on open ground, without
## graphics, and prints who wins and how much is left of the winner. What
## the display says about strong and weak rests on this.
##
##   godot --headless --path game --quit-after 3 --script res://tools/duels.gd
##
##   --cost=1,2,4,8      build cycles each side has spent on its troops
##   --seeds=12          fights for each line, half of them with sides swapped
##   --gap=30            metres between the two sides at the start
##
## Nobody gives orders during a fight: what clever hands could still turn is
## not in the numbers.


func _initialize() -> void:
	var costs: Array[int] = [1, 2, 4, 8]
	var fights := 12
	var gap := 30.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cost="):
			costs.clear()
			for c in a.substr(7).split(",", false):
				costs.append(int(c))
		elif a.begins_with("--seeds="):
			fights = int(a.substr(8))
		elif a.begins_with("--gap="):
			gap = float(a.substr(6))
	var duel := Duel.new()
	print("%-12s %-12s %5s  %9s  %s" % ["A", "B", "cost", "A wins", "left of the winner, in hundredths of what it brought"])
	var kinds := SimDefs.kinds_in_play()
	for a in kinds:
		for b in kinds.slice(kinds.find(a) + 1):
			for cost in costs:
				var r := duel.series(a, b, cost, fights, gap)
				var losses := float(fights) - r[0]
				print("%-12s %-12s %5d  %4d / %-3d  A %3.0f   B %3.0f   after %.0f s" % [
					SimDefs.UNIT_KEYS[a], SimDefs.UNIT_KEYS[b], cost, int(r[0]), fights,
					100.0 * r[1] / r[0] if r[0] > 0.0 else 0.0,
					100.0 * r[2] / losses if losses > 0.0 else 0.0, r[3] / float(fights)])
	duel.finish()
	print("RESULT: OK")
	quit()
