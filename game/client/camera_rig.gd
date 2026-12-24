class_name CameraRig
extends Node3D
## The camera of a match: looks north and down at a point on the ground,
## pans with the keyboard, the screen edges or the middle mouse button and
## zooms with the wheel.

const PITCH := 0.925  # 53 degrees down from the horizon.
const ZOOM_MIN := 34.0
const ZOOM_MAX := 96.0
const PAN_SPEED := 1.05  # Screens per second, roughly.
## The keys that move the view, and which way.
const PAN_KEYS: Dictionary[Key, Vector2] = {
	KEY_A: Vector2.LEFT, KEY_LEFT: Vector2.LEFT,
	KEY_D: Vector2.RIGHT, KEY_RIGHT: Vector2.RIGHT,
	KEY_W: Vector2.UP, KEY_UP: Vector2.UP,
	KEY_S: Vector2.DOWN, KEY_DOWN: Vector2.DOWN,
}
## What a click of the wheel does to the zoom, in and out.
const CLOSER := 0.88
const FURTHER := 1.14
## What the engine calls a click of the wheel: a line of text is one, and in
## the browser a click makes three of them.
const LINES_IN_BROWSER := 3.0

## Band along the edges of the screen in which the mouse moves the view, in
## units of the screen. A full screen stops the pointer at its edge: there
## the last units are enough, and nobody scrolls by aiming close to it. Out
## of a window the pointer slips easily, so there the band is wide, and the
## closer to the edge the faster.
const EDGE_FULL := 3.0
const EDGE_WINDOW := 30.0
## This close to a corner the view moves aslant.
const EDGE_CORNER := 110.0

var map: SimMapData
var camera: Camera3D
## Point on the ground the camera looks at.
var focus := Vector2.ZERO
var zoom := 56.0
## Pan by touching the edge of the screen with the mouse. Off in check
## runs, where the mouse lies wherever somebody left it.
var edge_pan := false
## Off while nobody steers: the backdrop of the title, or a menu over a
## match that goes on.
var enabled := true:
	set(v):
		enabled = v
		if not v:
			_dragging = false
## The mouse is busy with something that must not move the view as well,
## such as dragging the view on the small map.
var hold := false

var _zoom_goal := 56.0
var _dragging := false
## How fast the view moves right now, as a part of full speed.
var _pan := Vector2.ZERO
## A mouse has moved over the game. Without one, or with a finger, the place
## of the pointer means nothing.
## Somebody moves the view by hand.
signal steered

var _mouse := false
## The pointer has left the window, over this edge.
var _outside := false
var _over_edge := Vector2.ZERO
## Somebody is busy in another window.
var _away := false
## How hard the view shakes, and for how long this has been going on.
var _shake := 0.0
var _shake_time := 0.0


func setup(p_map: SimMapData, start: Vector2) -> void:
	map = p_map
	camera = Camera3D.new()
	camera.fov = 30.0
	camera.near = 2.0
	camera.far = 600.0
	add_child(camera)
	focus = start
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			turn_wheel(mb)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed


## Sees every movement of the mouse, also those over buttons.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse = true
		_outside = false
		if _dragging and enabled:
			var way := (event as InputEventMouseMotion).relative * ground_per_unit_of_screen()
			focus -= Vector2(way.x, way.y / sin(PITCH))
			_clamp_focus()
			steered.emit()
	elif event is InputEventScreenTouch:
		_mouse = false


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_MOUSE_ENTER:
			_outside = false
		NOTIFICATION_WM_MOUSE_EXIT:
			_outside = true
			var screen := get_viewport().get_visible_rect().size
			var push := edge_push(get_viewport().get_mouse_position(), screen, EDGE_CORNER * 2.0)
			_over_edge = push / maxf(maxf(absf(push.x), absf(push.y)), 0.001)
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_away = true
			_let_go()
		NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_IN:
			_away = false


func _process(delta: float) -> void:
	var push := Vector2.ZERO
	if enabled:
		push = (_keys() + _edges()).limit_length(1.0)
		if push != Vector2.ZERO:
			steered.emit()
	# Off and on softly: a hard start makes the ground jump.
	_pan = _pan.lerp(push, 1.0 - exp(-18.0 * delta))
	if push == Vector2.ZERO and _pan.length() < 0.01:
		_pan = Vector2.ZERO
	if _pan != Vector2.ZERO:
		focus += _pan * zoom * PAN_SPEED * delta
		_clamp_focus()
	zoom = lerpf(zoom, _zoom_goal, 1.0 - exp(-12.0 * delta))
	_shake = maxf(0.0, _shake - delta * 1.9)
	_shake_time += delta
	_apply()


## Lets go of everything that is held. Whoever changes to another window with
## a key down lets go of it there, and the browser version never hears of it:
## the view would run on by itself.
func _let_go() -> void:
	_dragging = false
	for key in PAN_KEYS:
		if Input.is_key_pressed(key):
			var up := InputEventKey.new()
			up.keycode = key
			Input.parse_input_event(up)


func _keys() -> Vector2:
	var dir := Vector2.ZERO
	for key in PAN_KEYS:
		if Input.is_key_pressed(key):
			dir += PAN_KEYS[key]
	return dir.sign().normalized()


