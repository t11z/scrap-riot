class_name InputController
extends Node
## Mouse and keys of a match: picking troops and giving them orders.
##
##   left click / drag     select (shift adds, double click takes all of a kind)
##   right click           move, or attack the enemy under the pointer; on a
##                         building or its sign: to the flag that brings it
##   Q, then click         attack-move: fight whatever is met on the way
##   X                     stop
##   R, then click         rally point for new troops (R twice clears it)
##   G, then click         point at a place for the others (or alt + click)
##   E                     select every troop
##   Del                   take down the picked building
##   ctrl + 1..9, 1..9     store and recall a group
##   space                 jump to the last alarm, or home

signal selection_changed(ids: PackedInt32Array)
signal order_given(kind: StringName, at: Vector2)
## A click or a key that nothing can come of. &"nobody": no troop is picked;
## &"none": there is none to pick; &"button": somebody who has not given an
## order yet tries to send the picked troops with the left button. For a
## building that cannot stand there it is the problem (see SimSites.problem)
## with "site_" in front.
signal order_missed(why: StringName)
signal mode_changed(mode: int)
signal jump_requested
signal pause_requested

const MODE_NONE := 0
const MODE_ATTACK_MOVE := 1
const MODE_RALLY := 2
const MODE_PING := 3
## A building wants a place, or an ability does; `what` says which.
const MODE_PLACE := 4
const MODE_ABILITY := 5
const DRAG_PIXELS := 8.0
const DOUBLE_CLICK := 0.32
const LOOK_EVERY := 0.1

const MOVE_COLOR := Color(0.55, 1.0, 0.45)
const ATTACK_COLOR := Color(1.0, 0.35, 0.25)
const ATTACK_MOVE_COLOR := Color(1.0, 0.7, 0.2)
const RALLY_COLOR := Color(1.0, 0.95, 0.6)
const SITE_COLOR := Color(0.6, 1.0, 0.7)
const PICK_COLOR := Color.WHITE


## The rubber band of a box selection.
class Band:
	extends Control
	var rect := Rect2()
	var color := Color.WHITE

	func _draw() -> void:
		if rect.size.x < 1.0 and rect.size.y < 1.0:
			return
		draw_rect(rect, Color(color.r, color.g, color.b, 0.14), true)
		draw_rect(rect, Color(1, 1, 1, 0.9), false, 2.0)
		draw_rect(rect.grow(-2.0), Color(color.r, color.g, color.b, 0.9), false, 2.0)


var scene: MatchScene
var selected := PackedInt32Array()
var mode: int = MODE_NONE
## The kind of building or the doctrine that waits for a place, or -1.
var what: int = -1
var enabled: bool = true:
	set(v):
		enabled = v
		if not v:
			_drop_band()

var _pressed := false
var _dragging := false
var _press_at := Vector2.ZERO
## The same place on the ground: the box stays where it was begun while the
## view moves on below the mouse.
var _press_ground := Vector3.ZERO
var _mouse_at := Vector2.ZERO
var _band: Band
var _groups: Dictionary = {}
var _last_click_time := -10.0
var _last_click_kind := -1
var _last_group := -1
var _last_group_time := -10.0
var _time := 0.0
## Seconds until the next look at what is under the mouse, once it has moved.
var _look_in := INF
## Tells which sector's sign lies at a place on the screen, or -1. The signs
## belong to the display, which fills this in.
var sign_at := Callable()
## The sector an order would go to if it were given where the mouse is, or -1
## for a place on the ground.
var over: int = -1
## An order has been given in this match: this person knows how it is done.
var _knows := false


func setup(p_scene: MatchScene) -> void:
	scene = p_scene
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	_band = Band.new()
	_band.set_anchors_preset(Control.PRESET_FULL_RECT)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.color = Palette.gang(scene.local_gang)
	layer.add_child(_band)


func _process(delta: float) -> void:
	_time += delta
	# Troops that are gone leave the selection.
	var alive := PackedInt32Array()
	for id in selected:
		if scene.world.body(id) != null:
			alive.append(id)
	if alive.size() != selected.size():
		_set_selection(alive)
	if _dragging:
		_press_at = scene.cam.camera.unproject_position(_press_ground)
		# The panels keep the mouse to themselves; the box goes on below them.
		_mouse_at = get_viewport().get_mouse_position()
		_draw_band()
	_look_in -= delta
	if _look_in <= 0.0 and not _pressed:
		_look_in = LOOK_EVERY
		_look()


