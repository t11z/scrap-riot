extends RefCounted
## Checks on the rules by which the game draws the yard smaller on weak
## graphics (AutoScale), played through with made-up computers: a computer
## here is the time its processor needs for a picture, the time its graphics
## needs to fill the whole window, and the pictures a second its screen
## shows at most.

var failures: Array[String] = []
var _current: String = ""
var _now := 0
## The made-up screen shows every picture for a whole number of its
## refreshes, as a screen does that waits for each picture to be complete.
var _whole_refreshes := false


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


## A visit begins with what the last one left in the settings.
func _visit(saved_level: int = 0, rest: int = 0) -> AutoScale:
	GameSettings.read_only = true
	GameSettings.view_level = saved_level
	GameSettings.view_rest = rest
	return _come_back()


## The next visit: the settings stay as they are.
func _come_back() -> AutoScale:
	_now = 1000000
	var a := AutoScale.new()
	a.begin()
	return a


func _leave(a: AutoScale) -> void:
	a.free()
	_whole_refreshes = false
	Quality.use(0)
	GameSettings.quality = Quality.AUTO
	GameSettings.view_level = 0
	GameSettings.view_rest = 0
	GameSettings.read_only = false


## Pictures a second of a made-up computer at a level.
func _rate(lvl: int, cpu_ms: float, gpu_ms: float, cap: float = 60.0) -> float:
	var part := float(Quality.LOOKS[lvl]["part"])
	var ms := cpu_ms + gpu_ms * part * part
	if _whole_refreshes:
		return cap / ceilf(ms * cap / 1000.0)
	return minf(cap, 1000.0 / ms)


## Lets the computer run for so many seconds. Returns how often the level
## changed.
func _run(a: AutoScale, seconds: int, cpu_ms: float, gpu_ms: float, cap: float = 60.0) -> int:
	var changes := 0
	for i in seconds:
		_now += 1000000
		var before := a.level
		a.judge(_rate(a.level, cpu_ms, gpu_ms, cap), _now)
		if a.level != before:
			changes += 1
	return changes


func test_view_weak_graphics_steps_down_once_and_stays() -> void:
	# 34 pictures a second at full size, 50 one level smaller.
	var a := _visit()
	check(_run(a, 2, 4.0, 25.0) == 1, "two slow seconds lead to one step")
	check(a.level == 1, "one level smaller")
	check(is_equal_approx(YardPicture.part, 0.8), "the yard is drawn at 80 %")
	check(YardPicture.shadows and YardPicture.smooth == Viewport.MSAA_2X, "with shadows and a little less smooth")
	check(_run(a, 600, 4.0, 25.0) == 0, "and there it stays")
	check(GameSettings.view_level == 1, "the level is kept for the next visit")
	check(GameSettings.view_rest == AutoScale.REST_MATCHES, "a larger level is left alone for some matches")
	_leave(a)


func test_view_very_weak_graphics_reaches_the_smallest_level_fast() -> void:
	# 16 pictures a second at full size, 53 at the smallest level.
	var a := _visit()
	_run(a, 8, 4.0, 60.0)
	check(a.level == Quality.LOOKS.size() - 1, "the smallest level after eight seconds, got %d" % a.level)
	check(not YardPicture.shadows, "without shadows of the figures")
	check(_run(a, 300, 4.0, 60.0) == 0, "and there it stays")
	_leave(a)


func test_view_a_step_that_does_not_help_is_taken_back() -> void:
	# The processor is slow: 31 pictures a second whatever the size.
	var a := _visit()
	_run(a, 2, 30.0, 2.0)
	check(a.level == 1, "it tries one level smaller")
	_run(a, 2, 30.0, 2.0)
	check(a.level == 3, "then the next ones")
	_run(a, 1, 30.0, 2.0)
	check(a.level == 0, "and takes all of it back")
	# A try is four changes: three levels down and back.
	var changes := _run(a, 300, 30.0, 2.0)
	check(changes == 8, "it tries again only now and then: %d changes in five minutes" % changes)
	check(a.level == 0, "full size in between")
	check(GameSettings.view_level == 0, "nothing is kept for the next visit")
	_leave(a)


func test_view_a_small_gain_is_not_worth_a_softer_picture() -> void:
	# 42 pictures a second at full size, 44 one level smaller.
	var a := _visit()
	_run(a, 5, 20.0, 4.0)
	check(a.level == 0, "taken back")
	check(GameSettings.view_level == 0, "nothing kept")
	_leave(a)


func test_view_one_level_may_bring_nothing_where_two_bring_much() -> void:
	# A screen of 60 refreshes a second that holds every picture until the
	# next is complete: 30 pictures a second at full size and one level
	# smaller, 60 two levels smaller.
	_whole_refreshes = true
	var a := _visit()
	_run(a, 4, 4.0, 21.0)
	check(a.level == 2, "two levels smaller after four seconds, got level %d" % a.level)
	check(_run(a, 600, 4.0, 21.0) == 0, "and there it stays")
	check(GameSettings.view_level == 2, "kept for the next visit")
	_leave(a)


func test_view_a_level_chosen_by_mistake_does_not_stay() -> void:
	# The last visit left a small level, but it is the processor that is
	# slow: no stretch of running well will ever come.
	var a := _visit(2)
	_run(a, 40, 30.0, 2.0)
	check(a.level == 0, "back at full size within forty seconds, got level %d" % a.level)
	check(GameSettings.view_level == 0, "and that is kept")
	_leave(a)


