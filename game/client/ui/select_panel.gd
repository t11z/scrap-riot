class_name SelectPanel
extends Control
## The troops that are picked, and the orders they can get. Below the round
## buttons for all troops, rally point, attack-move, stop and, for a building
## of one's own, taking it down; above them, while something is picked, a
## picture per kind with its number and the health of the group.

signal attack_move_pressed
signal stop_pressed
signal rally_pressed
signal all_pressed
signal scrap_pressed

const BUTTON := 64.0
const PAD := 14.0
const WIDTH := PAD * 2.0 + BUTTON * 5.0
const HEIGHT := 92.0
## Height of the row of pictures, and how wide one of them is at most.
const ROW := 100.0
const CELL := 108.0

var gang: int = 0
## Distance from the left edge of the screen: next to the build panel.
var _left := 0.0
var _icons: Array[Texture2D] = []
var _counts := PackedInt32Array()
var _health := PackedFloat32Array()
var _plate: StyleBoxFlat
## The pictures, numbers and health of the picked troops: a part of its
## own, because health changes all the time in a fight and the plate does not.
var _troops: Node2D
var _attack: UiButton
var _stop: UiButton
var _rally: UiButton
var _all: UiButton
var _scrap: UiButton
var _picked := 0


func setup(p_gang: int, studio: IconStudio, world: SimWorld) -> void:
	gang = p_gang
	_left = 16.0 + BuildPanel.width(world.slot_count) + 12.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	_plate = UiKit.sticker(UiKit.PAPER, 22, 4, 6)
	_troops = UiKit.layer(self, _draw_troops)
	_counts.resize(SimDefs.UNIT_COUNT)
	_health.resize(SimDefs.UNIT_COUNT)
	_health.fill(1.0)
	_icons.resize(SimDefs.UNIT_COUNT)
	for kind in SimDefs.kinds_in_play(world.doctrines):
		_icons[kind] = studio.unit_icon(kind, gang)
	_attack = UiButton.new(&"attack", 26.0, "CMD_ATTACK_MOVE")
	_stop = UiButton.new(&"stop", 26.0, "CMD_STOP")
	_rally = UiButton.new(&"rally", 26.0, "CMD_RALLY")
	_all = UiButton.new(&"all", 26.0, "CMD_ALL")
	_scrap = UiButton.new(&"scrap", 26.0, "CMD_SCRAP")
	_attack.pressed.connect(func() -> void: attack_move_pressed.emit())
	_stop.pressed.connect(func() -> void: stop_pressed.emit())
	_rally.pressed.connect(func() -> void: rally_pressed.emit())
	_all.pressed.connect(func() -> void: all_pressed.emit())
	_scrap.pressed.connect(func() -> void: scrap_pressed.emit())
	for b: UiButton in [_all, _rally, _attack, _stop, _scrap]:
		add_child(b)
	_layout()


## Which order waits for a click on the ground.
func show_mode(mode: int) -> void:
	_attack.active = mode == InputController.MODE_ATTACK_MOVE
	_rally.active = mode == InputController.MODE_RALLY


## Reads the picked troops. Called every frame.
func show_selection(world: SimWorld, ids: PackedInt32Array) -> void:
	var counts := PackedInt32Array()
	counts.resize(SimDefs.UNIT_COUNT)
	var hp := PackedFloat32Array()
	hp.resize(SimDefs.UNIT_COUNT)
	var full := hp.duplicate()
	var troops := false
	var structures := false
	for id in ids:
		var b := world.body(id)
		if b == null:
			continue
		counts[b.kind] += 1
		hp[b.kind] += b.hp
		full[b.kind] += b.def.hp
		if b.def.structure:
			structures = true
		else:
			troops = true
	var kinds := 0
	var changed := false
	for k in counts.size():
		var part := hp[k] / full[k] if full[k] > 0.0 else 1.0
		if counts[k] != _counts[k] or absf(part - _health[k]) > 0.004:
			changed = true
		_health[k] = part
		if counts[k] > 0:
			kinds += 1
	_counts = counts
	_attack.enabled = troops
	_stop.enabled = troops
	_scrap.enabled = structures
	if kinds != _picked:
		_picked = kinds
		_layout()
	if changed:
		_troops.queue_redraw()


## The button that picks all troops, in the space the panel stands in.
func all_spot() -> Rect2:
	return Rect2(position + _all.position, _all.size)


func _cell() -> float:
	return minf(CELL, (WIDTH - PAD * 2.0) / float(maxi(_picked, 1)))


## Which of the picked kinds the mouse is on: its place in the panel, with
## the kind in `z`; or -1 there when it is on none.
func kind_under_mouse() -> Vector3:
	var at := get_local_mouse_position()
	if _picked == 0 or at.y < 0.0 or at.y > ROW:
		return Vector3(0, 0, -1)
	var x := PAD
	var wide := _cell()
	for k in _counts.size():
		if _counts[k] == 0:
			continue
		if at.x >= x and at.x < x + wide:
			return Vector3(x, wide, k)
		x += wide
	return Vector3(0, 0, -1)


func _layout() -> void:
	var high := HEIGHT + (ROW if _picked > 0 else 0.0)
	custom_minimum_size = Vector2(WIDTH, high)
	# The buttons stay where they are; the plate grows upwards.
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = _left
	offset_right = _left + WIDTH
	offset_top = -(high + 18.0)
	offset_bottom = -18.0
	var x := PAD
	for b: UiButton in [_all, _rally, _attack, _stop, _scrap]:
		b.position = Vector2(x + (BUTTON - b.size.x) * 0.5, high - HEIGHT * 0.5 - b.size.y * 0.5 - 1.0)
		x += BUTTON
	queue_redraw()
	_troops.queue_redraw()


func _draw() -> void:
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	if _picked > 0:
		draw_line(Vector2(18.0, ROW + 5.0), Vector2(size.x - 18.0, ROW + 5.0), Color(UiKit.INK, 0.2), 3.0)


func _draw_troops(part: CanvasItem) -> void:
	var x := PAD
	var wide := _cell()
	var pic := minf(92.0, wide + 14.0)
	for k in _counts.size():
		if _counts[k] == 0:
			continue
		if _icons[k] != null:
			part.draw_texture_rect(_icons[k], Rect2(x + (wide - pic) * 0.5 - (8.0 if wide > 90.0 else 0.0), 74.0 - pic * 0.93, pic, pic), false)
		var letters := 26 if wide > 80.0 else 20
		UiKit.text(part, Vector2(x + wide - 5.0, 22.0), "×%d" % _counts[k], letters, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_RIGHT)
		var bar := Rect2(x + 6.0, ROW - 18.0, wide - 12.0, 9.0)
		part.draw_rect(bar.grow(3.0), UiKit.INK)
		part.draw_rect(bar, Color("5b4a3a"))
		var h := clampf(_health[k], 0.0, 1.0)
		var col := UiKit.GREEN if h > 0.5 else (UiKit.YELLOW if h > 0.25 else UiKit.RED)
		part.draw_rect(Rect2(bar.position, Vector2(bar.size.x * h, bar.size.y)), col)
		x += wide
