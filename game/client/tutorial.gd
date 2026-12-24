class_name Tutorial
extends Node
## Shows a Lesson: the coach says what comes next, and a pointer shows where.

signal skipped

## The cloth of a flag, seen from its foot: a click there means the flag.
const CLOTH := Vector3(1.7, 6.4, 0.0)
## The view follows the first troops to the press, so many times a second
## closer.
const GLIDE := 1.6
## Seconds without getting anywhere until she calls again. After every call
## she waits twice as long: whoever has left the room is not called for ever.
const PATIENCE := 24.0
## Time counts so much less while troops are on their way: nothing can be done
## then but wait.
const ON_THE_WAY := 0.3

var lesson: Lesson
## Speaks what the coach says.
var voice: CoachVoice = null
var _scene: MatchScene
var _hud: Hud
var _coach: Coach
var _pointer: Pointer
var _waited := 0.0
var _patience := PATIENCE
## What the pointer says at the edge of the screen has been spoken.
var _edge_told := false
## Where the view was put last, or INF when it is left alone.
var _glided := Vector2.INF


func setup(scene: MatchScene, hud: Hud) -> void:
	_scene = scene
	_hud = hud
	lesson = scene.lesson
	_coach = Coach.new(Lesson.NAMES.size())
	_coach.voice = voice
	_coach.skip_pressed.connect(func() -> void: skipped.emit())
	_pointer = Pointer.new()
	_pointer.color = Palette.gang(lesson.gang)
	hud.add_tutorial(_coach, _pointer)
	lesson.passed.connect(func(step: int) -> void: _coach.cheer(step + 1))
	lesson.began.connect(_on_began)
	# Troops and press in one picture.
	var home := scene.world.sectors[scene.world.gangs[lesson.gang].home_sector].flag
	scene.cam.set_zoom(74.0)
	scene.cam.jump_to(home.lerp(scene.world.sectors[lesson.press].flag, 0.46) + Vector2(0.0, 5.0))
	_on_began(lesson.step)


func _exit_tree() -> void:
	if voice != null:
		voice.hush()


func _on_began(step: int) -> void:
	_waited = 0.0
	_patience = PATIENCE
	_hud.make_room()
	_edge_told = false
	_coach.say("TUTOR_" + Lesson.NAMES[step], "TUTOR_" + Lesson.NAMES[step + 1] if step < Lesson.STORM else "TUTOR_END")
	if step == Lesson.HOLD:
		_glided = _scene.cam.focus
	if step == Lesson.GUARD:
		_hud.opponent_says("HELLO")


func _process(delta: float) -> void:
	if _scene.world.phase == SimWorld.PHASE_ENDED:
		if _coach.visible and voice != null:
			voice.hush()
		_pointer.off()
		_coach.visible = false
		return
	lesson.look(_scene.input.selected.size(), delta)
	_glide(delta)
	if lesson.resting():
		_waited = 0.0
		_pointer.off()
		return
	var asked := true
	match lesson.step:
		Lesson.PICK:
			_at_troops()
		Lesson.GO, Lesson.HOLD, Lesson.GUARD:
			asked = _lead(lesson.press)
		Lesson.SLOT:
			_pointer.on_display(_hud.slot_spot(lesson.free_slot()), Pointer.LEFT)
		Lesson.BUILD:
			_pointer.on_display(_hud.troop_spot(lesson.new_kind()), Pointer.LEFT)
		Lesson.MARKET:
			asked = _lead(lesson.market)
		Lesson.CUT:
			var at := _hud.map_spot(_scene.world.sectors[lesson.branch].flag)
			_pointer.on_display(Rect2(at - Vector2(10, 11), Vector2(20, 22)), &"", 0.62)
		Lesson.THEIRS:
			asked = _lead(lesson.their_press)
		Lesson.STORM:
			asked = _lead(lesson.their_home)
	if _pointer.what == Pointer.EDGE and not _edge_told:
		_edge_told = _coach.add("TUTOR_EDGE")
	_waited += delta * (1.0 if asked else ON_THE_WAY)
	if _waited > _patience:
		_waited = 0.0
		_patience *= 2.0
		_coach.nudge()


## Nobody has to know yet how the view is moved. Whoever does moves it
## himself.
func _glide(delta: float) -> void:
	if _glided == Vector2.INF:
		return
	var goal := _scene.world.sectors[lesson.press].flag
	if _scene.cam.focus.distance_to(_glided) > 0.05 or _glided.distance_to(goal) < 0.4:
		_glided = Vector2.INF
		return
	_scene.cam.jump_to(_glided.lerp(goal, 1.0 - exp(-GLIDE * delta)))
	_glided = _scene.cam.focus


## To a flag: first somebody has to be picked, then goes the click, and then
## there is only the way. Returns whether there is something to do.
func _lead(sector: int) -> bool:
	if lesson.under_way(sector):
		_show(sector, &"")
		return false
	if not _scene.input.selected.is_empty():
		_show(sector, Pointer.RIGHT)
	elif lesson.step == Lesson.GO:
		_at_troops()
	else:
		_pointer.on_display(_hud.all_spot(), Pointer.LEFT)
	return true


func _show(sector: int, button: StringName) -> void:
	var flag := _scene.world.sectors[sector].flag
	var camera := _scene.cam.camera
	var top := Vector3(flag.x, _scene.map.height_at(flag.x, flag.y), flag.y) + CLOTH
	var way := flag - _scene.cam.focus
	_pointer.in_yard(camera.unproject_position(top), way if way.length_squared() > 0.01 else Vector2.DOWN, not camera.is_position_behind(top), button)


## The own troops on the screen, with some room around them.
## A box to be pulled around the own troops, or the way back to them for whoever
## has moved the view away.
func _at_troops() -> void:
	var camera := _scene.cam.camera
	var box := Rect2()
	var middle := Vector3.ZERO
	var found := 0
	for b in _scene.world.bodies:
		if b.gang != lesson.gang or b.def.structure:
			continue
		var stand := _scene.units.view_position(b.id) + Vector3(0, 0.8, 0)
		var at := camera.unproject_position(stand)
		box = box.expand(at) if found > 0 else Rect2(at, Vector2.ZERO)
		middle += stand
		found += 1
	if found == 0:
		_pointer.off()
		return
	middle /= found
	box = box.grow_individual(64.0, 62.0, 64.0, 54.0)
	if _pointer.can_pull(box) and not camera.is_position_behind(middle):
		_pointer.around(box)
		return
	var way := Vector2(middle.x, middle.z) - _scene.cam.focus
	_pointer.in_yard(camera.unproject_position(middle), way if way.length_squared() > 0.01 else Vector2.DOWN, false, &"")
