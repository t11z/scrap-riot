extends SceneTree
## Plays the tutorial and does nothing but what the pointer shows: shows that
## nobody can get stuck who follows it. Prints when each step is done.
##
##   godot --path game --fixed-fps 60 --script res://tools/pupil.gd -- --tutorial
##
## With PICTURES=DIR in the environment and without --headless it saves a
## picture of every step. With --lost the view jumps to a far corner in every
## step, and he has to find the way back.

const SIZE := Vector2i(1920, 1080)
const GIVE_UP := 420.0

var _sub: SubViewport
var _main: Node
var _clock := 0.0
var _next := 1.0
var _step := -1
var _last := Vector2.ZERO
var _later: Array[Dictionary] = []
## Seconds he stays to look at the end.
var _stays := 4.8
var _lost := OS.get_cmdline_user_args().has("--lost")


func _initialize() -> void:
	_sub = SubViewport.new()
	_sub.size = SIZE
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sub.gui_embed_subwindows = true
	_sub.own_world_3d = true
	_sub.size_2d_override = Vector2i(1600, 900)
	_sub.size_2d_override_stretch = true
	root.disable_3d = true
	root.add_child(_sub)
	_main = (load("res://client/main.tscn") as PackedScene).instantiate()
	_sub.add_child(_main)


func _process(delta: float) -> bool:
	_clock += delta
	while not _later.is_empty() and float(_later[0]["at"]) <= _clock:
		(_later.pop_front()["what"] as Callable).call()
	var scene: MatchScene = _main.get("match_scene")
	if scene == null or scene.lesson == null:
		return _clock > GIVE_UP
	if scene.lesson.step != _step and _next < INF:
		_step = scene.lesson.step
		print("%5.1f s  %s" % [_clock, Lesson.NAMES[_step] if _step < Lesson.NAMES.size() else "done"])
		_picture_in(1.6, Lesson.NAMES[_step].to_lower() if _step < Lesson.NAMES.size() else "done")
		if _lost:
			var away := scene.map.play_half * Vector2(1.0 if _step % 2 == 0 else -1.0, 1.0 if _step % 4 < 2 else -1.0)
			_in(0.4, func() -> void: scene.cam.jump_to(away))
	if scene.world.phase == SimWorld.PHASE_ENDED and _next < INF:
		print("%5.1f s  over: gang %d has won, reason %d" % [_clock, scene.world.winner, scene.world.end_reason])
		_picture_in(4.6, "end")
		_in(_stays, func() -> void: quit())
		_next = INF
	if _clock > GIVE_UP:
		print("stuck at ", Lesson.NAMES[_step])
		return true
	if _clock >= _next:
		_next = _clock + 0.9
		_obey()
	return false


func _obey() -> void:
	var pointer: Pointer = null
	for node in _main.find_children("*", "Control", true, false):
		if node is Pointer:
			pointer = node
	if pointer == null or not pointer.visible:
		return
	var stretch := float(SIZE.x) / 1600.0
	if pointer.what != Pointer.EDGE and not Rect2(Vector2.ZERO, SIZE).grow(-20.0).has_point(_last):
		_point(Vector2(SIZE) * 0.5)
	match pointer.what:
		Pointer.BAND:
			_drag(pointer.box.position * stretch, pointer.box.end * stretch)
		Pointer.SPOT:
			if pointer.button != &"":
				var on_display := pointer.at.y > 640.0
				_click((pointer.at + Vector2(0, 34 if on_display else 4)) * stretch, MOUSE_BUTTON_RIGHT if pointer.button == Pointer.RIGHT else MOUSE_BUTTON_LEFT)
		Pointer.EDGE:
			# As far as the mouse can go that way.
			var from := Vector2(SIZE) * 0.5
			var part := minf(from.x / maxf(absf(pointer.way.x), 0.001), from.y / maxf(absf(pointer.way.y), 0.001))
			_point((from + pointer.way * part).clamp(Vector2.ONE, Vector2(SIZE) - Vector2.ONE * 2.0))
			# The view runs: he keeps an eye on it.
			_next = _clock + 0.2


func _picture_in(seconds: float, name: String) -> void:
	var dir := OS.get_environment("PICTURES")
	if dir != "" and DisplayServer.get_name() != "headless":
		_in(seconds, func() -> void: _sub.get_texture().get_image().save_png(dir.path_join("pupil_%s.png" % name)))


func _in(seconds: float, what: Callable) -> void:
	_later.append({"at": _clock + seconds, "what": what})
	_later.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])


func _click(at: Vector2, which: MouseButton) -> void:
	_point(at)
	_in(0.05, func() -> void: _button(at, which, true))
	_in(0.12, func() -> void: _button(at, which, false))


func _drag(from: Vector2, to: Vector2) -> void:
	_point(from)
	_in(0.05, func() -> void: _button(from, MOUSE_BUTTON_LEFT, true))
	for i in range(1, 11):
		_in(0.05 + 0.03 * i, func() -> void: _point(from.lerp(to, i / 10.0)))
	_in(0.4, func() -> void: _button(to, MOUSE_BUTTON_LEFT, false))


func _point(at: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	m.relative = at - _last
	_last = at
	_sub.push_input(m)


func _button(at: Vector2, which: MouseButton, down: bool) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = which
	b.pressed = down
	b.factor = 1.0
	b.position = at
	b.global_position = at
	_sub.push_input(b)