## Marks the troop under the mouse. That can be another one while the mouse
## stands still: troops walk, and the view moves.
func _look() -> void:
	over = -1
	if not enabled or scene.local_gang < 0 or scene.out:
		return
	var id := 0
	if get_viewport().gui_get_hovered_control() == null:
		var at := get_viewport().get_mouse_position()
		id = scene.units.pick(scene.cam.ground_at(at), _reach())
		if id == 0 and mode != MODE_PLACE and (mode in [MODE_RALLY, MODE_ABILITY] or not selected.is_empty()):
			over = _sector_at(at)
	scene.units.set_hovered(id)


func _draw_band() -> void:
	_band.rect = Rect2(_press_at, _mouse_at - _press_at).abs()
	_band.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or scene.local_gang < 0:
		return
	if scene.out:
		_point_only(event)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.alt_pressed:
				ping(scene.cam.ground_at(mb.position))
			elif mb.pressed:
				_pressed = true
				_dragging = false
				_press_at = mb.position
				_mouse_at = mb.position
				var ground := scene.cam.ground_at(mb.position)
				_press_ground = Vector3(ground.x, scene.map.height_at(ground.x, ground.y), ground.y)
			elif _pressed:
				_pressed = false
				if _dragging:
					_finish_band(mb.position, mb.shift_pressed)
				else:
					_click(mb.position, mb.shift_pressed)
				_drop_band()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if mode != MODE_NONE:
				cancel()
			else:
				_order_at(mb.position, mb.ctrl_pressed)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_mouse_at = mm.position
		if _pressed and mode == MODE_NONE:
			if not _dragging and mm.position.distance_to(_press_at) > DRAG_PIXELS:
				_dragging = true
			if _dragging:
				_draw_band()
		else:
			_look_in = 0.0
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			_key(key)