func test_view_a_faster_computer_gets_its_sharp_picture_back() -> void:
	# The last visit left a small level; now everything runs at the pace of
	# the screen.
	var a := _visit(2)
	check(_run(a, 200, 4.0, 5.0) == 0, "behind the title nothing is tried")
	a.playing = true
	a.match_started()
	check(_run(a, int(AutoScale.CALM) - 1, 4.0, 5.0) == 0, "not before it ran well for a while")
	_run(a, 2, 4.0, 5.0)
	check(a.level == 1, "then one level larger")
	_run(a, int(AutoScale.CALM) + 2, 4.0, 5.0)
	check(a.level == 0, "and after another while the next")
	check(GameSettings.view_level == 0, "kept for the next visit")
	_leave(a)


func test_view_a_level_that_is_needed_is_left_alone_for_some_matches() -> void:
	# 50 pictures a second one level smaller, 34 at full size.
	var a := _visit(1)
	a.playing = true
	a.match_started()
	var changes := _run(a, int(AutoScale.CALM) + 2, 4.0, 25.0)
	check(changes == 2 and a.level == 1, "one try of the larger level, taken back")
	check(_run(a, 600, 4.0, 25.0) == 0, "no second try during this visit")
	check(GameSettings.view_rest == AutoScale.REST_MATCHES, "and none in the next matches")
	a.free()
	# The next visits: nothing is tried until the matches have passed.
	a = _come_back()
	a.playing = true
	for m in AutoScale.REST_MATCHES:
		a.match_started()
		check(_run(a, 200, 4.0, 25.0) == 0, "match %d runs undisturbed" % (m + 1))
	a.match_started()
	changes = _run(a, int(AutoScale.CALM) + 2, 4.0, 25.0)
	check(changes == 2 and a.level == 1, "then one try again, taken back")
	_leave(a)


func test_view_a_new_match_takes_an_unjudged_try_back() -> void:
	var a := _visit()
	_run(a, 2, 4.0, 25.0)
	check(a.level == 1, "a try is under way")
	a.match_started()
	check(a.level == 0, "taken back")
	check(GameSettings.view_level == 0, "nothing kept")
	_leave(a)


func test_view_at_the_smallest_level_nothing_flaps() -> void:
	# Too slow even at the smallest level: 23 pictures a second there.
	var a := _visit()
	_run(a, 10, 4.0, 160.0)
	check(a.level == Quality.LOOKS.size() - 1, "the smallest level")
	a.playing = true
	a.match_started()
	check(_run(a, 900, 4.0, 160.0) == 0, "and no change in a whole match")
	_leave(a)


func test_view_a_level_chosen_by_hand_is_left_alone() -> void:
	# The game had settled on the second look.
	var a := _visit(1)
	AutoScale.one = a
	check(Quality.text_key() == "GRAPHICS_AUTO_MEDIUM", "the button says so: %s" % Quality.text_key())
	var looks: Array[int] = []
	for level: int in [Quality.HIGH, Quality.MEDIUM, Quality.LOW]:
		GameSettings.next_quality()
		check(GameSettings.quality == level, "one level after the other")
		check(Quality.text_key() == "GRAPHICS_" + Quality.KEYS[level].to_upper(), "and the button names it")
		looks.append(a.level)
		check(is_equal_approx(YardPicture.part, float(Quality.LOOKS[a.level]["part"])), "drawn that way at once")
	check(looks[0] == 0 and looks[1] == 1 and looks[2] == 2, "each a lighter look: %s" % [looks])
	check(GameSettings.view_level == 1, "what the game had found is kept")
	GameSettings.next_quality()
	check(GameSettings.quality == Quality.AUTO and a.level == 1, "and it goes on from there")
	AutoScale.one = null
	_leave(a)
	for lang in GameSettings.LANGUAGES:
		var texts := load("res://i18n/strings.%s.translation" % lang) as Translation
		for key: String in ["AUTO_HIGH", "AUTO_MEDIUM", "AUTO_LOW", "HIGH", "MEDIUM", "LOW"]:
			check(not String(texts.get_message("GRAPHICS_" + key)).is_empty(), "%s in %s" % [key, lang])


func test_view_the_mouse_moves_the_view_only_at_the_edges() -> void:
	var screen := Vector2(1600, 900)
	for band: float in [CameraRig.EDGE_FULL, CameraRig.EDGE_WINDOW]:
		check(CameraRig.edge_push(screen * 0.5, screen, band) == Vector2.ZERO, "not in the middle")
		check(CameraRig.edge_push(Vector2(band + 1.0, 450), screen, band) == Vector2.ZERO, "not beside the band")
		check(CameraRig.edge_push(Vector2(0, 450), screen, band) == Vector2(-1, 0), "left")
		check(CameraRig.edge_push(Vector2(1599, 450), screen, band) == Vector2(1, 0), "right")
		check(CameraRig.edge_push(Vector2(800, 0), screen, band) == Vector2(0, -1), "up")
		check(CameraRig.edge_push(Vector2(800, 899), screen, band) == Vector2(0, 1), "down")
		check(CameraRig.edge_push(Vector2(0, 0), screen, band) == Vector2(-1, -1), "aslant in a corner")
		var slant := CameraRig.edge_push(Vector2(1599, 40), screen, band)
		check(slant.x == 1.0 and slant.y < -0.3 and slant.y > -1.0, "a little aslant near a corner: %s" % slant)
	var half := CameraRig.edge_push(Vector2(CameraRig.EDGE_WINDOW * 0.5, 450), screen, CameraRig.EDGE_WINDOW)
	check(absf(half.x + 0.5) < 0.01, "slower further away from the edge: %s" % half)
	# While a button is held the browser goes on telling places outside.
	check(CameraRig.edge_push(Vector2(-300, 450), screen, CameraRig.EDGE_WINDOW) == Vector2(-1, 0), "beyond the edge")


