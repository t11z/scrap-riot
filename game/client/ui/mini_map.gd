class_name MiniMap
extends Control
## The whole yard on a card in the corner: whose sectors are whose, where
## the troops are, where a flag is being fought for and what the screen
## shows of it all.
##
##   left click, drag    look there; with an order waiting, give it there
##   right click         send the picked troops there
##   alt + click         point at the place
##
## The card is made of parts (see UiKit.layer). The yard with its owners and
## the signs of the buildings are drawn again when one of them changes, the
## troops ten times a second, and the rest only while it moves.

## Width of the picture in units of the screen.
const WIDE := 300.0
const FRAME := 7.0
## So much of the walls around the yard is in the picture.
const RIM := 4.0
const TROOPS_EVERY := 0.1
const BLINK_EVERY := 0.12
const PING_LIFE := 4.0
const NOTE_LIFE := 0.7
## Size of the signs of the buildings. Their names stand over the buildings
## in the yard only: on the card they were too much to read.
const MARK := 13.0

## Pixels of one shape on the sheet of shapes.
const SHAPE := 48

var scene: MatchScene
## The gang shown as "ours", or -1 when only watching.
var gang: int = -1

var _area := Rect2()
var _half := Vector2.ONE
var _picture: Texture2D = null
var _shapes: ImageTexture = null
var _card: StyleBoxFlat
var _rim: StyleBoxFlat
var _land: Node2D
var _marks: Node2D
var _dots: Node2D
var _eye: Node2D
var _signs: Node2D
var _outlines: Array[PackedVector2Array] = []
## What the sectors looked like when they were last drawn.
var _shown := PackedInt32Array()
var _cut := false
var _blink := 0.0
var _time := 0.0
var _troops_in := 0.0
var _eye_shown := Vector4.ZERO
var _grab := false
## Places pointed at: [gang, place on the card, begun].
var _pings: Array[Array] = []
## Orders just given: [place on the card, colour, begun].
var _notes: Array[Array] = []
var _signs_up := false
var _ping_button: UiButton


func setup(p_scene: MatchScene) -> void:
	scene = p_scene
	gang = scene.local_gang
	var map := scene.map
	_half = map.play_half + Vector2(RIM, RIM)
	_area = Rect2(Vector2(FRAME, FRAME), Vector2(WIDE, roundf(WIDE * _half.y / _half.x)))
	custom_minimum_size = _area.size + Vector2(FRAME, FRAME) * 2.0
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var file := "res://maps/%s_small.webp" % map.map_name
	if ResourceLoader.exists(file):
		_picture = load(file)
	_shapes = _draw_shapes()
	_card = UiKit.sticker(UiKit.INK, 16, 4, 6)
	_rim = UiKit.sticker(Color.TRANSPARENT, 16, int(FRAME), 0)
	_rim.draw_center = false
	_rim.border_color = UiKit.INK
	for poly in map.sector_polygons:
		var out := PackedVector2Array()
		for p in poly:
			out.append(_at(p))
		_outlines.append(out)

	# Nothing on the card hangs over its edge.
	var pane := Control.new()
	pane.set_anchors_preset(Control.PRESET_FULL_RECT)
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.clip_contents = true
	add_child(pane)
	_land = UiKit.layer(pane, _draw_land)
	if scene.fog != null:
		_add_dust(pane)
	_eye = UiKit.layer(pane, _draw_eye)
	_marks = UiKit.layer(pane, _draw_marks)
	_dots = UiKit.layer(pane, _draw_dots)
	_signs = UiKit.layer(pane, _draw_signs)
	UiKit.layer(self, func(part: CanvasItem) -> void:
		part.draw_style_box(_rim, Rect2(Vector2.ZERO, size))
		part.draw_style_box(_light_rim(), Rect2(Vector2.ZERO, size).grow(-FRAME + 2.5)))

	if gang >= 0:
		_ping_button = UiButton.new(&"ping", 21.0, "CMD_PING")
		_ping_button.position = Vector2(-_ping_button.size.x * 0.45, -_ping_button.size.y * 0.45)
		_ping_button.pressed.connect(scene.input.start_ping)
		add_child(_ping_button)
		scene.input.mode_changed.connect(func(mode: int) -> void:
			_ping_button.active = mode == InputController.MODE_PING)
		scene.input.order_given.connect(_on_order)
	scene.sim_event.connect(_on_event)