## All that is left to somebody whose gang is out: a partner who is still in
## the match may be shown a place, and the menu opens.
func _point_only(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and (mb.alt_pressed or mode == MODE_PING):
			cancel()
			ping(scene.cam.ground_at(mb.position))
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			cancel()
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode in [KEY_G, KEY_ESCAPE]:
			_key(key)


## The own gang is out: whatever waited for a click is off.
func stand_down() -> void:
	cancel()
	_drop_band()
	_set_selection(PackedInt32Array())
	scene.units.set_hovered(0)


## Gives up a box that is being drawn. Nobody would hear of its end during
## a pause or in another window.
func _drop_band() -> void:
	_pressed = false
	_dragging = false
	if _band != null:
		_band.rect = Rect2()
		_band.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_drop_band()


## The mouse is free to look around: it draws no box and gives no order.
## The mouse is on the yard, not on a part of the display.
func on_the_yard() -> bool:
	return enabled and not _dragging and get_viewport().gui_get_hovered_control() == null


## The planned building at a place on the ground, or -1.
func planned_at(ground: Vector2) -> int:
	var g := scene.world.gangs[scene.local_gang]
	for i in g.site_places.size():
		if g.site_places[i].distance_to(ground) < (SimDefs.SITE_FROM_GATE if SimDefs.unit(g.site_kinds[i]).wall else 2.0):
			return i
	return -1


func may_point() -> bool:
	return enabled and not _dragging and mode == MODE_NONE


func _key(key: InputEventKey) -> void:
	match key.keycode:
		KEY_Q:
			if mode == MODE_ATTACK_MOVE:
				_set_mode(MODE_NONE)
			elif selected.is_empty():
				_miss()
			else:
				_set_mode(MODE_ATTACK_MOVE)
		KEY_R:
			if mode == MODE_RALLY:
				scene.order_rally(Vector2.ZERO, false)
				order_given.emit(&"rally_off", Vector2.ZERO)
				_set_mode(MODE_NONE)
			else:
				_set_mode(MODE_RALLY)
		KEY_G:
			start_ping()
		KEY_X:
			stop()
		KEY_E:
			select_all()
		KEY_DELETE, KEY_BACKSPACE:
			scrap()
		KEY_SPACE:
			jump_requested.emit()
		KEY_ESCAPE:
			if mode != MODE_NONE:
				_set_mode(MODE_NONE)
			else:
				pause_requested.emit()
		_:
			if key.keycode >= KEY_1 and key.keycode <= KEY_9:
				var n := int(key.keycode - KEY_1)
				if key.ctrl_pressed or key.meta_pressed:
					_groups[n] = selected.duplicate()
				elif _groups.has(n):
					var ids: PackedInt32Array = _groups[n]
					_set_selection(ids)
					if _last_group == n and _time - _last_group_time < 0.4:
						_jump_to_selection()
					_last_group = n
					_last_group_time = _time


# --- What the buttons of the HUD call too -------------------------------------------

func start_attack_move() -> void:
	if not selected.is_empty():
		_set_mode(MODE_ATTACK_MOVE)


func start_rally() -> void:
	_set_mode(MODE_RALLY)


## Looks for a place for a building of this kind.
func start_place(kind: int) -> void:
	_wait_for(MODE_PLACE, kind)


## Looks for a place for the ability of a doctrine.
func start_ability(doctrine: int) -> void:
	_wait_for(MODE_ABILITY, doctrine)


## The same once more gives it up.
func _wait_for(m: int, p_what: int) -> void:
	if mode == m and what == p_what:
		cancel()
		return
	# Whoever listens is told again, also if only `what` is another one.
	mode = MODE_NONE
	what = p_what
	_set_mode(m)


## Gives up the order that waits for a place.
func cancel() -> void:
	_set_mode(MODE_NONE)


## Takes down the picked buildings.
func scrap() -> void:
	var ids := PackedInt32Array()
	for id in selected:
		var b := scene.world.body(id)
		if b != null and b.def.structure:
			ids.append(id)
	if not ids.is_empty():
		scene.order_scrap(ids)
		order_given.emit(&"scrap", Vector2.ZERO)


func start_ping() -> void:
	_set_mode(MODE_PING if mode != MODE_PING else MODE_NONE)


func stop() -> void:
	if _troops_picked().is_empty():
		_miss()
		return
	scene.order_stop(selected)
	order_given.emit(&"stop", Vector2.ZERO)


func select_all() -> void:
	var ids := _own()
	if ids.is_empty():
		_miss()
	_set_selection(ids)


## All troops of one's own. Buildings go nowhere: they are only picked by a
## click on them.
func _own() -> PackedInt32Array:
	var ids := PackedInt32Array()
	for v in scene.units.body_views():
		if v.gang == scene.local_gang and not v.body.def.structure:
			ids.append(v.id)
	return ids


func _troops_picked() -> PackedInt32Array:
	var ids := PackedInt32Array()
	for id in selected:
		var b := scene.world.body(id)
		if b != null and not b.def.structure:
			ids.append(id)
	return ids


## Says that a click did nothing. If it is for want of picked troops, those
## that could be picked hop and wave.
func _miss(why: StringName = &"nobody") -> void:
	if why == &"nobody":
		var own := _own()
		if own.is_empty():
			why = &"none"
		for id in own:
			var v := scene.units.view(id)
			scene.units.ring(v.pos, PICK_COLOR, v.radius * 1.8, 0.6)
		scene.units.acknowledge(own)
	order_missed.emit(why)


# --- Selecting ------------------------------------------------------------------------

func _reach() -> float:
	return 0.8 + scene.cam.zoom * 0.012


## Gives the order that waits for a click on the ground (see `mode`), here
## or on the small map. False if none does. A building that cannot stand
## there goes on waiting for a better place, and so does the next one of its
## kind with `more`.
func place(ground: Vector2, more: bool = false) -> bool:
	if mode == MODE_PLACE:
		_build_at(ground, more)
		return true
	var waiting := mode
	var doctrine := what
	_set_mode(MODE_NONE)
	match waiting:
		MODE_ABILITY:
			scene.order_ability(doctrine, ground)
			order_given.emit(&"ability", ground)
		MODE_ATTACK_MOVE:
			go(ground, true)
		MODE_RALLY:
			scene.order_rally(ground, true)
			scene.units.ring(ground, RALLY_COLOR, 3.0, 0.6)
			order_given.emit(&"rally", ground)
		MODE_PING:
			ping(ground)
		_:
			return false
	return true


func _build_at(ground: Vector2, more: bool) -> void:
	var g := scene.world.gangs[scene.local_gang]
	# A click on a building that is only planned takes it off the plan.
	var old := planned_at(ground)
	if old >= 0:
		var place := g.site_places[old]
		scene.order_site_off(place)
		order_given.emit(&"site_off", place)
		return
	var why := SimSites.problem(scene.world, g, what, ground)
	if why != &"":
		order_missed.emit(StringName("site_" + why))
		return
	var at := scene.world.place_for(scene.local_gang, what, ground)
	scene.order_site(what, at)
	scene.units.ring(at, SITE_COLOR, 3.6, 0.5)
	if not more:
		_set_mode(MODE_NONE)
	order_given.emit(&"site", at)


## Where an order goes that is given at a place on the screen. Whoever points
## at a building wants to have it, and that takes standing at its flag: from
## the walls it is out of reach.
func _aim(at: Vector2) -> Vector2:
	var sector := _sector_at(at)
	return scene.cam.ground_at(at) if sector < 0 else scene.world.sectors[sector].flag


## The sector whose sign, building or flag is seen at a place on the screen,
## or -1.
func _sector_at(at: Vector2) -> int:
	var sector := int(sign_at.call(at)) if sign_at.is_valid() else -1
	if sector >= 0:
		return sector
	var camera := scene.cam.camera
	return scene.buildings.in_sight(camera.project_ray_origin(at), camera.project_ray_normal(at))


## Sends the picked troops to a place.
func go(ground: Vector2, attack_move: bool) -> void:
	if _troops_picked().is_empty():
		_miss()
		return
	_knows = true
	scene.order_move(selected, ground, attack_move)
	scene.units.ring(ground, ATTACK_MOVE_COLOR if attack_move else MOVE_COLOR, 2.6 if attack_move else 2.4)
	scene.units.acknowledge(selected)
	order_given.emit(&"attack_move" if attack_move else &"move", ground)


## Points at a place. What everybody then sees and hears comes back from the
## rules as an event, the same for all.
func ping(ground: Vector2) -> void:
	scene.order_ping(ground)


func _click(at: Vector2, add: bool) -> void:
	var ground := scene.cam.ground_at(at)
	if mode != MODE_NONE and place(target_at(at), add):
		return
	var id := scene.units.pick(ground, _reach(), scene.local_gang)
	if id == 0:
		if add:
			return
		if _knows:
			_set_selection(PackedInt32Array())
		elif selected.is_empty():
			_miss()
		else:
			# They stay picked: the next click can be the right one.
			_miss(&"button")
		return
	var v := scene.units.view(id)
	if v != null and not v.body.def.structure and _last_click_kind == v.kind and _time - _last_click_time < DOUBLE_CLICK:
		# Second click on the same kind: all of that kind on the screen.
		var ids := selected.duplicate() if add else PackedInt32Array()
		var screen := get_viewport().get_visible_rect()
		for other in scene.units.body_views():
			if other.gang == scene.local_gang and other.kind == v.kind and not ids.has(other.id):
				if screen.has_point(_on_screen(other.id)):
					ids.append(other.id)
		_set_selection(ids)
		_last_click_kind = -1
		return
	_last_click_time = _time
	_last_click_kind = v.kind if v != null else -1
	if add:
		var ids := selected.duplicate()
		var at_i := ids.find(id)
		if at_i >= 0:
			ids.remove_at(at_i)
		else:
			ids.append(id)
		_set_selection(ids)
	else:
		_set_selection(PackedInt32Array([id]))


func _finish_band(to: Vector2, add: bool) -> void:
	var rect := Rect2(_press_at, to - _press_at).abs().grow(6.0)
	var ids := selected.duplicate() if add else PackedInt32Array()
	for v in scene.units.body_views():
		if v.gang != scene.local_gang or v.body.def.structure or ids.has(v.id):
			continue
		if rect.has_point(_on_screen(v.id)):
			ids.append(v.id)
	_set_selection(ids)


## The place on the ground that is meant by a place on the screen, for the
## order that waits for one. A building in the yard stands for its flag,
## except where the exact spot matters.
func target_at(at: Vector2) -> Vector2:
	var exact := mode in [MODE_PING, MODE_PLACE] or mode == MODE_ABILITY and what == SimDefs.DOCTRINE_TECHNIK
	return scene.cam.ground_at(at) if exact else _aim(at)


func _on_screen(id: int) -> Vector2:
	return scene.cam.camera.unproject_position(scene.units.view_position(id) + Vector3(0, 0.8, 0))


func _set_selection(ids: PackedInt32Array) -> void:
	selected = ids
	scene.units.set_selected(selected)
	selection_changed.emit(selected)
	if selected.is_empty() and mode == MODE_ATTACK_MOVE:
		_set_mode(MODE_NONE)


func _jump_to_selection() -> void:
	if selected.is_empty():
		return
	var sum := Vector2.ZERO
	var n := 0
	for id in selected:
		var b := scene.world.body(id)
		if b != null:
			sum += b.pos
			n += 1
	if n > 0:
		scene.cam.jump_to(sum / float(n))


func _set_mode(m: int) -> void:
	if mode == m:
		return
	mode = m
	mode_changed.emit(mode)


# --- Orders -----------------------------------------------------------------------------

func _order_at(at: Vector2, attack_move: bool) -> void:
	if _troops_picked().is_empty():
		_miss()
		return
	var ground := scene.cam.ground_at(at)
	var enemy := scene.units.pick(ground, _reach() + 0.4, -1, scene.local_gang)
	if enemy != 0:
		_knows = true
		scene.order_attack(selected, enemy)
		var ev := scene.units.view(enemy)
		if ev != null:
			scene.units.ring(ev.pos, ATTACK_COLOR, ev.radius * 1.8)
		order_given.emit(&"attack", ground)
		scene.units.acknowledge(selected)
	else:
		go(_aim(at), attack_move)