func test_view_a_touchpad_zooms_by_the_way_of_the_fingers() -> void:
	var cam := CameraRig.new()
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	cam.set("_zoom_goal", 60.0)
	for i in 10:
		wheel.factor = 0.1
		cam.turn_wheel(wheel)
	var by_finger: float = cam.get("_zoom_goal")
	cam.set("_zoom_goal", 60.0)
	wheel.factor = 1.0
	cam.turn_wheel(wheel)
	var by_click: float = cam.get("_zoom_goal")
	check(is_equal_approx(by_click, 60.0 * CameraRig.CLOSER), "a click is a click: %.2f" % by_click)
	check(absf(by_finger - by_click) < 0.01, "ten small parts make one: %.2f" % by_finger)
	wheel.pressed = false
	cam.turn_wheel(wheel)
	check(cam.get("_zoom_goal") == by_click, "letting go counts for nothing")
	check(CameraRig.clicks_of(0.0, false) == 1.0, "an event without a measure is a click")
	check(CameraRig.clicks_of(3.0, true) == 1.0, "three lines are a click in the browser")
	check(is_equal_approx(CameraRig.clicks_of(0.36, true), 0.12), "and less is less")
	cam.free()


func test_view_nothing_stays_held_in_another_window() -> void:
	var cam := CameraRig.new()
	var down := InputEventKey.new()
	down.keycode = KEY_D
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	check(cam.call("_keys") == Vector2.RIGHT, "a held key moves the view")
	cam.set("_dragging", true)
	cam.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	Input.flush_buffered_events()
	check(cam.call("_keys") == Vector2.ZERO, "and is let go when somebody changes to another window")
	check(not cam.get("_dragging"), "just as the middle button is")
	cam.free()
	var input := InputController.new()
	for what: int in [Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_PAUSED]:
		input.set("_pressed", true)
		input.set("_dragging", true)
		input.notification(what)
		check(not input.get("_pressed") and not input.get("_dragging"), "a box ends with it")
	input.free()


func test_view_an_order_without_troops_is_answered() -> void:
	var w := TestMaps.world(TestMaps.duel())
	var scene := MatchScene.new()
	scene.world = w
	scene.local_gang = 0
	scene.units = UnitLayer.new()
	scene.units.setup(w.map, w)
	for b in w.bodies:
		scene.units.add_body(b)
	var input := InputController.new()
	input.scene = scene
	var heard: Array[String] = []
	input.order_missed.connect(func(why: StringName) -> void: heard.append(String(why)))
	var goal := w.sectors[1].flag
	input.go(goal, false)
	input.call("_order_at", Vector2.ZERO, false)
	input.stop()
	check(str(heard) == str(["nobody", "nobody", "nobody"]), "nobody is picked: %s" % [heard])
	check(not input.get("_knows"), "that was no order yet")
	heard.clear()
	input.select_all()
	check(input.selected.size() == SimDefs.START_TROOPS, "all are picked: %d" % input.selected.size())
	input.go(goal, false)
	check(heard.is_empty() and input.get("_knows"), "an order that is followed says nothing")
	for b in w.bodies.duplicate():
		if b.gang == 0:
			scene.units.on_defeated(b.id, b.pos)
	input.select_all()
	check(str(heard) == str(["none"]), "no troop is left: %s" % [heard])
	input.free()
	scene.units.free()
	scene.free()


## Which gangs the fields of the bar show, from left to right.
func _row(bar: GangBar) -> Array[int]:
	var out: Array[int] = []
	for f: GangBar.Field in bar.get("_fields"):
		out.append(f.gang)
	return out


func test_view_the_bar_keeps_rivals_right_of_the_clock() -> void:
	for teams: Array in [[0, 1, 2, 3], [0, 0, 1, 1]]:
		var pairs := int(teams[1]) == 0
		var w := TestMaps.world(TestMaps.four(), 1, PackedInt32Array(teams))
		w.step()
		var bar := GangBar.new(w, 2)
		var order: Array[int] = []
		for card: GangBar.Card in bar.get("_cards"):
			order.append(card.gang)
		check(str(order) == str([2, 3, 0, 1]), "the own card comes first: %s" % [order])
		check(int(bar.get("_left")) == (2 if pairs else 1), "only the own side is left of the clock")
		bar.watch(w)
		var row := _row(bar)
		var left := row.slice(0, row.find(SimDefs.NEUTRAL))
		var right := row.slice(row.rfind(SimDefs.NEUTRAL) + 1)
		check(str(left) == str([2, 3] if pairs else [2]), "the own side fills from the left: %s" % [row])
		check(str(right) == str([0, 1] if pairs else [3, 0, 1]), "all others from the right: %s" % [row])
		bar.free()
	# With three of them one is on the left and two are on the right.
	var w := TestMaps.world(TestMaps.three())
	w.step()
	var bar := GangBar.new(w, 1)
	bar.watch(w)
	check(str(_row(bar)) == str([1, -1, -1, -1, -1, 2, 0]) and int(bar.get("_left")) == 1, "three gangs around the clock: %s" % [_row(bar)])
	w.gangs[2].alive = false
	var ranks: Array = bar.places(w, 0).map(func(place: Dictionary) -> int: return place["gang"])
	check(str(ranks) == str([0, 1, 2]), "and three places at the end: %s" % [ranks])
	bar.free()