## What the mouse at an edge of the screen asks for.
func _edges() -> Vector2:
	if not edge_pan or not _mouse or _away or hold or _dragging:
		return Vector2.ZERO
	var full := ScreenMode.is_full()
	if _outside and Input.get_mouse_button_mask() == 0:
		# Out of a window: somebody is on the way to something else. Over
		# the edge of a full screen the pointer can only slip on to a second
		# screen, and whoever pushes there wants the view to go on.
		return _over_edge if full else Vector2.ZERO
	# Buttons close to an edge are for pressing.
	if get_viewport().gui_get_hovered_control() != null:
		return Vector2.ZERO
	return edge_push(get_viewport().get_mouse_position(), get_viewport().get_visible_rect().size,
			EDGE_FULL if full else EDGE_WINDOW)


## Which way and how fast a mouse at `at` pushes the view: each part from
## -1 to 1, zero away from the edges.
static func edge_push(at: Vector2, screen: Vector2, band: float) -> Vector2:
	var last := screen - Vector2.ONE
	var p := at.clamp(Vector2.ZERO, last)
	var gap := Vector2(minf(p.x, last.x - p.x), minf(p.y, last.y - p.y))
	var near := (Vector2.ONE - gap / band).clamp(Vector2.ZERO, Vector2.ONE)
	var wide := (Vector2.ONE - gap / EDGE_CORNER).clamp(Vector2.ZERO, Vector2.ONE)
	var side := Vector2(-1.0 if p.x < last.x * 0.5 else 1.0, -1.0 if p.y < last.y * 0.5 else 1.0)
	return Vector2(maxf(near.x, wide.x * near.y), maxf(near.y, wide.y * near.x)) * side


## Moves the view to a point on the ground at once.
func jump_to(p: Vector2) -> void:
	_pan = Vector2.ZERO
	focus = p
	_clamp_focus()
	_apply()


## Something heavy has happened there: the view shakes for half a second, the
## less the further away it was.
func shake(at: Vector2, strength: float = 1.0) -> void:
	var here := (1.0 - smoothstep(zoom * 0.45, zoom * 1.1, focus.distance_to(at))) * strength
	if here > _shake:
		_shake = here
		_shake_time = 0.0


## The wheel has turned, by a click or by the small part of one that two
## fingers on a touchpad send.
func turn_wheel(mb: InputEventMouseButton) -> void:
	if mb.pressed:
		var step := CLOSER if mb.button_index == MOUSE_BUTTON_WHEEL_UP else FURTHER
		var clicks := clicks_of(mb.factor, OS.has_feature("web"))
		_zoom_goal = clampf(_zoom_goal * pow(step, clicks), ZOOM_MIN, ZOOM_MAX)


## How many clicks of the wheel an event stands for. Systems that do not
## tell give it the factor 0.
static func clicks_of(factor: float, in_browser: bool) -> float:
	if factor <= 0.0:
		return 1.0
	return minf(factor / LINES_IN_BROWSER, 3.0) if in_browser else minf(factor, 1.0)


## `free` lifts the limits, for close looks at models in check runs.
func set_zoom(z: float, free: bool = false) -> void:
	_zoom_goal = z if free else clampf(z, ZOOM_MIN, ZOOM_MAX)
	zoom = _zoom_goal
	_apply()


## Point on the ground under a place on the screen.
func ground_at(screen: Vector2) -> Vector2:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var height := 0.0
	var hit := Vector3.ZERO
	# The ground is nearly flat: a few rounds against a level plane settle.
	for i in 3:
		if absf(dir.y) < 0.0001:
			break
		hit = from + dir * ((height - from.y) / dir.y)
		height = map.height_at(hit.x, hit.z)
	return Vector2(hit.x, hit.z)


## Ground one unit of the screen covers where the camera looks, across its
## line of sight. A unit of the screen is what the mouse moves in.
func ground_per_unit_of_screen() -> float:
	var h := get_viewport().get_visible_rect().size.y
	return _ground_in_sight() / maxf(h, 1.0)


## Pixels of the picture one unit of ground takes where the camera looks,
## across its line of sight. A figure is two units tall.
func pixels_per_ground() -> float:
	return float(get_tree().root.size.y) * YardPicture.part / _ground_in_sight()


## Ground the picture shows from top to bottom, across the line of sight.
func _ground_in_sight() -> float:
	return 2.0 * zoom * tan(deg_to_rad(camera.fov * 0.5))


## Looks straight down on the whole yard from now on, north at the top. The
## picture is as high as the card of the minimap shows of it.
func survey() -> void:
	set_process(false)
	enabled = false
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = (map.play_half.y + MiniMap.RIM) * 2.0
	camera.look_at_from_position(Vector3(0, 200, 0), Vector3.ZERO, Vector3.FORWARD)


func _clamp_focus() -> void:
	if not map.outline.is_empty():
		focus = map.hold_in(focus, 5.0)
		return
	focus.x = clampf(focus.x, -map.play_half.x + 6.0, map.play_half.x - 6.0)
	focus.y = clampf(focus.y, -map.play_half.y + 4.0, map.play_half.y - 4.0)


func _apply() -> void:
	var y := map.height_at(focus.x, focus.y)
	var look := Vector3(focus.x, y, focus.y)
	camera.look_at_from_position(look + Vector3(0.0, sin(PITCH), cos(PITCH)) * zoom, look, Vector3.UP)
	if _shake > 0.0:
		var far := _shake * _shake * zoom * 0.012
		camera.position += camera.basis * Vector3(sin(_shake_time * 71.0), cos(_shake_time * 53.0), 0.0) * far
