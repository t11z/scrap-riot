extends SceneTree
## Plays like a cat that walks over the keyboard: clicks, drags, scrolls and
## types at random through all screens, to find what breaks. Whatever breaks
## prints a script error. The same seed does the same.
##
##   godot --headless --path game --audio-driver Dummy --fixed-fps 30
##         --script res://tools/monkey.gd -- --cat=1 --seconds=300
##         --effects=0 --music=0 [options of the game]
##
## Without --auto it begins at the title. With --stay it never leaves a match
## before its end. With --weigh it tells what is in memory whenever a match
## begins: numbers that only ever grow are a leak. With --effects and --music nothing
## of what it does to the settings is kept. It only runs without a window.

const SIZE := Vector2i(1920, 1080)
## The display is laid out for this size.
const DISPLAY := Vector2i(1600, 900)
const KEYS: Array[Key] = [
	KEY_Q, KEY_X, KEY_R, KEY_G, KEY_E, KEY_1, KEY_2, KEY_3, KEY_9, KEY_SPACE, KEY_TAB, KEY_B, KEY_C, KEY_V,
	KEY_DELETE, KEY_BACKSPACE, KEY_P, KEY_ESCAPE, KEY_F1, KEY_H, KEY_F, KEY_M, KEY_T, KEY_W, KEY_A, KEY_S, KEY_D,
	KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER]

var _rng := RandomNumberGenerator.new()
var _sub: SubViewport
var _main: Node
var _clock := 0.0
var _seconds := 300.0
var _stay := false
var _weigh := false
var _next := 1.0
var _last := Vector2.ZERO
var _later: Array[Dictionary] = []
var _screens := {}
var _matches := 0
var _ends := 0
var _scene: MatchScene = null
var _ended := false
var _did := {}


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		print("only with --headless")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cat="):
			_rng.seed = int(arg.get_slice("=", 1))
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.get_slice("=", 1))
		elif arg == "--stay":
			_stay = true
		elif arg == "--weigh":
			_weigh = true
	_sub = SubViewport.new()
	_sub.size = SIZE
	_sub.gui_embed_subwindows = true
	_sub.own_world_3d = true
	_sub.size_2d_override = DISPLAY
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
	if scene != _scene:
		_scene = scene
		_ended = false
		_matches += 1
		if _weigh:
			print("match %d after %d s: %.1f MB, %d objects, %d resources, %d nodes, %d of them outside of the tree" % [
				_matches, int(_clock), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	if scene != null and is_instance_valid(scene) and scene.world.phase == SimWorld.PHASE_ENDED and not _ended:
		_ended = true
		_ends += 1
	if _clock >= _next:
		_next = _clock + _rng.randf_range(0.08, 0.6)
		_play()
	if _clock >= _seconds:
		var said := PackedStringArray()
		for what: String in _did:
			said.append("%s %d" % [what, _did[what]])
		var at := " (the last one after %d s)" % int(scene.world.time) if scene != null and is_instance_valid(scene) else ""
		print("the cat is tired: %d matches begun, %d ended%s; %s" % [_matches, _ends, at, ", ".join(said)])
		return true
	return false


func _play() -> void:
	if _stay and _scene != null and not _ended and paused:
		_key(KEY_ESCAPE, true, false, false)
		_key(KEY_ESCAPE, false, false, false)
		return
	var roll := _rng.randf()
	if roll < 0.42:
		_press_something()
	elif roll < 0.62:
		_count("click")
		_click(_anywhere(), MOUSE_BUTTON_LEFT if _rng.randf() < 0.5 else MOUSE_BUTTON_RIGHT)
	elif roll < 0.72:
		_count("drag")
		_drag(_anywhere(), _anywhere(), MOUSE_BUTTON_LEFT if _rng.randf() < 0.75 else MOUSE_BUTTON_MIDDLE)
	elif roll < 0.79:
		_count("wheel")
		_wheel(_anywhere())
	else:
		_count("key")
		_type(KEYS[_rng.randi() % KEYS.size()])


func _count(what: String) -> void:
	_did[what] = int(_did.get(what, 0)) + 1


func _anywhere() -> Vector2:
	# Now and then right at the edge.
	var at := Vector2(_rng.randf_range(0.0, SIZE.x - 1.0), _rng.randf_range(0.0, SIZE.y - 1.0))
	if _rng.randf() < 0.05:
		at.x = 0.0 if _rng.randf() < 0.5 else SIZE.x - 1.0
	return at


## Clicks on one of the parts of the display that wait for a click.
func _press_something() -> void:
	var there: Array[Control] = []
	for node in _main.find_children("*", "Control", true, false):
		var c := node as Control
		if c.is_visible_in_tree() and c.mouse_filter == Control.MOUSE_FILTER_STOP and c.size.x > 4.0 and c.size.y > 4.0:
			there.append(c)
	if there.is_empty():
		_count("nothing")
		return
	_count("press")
	var c := there[_rng.randi() % there.size()]
	var room := c.get_global_transform() * Rect2(Vector2.ZERO, c.size)
	var at := room.position + room.size * Vector2(_rng.randf_range(0.05, 0.95), _rng.randf_range(0.05, 0.95))
	at *= float(SIZE.x) / float(DISPLAY.x)
	_click(at.clamp(Vector2.ZERO, Vector2(SIZE) - Vector2.ONE), MOUSE_BUTTON_LEFT if _rng.randf() < 0.9 else MOUSE_BUTTON_RIGHT)


func _in(seconds: float, what: Callable) -> void:
	_later.append({"at": _clock + seconds, "what": what})
	_later.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])