func test_view_the_end_ranks_those_who_are_out_last() -> void:
	var w := TestMaps.world(TestMaps.four())
	w.step()
	var bar := GangBar.new(w, 0)
	w.gangs[1].falls = 1
	w.sectors[7].owner = 3
	w._recompute_supply()
	w.gangs[0].alive = false
	bar.watch(w)
	var ranks: Array[int] = []
	for place in bar.places(w, SimDefs.NEUTRAL):
		ranks.append(int(place["gang"]))
	check(str(ranks) == str([3, 2, 1, 0]), "more sectors, then more lives, then who is still in: %s" % [ranks])
	check(int(bar.places(w, 1)[0]["gang"]) == 1, "whoever has won comes first in any case")
	bar.free()
	# Two partners win together, even if one of them is out.
	w = TestMaps.world(TestMaps.four(), 1, PackedInt32Array([0, 0, 1, 1]))
	w.step()
	w.sectors[7].owner = 0
	w._recompute_supply()
	w.gangs[3].alive = false
	bar = GangBar.new(w, 0)
	var won: Array = bar.places(w, 2).map(func(place: Dictionary) -> String: return "%d%s" % [place["gang"], " won" if place["won"] else ""])
	check(str(won) == str(["2 won", "3 won", "0", "1"]), "both partners come first and wear the crown: %s" % [won])
	for lang in GameSettings.LANGUAGES:
		var texts := load("res://i18n/together.%s.translation" % lang) as Translation
		for key: String in load("res://client/main.gd").TOLD_OF_TEAMS:
			check(not String(texts.get_message(key)).is_empty(), "%s in %s" % [key, lang])
	bar.free()


func test_view_who_is_out_looks_on() -> void:
	for teams: Array in [[0, 1, 2, 3], [0, 0, 1, 1]]:
		var w := TestMaps.world(TestMaps.four(), 1, PackedInt32Array(teams))
		var scene := MatchScene.new()
		scene.world = w
		scene.local_gang = 0
		scene.units = UnitLayer.new()
		scene.units.setup(w.map, w)
		scene.units.side = 0
		scene.fog = FogView.new()
		scene.input = InputController.new()
		scene.input.scene = scene
		scene.input.start_rally()
		var told: Array[int] = []
		scene.benched.connect(func() -> void: told.append(1))
		w._eliminate(w.gangs[0], 2)
		for i in 2:
			scene.call("_look_on")
		check(scene.out and told.size() == 1, "it is told once")
		check(scene.input.mode == InputController.MODE_NONE, "no order waits for a place any more")
		var alone := int(teams[1]) != 0
		check(scene.fog.open == alone, "the dust lifts when nobody of the side is left" if alone else "with a partner the match stays in the dust")
		check(scene.partner_plays() != alone, "a partner plays on")
		if not alone:
			w._eliminate(w.gangs[1], 2)
			check(w.phase == SimWorld.PHASE_ENDED, "that was the last one of the side")
		scene.input.free()
		scene.units.free()
		scene.fog.free()
		scene.free()


func test_view_all_of_a_troop_throw_between_two_shots() -> void:
	var w := TestMaps.world(TestMaps.duel())
	var layer := UnitLayer.new()
	layer.setup(w.map, w)
	for b in w.bodies:
		layer.add_body(b)
	var who := w.bodies[0]
	var at := w.bodies[3]
	who.target_id = at.id
	var thrown: Array[float] = []
	layer.turn_to_throw.connect(func(_a: int, _t: int, _f: float) -> void:
		thrown.append(layer.now)
		layer.throw(who.id, at.id))
	var v := layer.view(who.id)
	for living: int in [3, 2, 1]:
		while v.living > living:
			v.living -= 1
			v.figs.pop_back()
		thrown.clear()
		var before := v.shots
		layer.on_fire(who.id, at.id, 0.4)
		for step in 54:
			layer.now += 1.0 / 60.0
			layer._tick_turns()
		check(thrown.size() == living - 1, "%d raccoons: %d more stones after the first" % [living, thrown.size()])
		check(v.shots - before == living, "each of the %d has thrown once" % living)
	# Nobody throws after someone the troop has turned away from.
	v.living = 1
	layer.add_body(w.bodies[1])
	var other := w.bodies[1]
	other.target_id = at.id
	thrown.clear()
	layer.on_fire(other.id, at.id, 0.4)
	other.target_id = 0
	for step in 54:
		layer.now += 1.0 / 60.0
		layer._tick_turns()
	check(thrown.is_empty(), "no stone at a target that was given up")
	layer.free()


## Somebody who looks on and sees the whole yard.
class Onlooker extends Director:
	func _in_sight(_p: Vector2) -> bool:
		return true


func test_view_the_onlooker_forgets_what_is_long_over() -> void:
	var on := Onlooker.new()
	on._add(Vector2(40, -30), 4.0)
	for i in 400:
		on._look()
	check(on._goal.is_equal_approx(Vector2(40, -30)), "the view stays at the last thing that happened, not at %s" % on._goal)
	check(on._heat.is_empty(), "and nobody thinks of it any more")
	on.free()