## Darkens what nobody of our side sees.
func _add_dust(pane: Control) -> void:
	var half := scene.map.size * 0.5
	var dust := Sprite2D.new()
	dust.texture = scene.fog.get_texture()
	dust.centered = false
	dust.position = _at(-half)
	dust.scale = (_at(half) - _at(-half)) / Vector2(scene.fog.size)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/map_dust.gdshader")
	dust.material = mat
	pane.add_child(dust)


## A thin line of paper inside the dark frame, as on the other cards.
func _light_rim() -> StyleBoxFlat:
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.set_border_width_all(2)
	line.border_color = UiKit.PAPER
	line.set_corner_radius_all(11)
	line.anti_aliasing = true
	return line


# --- From the yard to the card and back ---------------------------------------------------

func spot_of(p: Vector2) -> Vector2:
	return position + _at(p)


func _at(p: Vector2) -> Vector2:
	return _area.position + (p / _half * 0.5 + Vector2(0.5, 0.5)) * _area.size


func _ground(at: Vector2) -> Vector2:
	var p := ((at - _area.position) / _area.size - Vector2(0.5, 0.5)) * 2.0 * _half
	return scene.map.hold_in(p)


## Where an order goes that is given here: a click on a sign means the flag
## under it, also at the rim of the sign.
func _aim(at: Vector2) -> Vector2:
	for s in scene.world.sectors:
		if _at(s.flag).distance_to(at) <= MARK:
			return s.flag
	return _ground(at)


## The place for the order that waits for one (see InputController.target_at).
func _target(at: Vector2) -> Vector2:
	var input := scene.input
	var exact := input.mode in [InputController.MODE_PING, InputController.MODE_PLACE] \
			or input.mode == InputController.MODE_ABILITY and input.what == SimDefs.DOCTRINE_TECHNIK
	return _ground(at) if exact else _aim(at)


# --- Mouse ----------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var ground := _ground(mb.position)
		var input := scene.input
		var commands := gang >= 0 and input.enabled
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if not mb.pressed:
					_let_go()
				elif commands and mb.alt_pressed:
					input.ping(ground)
				elif not commands or not input.place(_target(mb.position), mb.shift_pressed):
					_grab = true
					scene.cam.hold = true
					scene.cam.steered.emit()
					scene.cam.jump_to(ground)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed and commands:
					if input.mode != InputController.MODE_NONE:
						input.cancel()
					elif not scene.out:
						input.go(_aim(mb.position), mb.ctrl_pressed)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				scene.cam.turn_wheel(mb)
		accept_event()
	elif event is InputEventMouseMotion and _grab:
		scene.cam.jump_to(_ground((event as InputEventMouseMotion).position))
		accept_event()


func _let_go() -> void:
	if _grab:
		_grab = false
		scene.cam.hold = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_let_go()


# --- What happens -----------------------------------------------------------------------------

func _on_event(e: Array) -> void:
	if int(e[0]) == SimWorld.EV_PING:
		_pings.append([int(e[1]), _at(e[2]), _time])


func _on_order(kind: StringName, at: Vector2) -> void:
	var color := Color.TRANSPARENT
	match kind:
		&"move":
			color = InputController.MOVE_COLOR
		&"attack":
			color = InputController.ATTACK_COLOR
		&"attack_move":
			color = InputController.ATTACK_MOVE_COLOR
		&"rally":
			color = InputController.RALLY_COLOR
	if color.a > 0.0:
		_notes.append([_at(at), color, _time])