func _click(at: Vector2, which: MouseButton) -> void:
	var twice := _rng.randf() < 0.1
	_point(at)
	for i in 2 if twice else 1:
		_in(0.03 + 0.09 * i, func() -> void: _button(at, which, true, i == 1))
		_in(0.07 + 0.09 * i, func() -> void: _button(at, which, false))


func _drag(from: Vector2, to: Vector2, which: MouseButton) -> void:
	_point(from)
	_in(0.03, func() -> void: _button(from, which, true))
	for i in range(1, 6):
		_in(0.03 + 0.03 * i, func() -> void: _point(from.lerp(to, i / 5.0)))
	# Sometimes something else happens before the button comes up.
	_in(0.2 if _rng.randf() < 0.8 else 1.2, func() -> void: _button(to, which, false))


func _wheel(at: Vector2) -> void:
	_point(at)
	var way := MOUSE_BUTTON_WHEEL_UP if _rng.randf() < 0.5 else MOUSE_BUTTON_WHEEL_DOWN
	for i in _rng.randi_range(1, 8):
		_in(0.03 + 0.03 * i, func() -> void:
			_button(at, way, true)
			_button(at, way, false))


func _type(key: Key) -> void:
	var ctrl := _rng.randf() < 0.12
	var shift := _rng.randf() < 0.12
	_key(key, true, ctrl, shift)
	_in(_rng.randf_range(0.03, 0.4), func() -> void: _key(key, false, ctrl, shift))


func _key(key: Key, down: bool, ctrl: bool, shift: bool) -> void:
	var k := InputEventKey.new()
	k.keycode = key
	k.physical_keycode = key
	k.pressed = down
	k.ctrl_pressed = ctrl
	k.shift_pressed = shift
	_sub.push_input(k)


func _point(at: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	m.relative = at - _last
	_last = at
	_sub.push_input(m)


func _button(at: Vector2, which: MouseButton, down: bool, double: bool = false) -> void:
	var b := InputEventMouseButton.new()
	b.button_index = which
	b.pressed = down
	b.double_click = double
	b.factor = 1.0
	b.position = at
	b.global_position = at
	_sub.push_input(b)