func test_view_every_lineup_fits_its_tile() -> void:
	var s := LineupSwitch.new()
	for lang in GameSettings.LANGUAGES:
		var texts := load("res://i18n/together.%s.translation" % lang) as Translation
		for which in Lineup.COUNT:
			var name := String(texts.get_message(Lineup.text(which)))
			check(UiKit.text_width(name, TileSwitch.TEXT) < s._tile_size.x - 20.0, "%s has room for its name (%s)" % [Lineup.KEYS[which], name])
	s.free()


func test_view_a_switch_passes_over_what_cannot_be_had() -> void:
	var told: Array[int] = []
	var s := LineupSwitch.new()
	s.chosen.connect(func(which: int) -> void: told.append(which))
	s.barred = [Lineup.THREE, Lineup.FOUR] as Array[int]
	s.step(1)
	check(told == [Lineup.TEAMS] and s.shown == Lineup.TEAMS, "the next one is the one after them")
	s.step(1)
	s.choose(Lineup.FOUR)
	check(told.size() == 1 and s.shown == Lineup.TEAMS, "at the end it stays, and nobody gets what is barred")
	s.locked = true
	s.step(-1)
	check(told.size() == 1, "and who only looks on changes nothing")
	s.free()


func test_view_every_machine_carries_the_sign_of_its_gang() -> void:
	_current = "signs of the gangs"
	for kind: int in MachineLook.SPECS:
		var spec: Dictionary = MachineLook.SPECS[kind]
		check(spec.has("sign"), "a place for the sign on %d" % kind)
		# Whichever way the machine stands, the sign looks at the camera.
		for turn in 8:
			var on := Transform3D(Basis(Vector3.UP, TAU * turn / 8.0), Vector3(5.0, 1.0, -3.0))
			var sign_at := MachineLook.sign_place(spec, on, MachineLook.SIGN_LOOKS)
			check(sign_at.basis.x.normalized().dot(Vector3.BACK) > 0.9, "it looks south")
			check(sign_at.basis.determinant() > 0.0, "and is not turned inside out")
	var seen := {}
	for gang in Animals.COUNT:
		seen[FigureCrowd.mascot(gang)] = true
	check(seen.size() == Animals.COUNT, "every gang has a sign of its own")


func test_view_every_animal_has_a_voice_and_stickers() -> void:
	_current = "animals, voices and stickers"
	var sheets := {}
	# The public repository has no sounds (assets/README.md).
	var heard := DirAccess.dir_exists_absolute(SoundBank.DIR)
	for animal in Animals.COUNT:
		sheets[EmoteArt.path(animal)] = true
		check(FileAccess.file_exists(EmoteArt.path(animal)), "there are stickers of the %s" % Animals.NAMES[animal])
		for sound: StringName in SoundBank.SOUNDS:
			if heard and SoundBank.is_voice(sound):
				var file := "%s%s_1.ogg" % [SoundBank.DIR, SoundBank.spoken(sound, animal)]
				check(FileAccess.file_exists(file), "there is %s" % file)
	check(sheets.size() == Animals.COUNT, "each has a sheet of its own")


func test_view_every_animal_has_one_seat() -> void:
	_current = "animals and seats"
	Animals.sit(PackedInt32Array([Animals.RAT, Animals.RAT]))
	check(Animals.of(0) == Animals.RAT and Animals.of(1) == Animals.RACCOON, "who comes too late takes the next one that is left")
	Animals.sit(Animals.against(Animals.CROW, Animals.RACCOON, 2))
	var there := {}
	for seat in Animals.COUNT:
		there[Animals.of(seat)] = true
	check(Animals.of(0) == Animals.CROW and Animals.of(2) == Animals.RACCOON and there.size() == Animals.COUNT, "two are given, the others fill up")
	check(Animals.of(-1) == -1 and Palette.gang(0) == Palette.GANGS[Animals.CROW], "nobody stays nobody, and the colour goes with the animal")
	var ring := FigureCrowd.of(FigureCrowd.RABAUKE, 0)
	check(ring != FigureCrowd.of(FigureCrowd.RABAUKE, 1) and FigureCrowd.file_of(ring) == "crow/rabauke", "each gang has figures of its own")
	check(FigureCrowd.of(FigureCrowd.SHARED - 1, 0) == FigureCrowd.of(FigureCrowd.SHARED - 1, 1), "and machines are the same for all")
	for k in FigureCrowd.KINDS:
		check(FileAccess.file_exists("res://assets/figures/%s.res" % FigureCrowd.file_of(k)), "there is a figure called %s" % FigureCrowd.file_of(k))
	Animals.sit(Animals.parse_all("rat, nobody,opossum"))
	check(Animals.of(0) == Animals.RAT and Animals.of(1) == Animals.RACCOON and Animals.of(2) == Animals.OPOSSUM, "by name as well")
	Animals.sit(PackedInt32Array())
	check(Animals.of(0) == Animals.RACCOON and Animals.of(3) == Animals.OPOSSUM, "and usually they sit in their order")