func _process(delta: float) -> void:
	_time += delta
	_watch_owners(delta)
	_troops_in -= delta
	if _troops_in <= 0.0:
		_troops_in = TROOPS_EVERY
		_dots.queue_redraw()
	var cam := scene.cam
	var screen := get_viewport().get_visible_rect().size
	var eye := Vector4(cam.focus.x, cam.focus.y, cam.zoom, screen.x / screen.y)
	if not eye.is_equal_approx(_eye_shown):
		_eye_shown = eye
		_eye.queue_redraw()
	while not _pings.is_empty() and _time - float(_pings[0][2]) > PING_LIFE:
		_pings.pop_front()
	while not _notes.is_empty() and _time - float(_notes[0][2]) > NOTE_LIFE:
		_notes.pop_front()
	# Drawn once more when the last sign is gone, to wipe it off.
	var up := not _pings.is_empty() or not _notes.is_empty() or _fought_for()
	if up or _signs_up:
		_signs.queue_redraw()
	_signs_up = up


func _fought_for() -> bool:
	for s in scene.world.sectors:
		if s.cap_gang >= 0 and s.cap_progress > 0.0:
			return true
	return false


## Draws the yard again when a sector looks different from last time.
func _watch_owners(delta: float) -> void:
	var now := PackedInt32Array()
	var cut := false
	for s in scene.world.sectors:
		var lost := s.owner >= 0 and not _stands_well(s)
		cut = cut or lost
		now.append(s.owner * 2 + (1 if lost else 0))
	_blink += delta
	if now != _shown or (cut and _blink >= BLINK_EVERY):
		if now != _shown:
			_marks.queue_redraw()
		_shown = now
		_blink = 0.0
		_cut = cut
		_land.queue_redraw()


## Linked to its headquarters, or one that is not under siege.
func _stands_well(s: SimSector) -> bool:
	return s.supplied and (s.home_of != s.owner or scene.world.gangs[s.owner].siege_left <= 0.0)


# --- Drawing ------------------------------------------------------------------------------------

func _draw() -> void:
	draw_style_box(_card, Rect2(Vector2.ZERO, size))


func _draw_land(part: CanvasItem) -> void:
	if _picture != null:
		part.draw_texture_rect(_picture, _area, false)
	else:
		part.draw_rect(_area, Color("a98a5f"))
		for b in scene.map.blockers:
			if b["shape"] == &"capsule":
				part.draw_line(_at(b["a"]), _at(b["b"]), Color("4a3a2c"), maxf(float(b["r"]) * 2.0 * _area.size.x / (_half.x * 2.0), 2.0))
	var sectors := scene.world.sectors
	# Sectors that are cut off from their headquarters blink, and so does a
	# headquarters under siege.
	var on := fmod(_time, 0.9) < 0.45
	for i in sectors.size():
		var s := sectors[i]
		if s.owner < 0:
			continue
		var color := Palette.gang(s.owner)
		var strong := _stands_well(s) or on
		part.draw_colored_polygon(_outlines[i], Color(color, 0.50 if strong else 0.16))
	for i in sectors.size():
		var line := _outlines[i].duplicate()
		line.append(line[0])
		part.draw_polyline(line, Color(UiKit.INK, 0.62), 2.0, true)


## What stands in every sector and whose it is, with the same sign as over
## the building. It lies on the flag, because that is where to go for it.
func _draw_marks(part: CanvasItem) -> void:
	for s in scene.world.sectors:
		UiKit.badge(part, s.type, s.owner, _at(s.flag), MARK, Palette.gang(s.owner))


func _draw_dots(part: CanvasItem) -> void:
	var picked: Array[UnitLayer.BodyView] = []
	for v in scene.units.body_views():
		if v.selected:
			picked.append(v)
			_put(part, v, 1, Color.WHITE, 1.45)
	for v in scene.units.body_views():
		if not v.selected:
			_put(part, v, 0, Palette.gang(v.gang).lightened(0.12), 1.0)
	for v in picked:
		_put(part, v, 0, Palette.gang(v.gang).lightened(0.12), 1.0)