func test_view_nobody_meets_his_own_gang() -> void:
	_current = "the animals of the opponents"
	for mine in Animals.COUNT:
		check(OpponentArt.HEADS.has(OpponentArt.boss_of(mine)), "%s have a boss" % Animals.NAMES[mine])
		check(tr(Animals.text(mine)) != Animals.text(mine) and tr(Animals.text(mine, "HINT")) != Animals.text(mine, "HINT"), "and a name")
		for level in AiLevels.COUNT:
			var theirs := OpponentArt.animal(level, mine)
			check(theirs != mine, "whoever plays %s meets somebody else" % Animals.NAMES[mine])
			for beaten: bool in [false, true]:
				check(OpponentArt.HEADS.has(OpponentArt.of(level, theirs, beaten)), "he is painted as what he comes as")
	for name: String in OpponentArt.HEADS:
		check(FileAccess.file_exists("res://assets/ui/portrait_%s.png" % name), "there is a portrait called %s" % name)
	check(Lineup.first_foe(Lineup.sides(Lineup.DUEL)) == 1 and Lineup.first_foe(Lineup.sides(Lineup.FOUR)) == 1, "the opponent sits next to one")
	check(Lineup.first_foe(Lineup.read_sides("0,0,1,1")) == 2 and Lineup.first_foe(PackedInt32Array()) == 1, "or behind the partner")


func test_view_a_click_on_a_face_chooses_the_gang() -> void:
	_current = "choice of the own gang"
	var told := []
	var card := GangCard.new(Animals.RACCOON)
	card.chosen.connect(func(which: int) -> void: told.append(which))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = GangCard._spot(Animals.RAT)
	card._gui_input(click)
	check(told == [Animals.RAT] and card.animal == Animals.RAT, "a click on a face takes that one")
	card._gui_input(click)
	check(told.size() == 1, "once is enough")
	click.position = Vector2(GangCard.SIZE.x * 0.5, GangCard.OVER + 60.0)
	card._gui_input(click)
	card._gui_input(click)
	check(told == [Animals.RAT, Animals.OPOSSUM, Animals.RACCOON], "a click on the boss brings the next one, and after the last the first")
	card.free()


func test_view_in_a_room_nobody_takes_the_gang_of_another() -> void:
	_current = "choice of the gang in a room"
	var told := []
	var card := SeatCard.new(0)
	card.animal_wanted.connect(func(which: int) -> void: told.append(which))
	card.level_wanted.connect(func(_seat: int, level: int) -> void: told.append("level %d" % level))
	var click := func(at: Vector2) -> void:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = at
		for down: bool in [true, false]:
			button.pressed = down
			card._gui_input(button)
	var seat := {"person": true, "here": true, "name": [0, 0], "animal": Animals.RACCOON, "level": AiLevels.EASY, "computer": false, "himself": false}
	var boss := Vector2(SeatCard.SIZE.x * 0.5, SeatCard.OVER + 80.0)
	card.show_seat(seat, true, true, true, PackedInt32Array([Animals.CROW]))
	click.call(SeatCard._face_spot(Animals.CROW))
	click.call(SeatCard._face_spot(Animals.RACCOON))
	check(told.is_empty(), "neither what somebody else has nor what one has already")
	click.call(SeatCard._face_spot(Animals.OPOSSUM))
	click.call(boss)
	check(told == [Animals.OPOSSUM, Animals.RAT], "a face stands for its gang, and the boss for the next one that is free")
	told.clear()
	card.show_seat(seat, false, true, true, PackedInt32Array())
	click.call(SeatCard._face_spot(Animals.OPOSSUM))
	click.call(boss)
	check(told.is_empty(), "and nobody chooses for others")
	seat.merge({"person": false, "computer": true, "himself": true, "animal": Animals.RAT}, true)
	card.show_seat(seat, false, false, true, PackedInt32Array())
	click.call(boss)
	check(told == ["level %d" % AiLevels.MEDIUM], "but whoever has the room does for the computer")
	check(Nickname.of_seat(seat) == tr(AiLevels.text(AiLevels.EASY, "NAME")), "the opponent is called by his name")
	seat["himself"] = false
	check(Nickname.of_seat(seat) == tr(Animals.text(Animals.RAT)), "and a gang that is as good as he is by its own")
	card.free()


func test_view_every_building_has_a_name_and_a_sign() -> void:
	_current = "names of the buildings"
	var kinds: Array[int] = [SimDefs.SECTOR_HOME]
	for d in SimDefs.DOCTRINE_COUNT:
		kinds.append(d)
	kinds.append(SimDefs.SECTOR_MARKET)
	kinds.append(SimDefs.SECTOR_CLOSED)
	var signs := load(UiKit.BUILDINGS_PATH) as Texture2D
	check(signs != null and signs.get_width() == signs.get_height() * kinds.size(), "one sign per kind of sector")
	for lang in GameSettings.LANGUAGES:
		var texts := load("res://i18n/strings.%s.translation" % lang) as Translation
		for kind in kinds:
			check(BuildingSigns.NAMES.has(kind), "a name for kind %d" % kind)
			var key: String = BuildingSigns.NAMES.get(kind, "")
			check(not String(texts.get_message(key)).is_empty(), "%s in %s" % [key, lang])


func test_view_every_doctrine_is_told_in_both_languages() -> void:
	var keys: Array[String] = []
	for d in SimDefs.DOCTRINE_COUNT:
		for key: String in [DoctrineLook.NAMES[d], DoctrineLook.ABILITIES[d]]:
			keys.append_array([key, key + "_HINT"])
		keys.append_array([DoctrineLook.BUILDINGS[d], DoctrineLook.BUILDINGS[d] + "_MANY"])
		var kinds := DoctrineLook.kinds(d)
		check(kinds.min() >= 0 and kinds[0] != kinds[1], "two kinds for doctrine %d" % d)
		for other in SimDefs.DOCTRINE_COUNT:
			check((other in DoctrineLook.beats(d)) == SimDefs.beats(d, other), "%d beats %d as in the rules" % [d, other])
			check((other in DoctrineLook.beaten_by(d)) == SimDefs.beats(other, d), "%d loses to %d as in the rules" % [d, other])
	for u in SimDefs.units():
		keys.append_array([String(u.name_key), String(u.name_key) + "_HINT"])
	for lang in GameSettings.LANGUAGES:
		var texts := load("res://i18n/strings.%s.translation" % lang) as Translation
		for key in keys:
			check(not String(texts.get_message(key)).is_empty(), "%s in %s" % [key, lang])


func test_view_buildings_and_abilities_wait_for_a_click() -> void:
	var w := TestMaps.world(TestMaps.duel())
	w.doctrines = [SimDefs.DOCTRINE_TECHNIK, SimDefs.DOCTRINE_FESTUNG]
	for i: int in [1, 3, 4, 5]:
		w.sectors[i].owner = 0
	var g := w.gangs[0]
	w._recompute_supply()
	w.cmd_set_slot(0, 0, SimDefs.DOCTRINE_FESTUNG)
	w.cmd_set_slot(0, 1, SimDefs.DOCTRINE_TECHNIK)
	w.step()
	var scene := MatchScene.new()
	scene.world = w
	scene.local_gang = 0
	scene.units = UnitLayer.new()
	scene.units.setup(w.map, w)
	var input := InputController.new()
	input.scene = scene
	var given: Array[String] = []
	var missed: Array[String] = []
	input.order_given.connect(func(what: StringName, _at: Vector2) -> void: given.append(String(what)))
	input.order_missed.connect(func(why: StringName) -> void: missed.append(String(why)))
	var good := Vector2.INF
	for i in 16:
		var spot := w.sectors[1].flag + Vector2.from_angle(TAU * i / 16.0) * 9.0
		if SimSites.problem(w, g, SimDefs.UNIT_TOASTERTURM, spot) == &"":
			good = spot
	check(good != Vector2.INF, "there is room for a tower")
	input.start_place(SimDefs.UNIT_TOASTERTURM)
	check(input.place(Vector2(90.0, 0.0)), "the click belongs to the building")
	check(str(missed) == str(["site_ground"]) and input.mode == InputController.MODE_PLACE, "not on the land of the others, and it goes on waiting: %s" % [missed])
	input.place(good)
	check(str(given) == str(["site"]) and input.mode == InputController.MODE_NONE, "that is a place: %s, %s" % [given, missed])
	w.step()
	check(g.site_kinds.size() == 1, "it is on the plan")
	# Once more on the same spot takes it back.
	input.start_place(SimDefs.UNIT_TOASTERTURM)
	input.place(good)
	w.step()
	check(given.back() == "site_off" and g.site_kinds.is_empty(), "and off again: %s" % [given])
	input.cancel()
	# With the key held for more, the next one can follow.
	input.start_place(SimDefs.UNIT_TOASTERTURM)
	input.place(good, true)
	check(input.mode == InputController.MODE_PLACE, "more than one in a row")
	input.start_place(SimDefs.UNIT_TOASTERTURM)
	check(input.mode == InputController.MODE_NONE, "the same button again gives it up")
	given.clear()
	input.start_ability(SimDefs.DOCTRINE_TECHNIK)
	check(input.mode == InputController.MODE_ABILITY, "an ability waits as well")
	input.place(good)
	check(str(given) == str(["ability"]) and input.mode == InputController.MODE_NONE, "and goes off once: %s" % [given])
	input.free()
	scene.units.free()
	scene.free()


## Whoever sends troops to a building wants to have it. The flag that brings
## it stands far from the walls, so an order on the building has to lead there.
func test_view_an_order_on_a_building_means_its_flag() -> void:
	_current = "orders on buildings"
	var map := TestMaps.duel()
	var way := Vector3(0.0, -sin(CameraRig.PITCH), -cos(CameraRig.PITCH))
	var rooms: Array[AABB] = []
	for type in map.sector_types:
		rooms.append(MeshKit.model_mesh(BuildingView.MODELS[type]).get_aabb())
	var under := func(spot: Vector3) -> int:
		var first := -1
		var nearest := INF
		for i in map.sector_count():
			var far := BuildingView.sight(map, i, rooms[i], spot - way * 80.0, way)
			if far < nearest:
				nearest = far
				first = i
		return first
	for i in map.sector_count():
		var stands := BuildingView.placement(map, i)
		var flag := map.sector_flags[i]
		var ground := Vector3(flag.x, map.height_at(flag.x, flag.y), flag.y)
		check(Vector2(stands.origin.x, stands.origin.z).distance_to(flag) > SimDefs.CAPTURE_RADIUS + 4.0, "sector %d: the walls are far from the flag" % i)
		for part: float in [0.15, 0.4, 0.7]:
			check(under.call(stands * (rooms[i].get_center() * Vector3(1, 0, 1) + Vector3(0, rooms[i].size.y * part, 0))) == i, "sector %d: the building at %.0f %% of its height" % [i, part * 100.0])
		check(under.call(ground + Vector3(1.8, 5.5, 0.0)) == i, "sector %d: the cloth" % i)
		for around: Vector2 in [Vector2(0, 5), Vector2(-4, 1), Vector2(-3, -4)]:
			check(under.call(ground + Vector3(around.x, 0.0, around.y)) == -1, "sector %d: the ground at %s is ground" % [i, around])
	for i in map.link_gates.size():
		var gap := map.link_gates[i]
		check(under.call(Vector3(gap.x, map.height_at(gap.x, gap.y), gap.y)) == -1, "passage %d is ground" % i)