func _put(part: CanvasItem, v: UnitLayer.BodyView, row: int, color: Color, grow: float) -> void:
	var r := (6.4 if v.kind == SimDefs.UNIT_RABAUKEN else 5.2) * grow
	part.draw_texture_rect_region(_shapes, Rect2(_at(v.pos) - Vector2(r, r), Vector2(r, r) * 2.0),
			Rect2(float(v.gang % 4) * SHAPE, float(row) * SHAPE, SHAPE, SHAPE), color)


## The four shapes of the gangs, once with a dark rim and once plain, drawn
## as one picture so that all troops go to the graphics card together.
func _draw_shapes() -> ImageTexture:
	var img := Image.create(SHAPE * 4, SHAPE * 2, false, Image.FORMAT_RGBA8)
	var soft := 1.6 / float(SHAPE)
	for shape in 4:
		for y in SHAPE:
			for x in SHAPE:
				var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / float(SHAPE) * 2.0 - Vector2.ONE
				var d := 0.0
				match shape:
					1:
						d = (absf(p.x) + absf(p.y) - 0.96) * 0.7071
					2:
						d = maxf(absf(p.x) * 0.8944 + p.y * 0.4472 - 0.4025, p.y - 0.72)
					3:
						d = maxf(absf(p.x), absf(p.y)) - 0.76
					_:
						d = p.length() - 0.90
				var cover := 1.0 - smoothstep(-soft, soft, d)
				var fill := 1.0 - smoothstep(-soft, soft, d + 0.27)
				img.set_pixel(x + shape * SHAPE, y, Color(fill, fill, fill, cover).lerp(Color(0.14, 0.11, 0.09, cover), 1.0 - fill))
				img.set_pixel(x + shape * SHAPE, y + SHAPE, Color(1, 1, 1, cover))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## What the screen shows of the yard.
func _draw_eye(part: CanvasItem) -> void:
	var screen := get_viewport().get_visible_rect().size
	var line := PackedVector2Array()
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0, 0)]:
		line.append(_at(scene.cam.ground_at(corner * screen)))
	part.draw_polyline(line, Color(UiKit.INK, 0.75), 4.5, true)
	part.draw_polyline(line, Color.WHITE, 2.0, true)


func _draw_signs(part: CanvasItem) -> void:
	# A ring in the colour of whoever is taking a flag right now.
	for s in scene.world.sectors:
		if s.cap_gang >= 0 and s.cap_progress > 0.0:
			var t := fmod(_time * 1.3 + float(s.id) * 0.37, 1.0)
			var at := _at(s.flag)
			_ring(part, at, 8.0 + 11.0 * t, Palette.gang(s.cap_gang).lightened(0.25), 1.0 - t)
	for n in _notes:
		var t := (_time - float(n[2])) / NOTE_LIFE
		_ring(part, n[0], lerpf(13.0, 4.0, t), n[1], 1.0 - t)
	for p in _pings:
		var age := _time - float(p[2])
		var color := Palette.gang(int(p[0]))
		var fade := clampf((PING_LIFE - age) / 0.5, 0.0, 1.0)
		for k in 2:
			var t := fmod(age * 1.1 + float(k) * 0.5, 1.0)
			_ring(part, p[1], 5.0 + 24.0 * t, color.lightened(0.3), (1.0 - t) * fade)
		var hop := absf(sin(age * 7.0)) * 5.0 * maxf(0.0, 1.0 - age / PING_LIFE)
		UiKit.disc(part, (p[1] as Vector2) - Vector2(0, hop), 8.5 * fade, color, 3.0, 0.0)
		UiKit.text(part, (p[1] as Vector2) - Vector2(0, hop + 0.5), "!", int(14.0 * fade) + 1, Color.WHITE, 0)


func _ring(part: CanvasItem, at: Vector2, r: float, color: Color, strength: float) -> void:
	part.draw_arc(at, r, 0.0, TAU, 32, Color(UiKit.INK, 0.6 * strength), 5.0, true)
	part.draw_arc(at, r, 0.0, TAU, 32, Color(color, strength), 2.6, true)