## The web export leaves the large textures out (export_presets.cfg); the page
## brings a picture for each (tools/web/build.mjs). One without would be
## missing in the browser only.
func test_view_every_large_texture_has_a_picture_for_the_browser() -> void:
	_current = "pictures for the browser"
	var path := ProjectSettings.globalize_path("res://").path_join("../assets/pictures/pictures.json")
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(list is Dictionary, "a readable list of pictures")
	if not list is Dictionary:
		return
	var textures: Array[String] = ["figures/colour"]
	for file in DirAccess.get_files_at("res://assets/ground"):
		if file.ends_with(".res"):
			textures.append("ground/" + file.get_basename())
	for file in DirAccess.get_files_at("res://assets/models"):
		for part: String in ["_color.res", "_normal.res", "_orm.res"]:
			if file.ends_with(part):
				textures.append("models/" + file.get_basename())
	check(textures.size() > 50, "the textures are where they are looked for")
	var pictures: Dictionary = list
	for name in textures:
		check(pictures.has(name), "a picture for %s" % name)
	check(pictures.size() == textures.size(), "no picture without a texture")


func test_view_the_licences_of_others_are_passed_on() -> void:
	var text := Notices.text()
	check(text.begins_with("SCRAP RIOT 0."), "which version this is, for whoever reports a mistake: %s" % text.get_slice("\n", 0))
	check(text.contains("Godot Engine contributors"), "the engine's licence")
	check(text.contains("The Fredoka Project Authors") and text.contains("SIL OPEN FONT LICENSE"), "the typeface's licence")
	for name: String in Engine.get_license_info():
		check(text.contains("\n%s\n" % name), "the text of %s" % name)


func test_view_the_speed_test_reads_chips_and_picks_a_level() -> void:
	check(SpeedTest.chip_name("ANGLE (AMD, AMD Radeon(TM) Graphics (0x000013C0) Direct3D11 vs_5_0 ps_5_0, D3D11)") == "AMD Radeon(TM) Graphics", "Edge and Chrome on Windows")
	check(SpeedTest.chip_name("ANGLE (Intel, Intel(R) UHD Graphics Direct3D11 vs_5_0 ps_5_0), or similar") == "Intel(R) UHD Graphics", "Firefox on Windows")
	check(SpeedTest.chip_name("Apple M1") == "Apple M1", "a plain name")
	check(SpeedTest.chip_name("") == "?", "a browser that does not tell")
	check(SpeedTest.pick([60.0, 60.0, 60.0]) == Quality.HIGH, "fast enough at the highest level")
	check(SpeedTest.pick([31.0, 46.0, 60.0]) == Quality.MEDIUM, "the first level that is fast enough")
	check(SpeedTest.pick([12.0, 18.0, 25.0]) == Quality.LOW, "the lightest if none is")


func test_view_a_clip_is_read_between_two_frames() -> void:
	var round_and_round := Vector3(10, 4, 1)
	check(UnitLayer.between(round_and_round, 0.0, 10.0) == Vector3(10, 11, 0), "it starts at its first frame")
	check(UnitLayer.between(round_and_round, 0.35, 10.0).is_equal_approx(Vector3(13, 10, 0.5)), "the last frame leads to the first")
	check(UnitLayer.between(round_and_round, 0.525, 10.0).is_equal_approx(Vector3(11, 12, 0.25)), "it goes round")
	var once := Vector3(20, 3, 0)
	check(UnitLayer.between(once, 0.15, 10.0).is_equal_approx(Vector3(21, 22, 0.5)), "a clip that plays once")
	check(UnitLayer.between(once, 9.0, 10.0) == Vector3(22, 22, 0), "stays at its last frame")


func test_view_figures_move_softly_from_clip_to_clip() -> void:
	var data := FigureData.new()
	data.fps = 10.0
	data.clips = {&"idle": Vector3(0, 8, 1), &"run": Vector3(8, 6, 1), &"shoot": Vector3(14, 5, 0)}
	var layer := UnitLayer.new()
	layer.crowd = FigureCrowd.new()
	layer.crowd.figures.append(data)
	var f := UnitLayer.Fig.new()
	f.phase = 0.13
	layer.now = 5.0
	layer.play(f, &"idle")
	# Where between the rows of the images it is, as one number.
	var place := func() -> float:
		var rows := layer.rows(f)
		return lerpf(rows.x, rows.y, rows.z)
	check(is_equal_approx(place.call(), 1.0), "a new figure is in its clip at once")
	layer.now = 5.08
	check(is_equal_approx(place.call(), 1.8), "it goes on in it")
	for clip: StringName in [&"run", &"shoot"]:
		var had := f.shown
		var start := layer.now
		layer.play(f, clip, 0.21)
		check(is_equal_approx(place.call(), had), "%s begins with the pose it had" % clip)
		layer.now = start + 0.1
		var half := layer.rows(f)
		check(half.x == had and is_equal_approx(half.z, 0.5), "%s is on its way" % clip)
		layer.now = start + 0.2 + 0.0001
		var there: float = place.call()
		check(absf(there - half.y) < 0.01, "%s goes on from where it arrives" % clip)
		layer.now += 0.03
		check(is_equal_approx(place.call(), there + 0.3), "%s plays from there" % clip)
	layer.crowd.free()
	layer.free()
