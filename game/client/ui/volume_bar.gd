class_name VolumeBar
extends Control
## How loud the effects or the music are: a sign that switches them off and
## on, and a row of bars to choose from. Kept in GameSettings.

## With its name it is as wide as the buttons of the pause menu.
const NAMED_SIZE := Vector2(380.0, 60.0)
const PLAIN_SIZE := Vector2(232.0, 54.0)
const BAR := 22.0
const GAP := 7.0
const RIGHT := 24.0
const LOWEST := 16.0
const HIGHEST := 34.0

var _music := false
var _named := false
## The bar under the pointer, counted from 1; 0 for the sign, -1 for neither.
var _over := -1
var _dragging := false
var _shown := -1
var _plate: Array[StyleBoxFlat] = []


func _init(music: bool, named: bool) -> void:
	_music = music
	_named = named
	custom_minimum_size = NAMED_SIZE if named else PLAIN_SIZE
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_plate = UiKit.button_boxes(UiKit.PAPER)
	mouse_exited.connect(func() -> void: _point_at(-1))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED or what == NOTIFICATION_ENTER_TREE:
		if not _named:
			tooltip_text = tr("VOLUME_MUSIC" if _music else "VOLUME_EFFECTS")
		queue_redraw()


func _process(_delta: float) -> void:
	# It may be changed elsewhere too, with a key or another of these.
	if _step() != _shown:
		queue_redraw()


## The bar that is chosen, 0 when switched off.
func _step() -> int:
	if _music:
		return GameSettings.music if GameSettings.music_on else 0
	return GameSettings.effects if GameSettings.effects_on else 0


func _bar(step: int) -> Rect2:
	var n := GameSettings.VOLUMES.size()
	var high := lerpf(LOWEST, HIGHEST, float(step - 1) / float(n - 1))
	var left := size.x - RIGHT - float(n - step + 1) * BAR - float(n - step) * GAP
	return Rect2(left, size.y * 0.5 + HIGHEST * 0.5 - high, BAR, high)


## Which bar lies at this place: the one above, below or nearest to it.
func _bar_at(at: Vector2) -> int:
	var first := _bar(1).position.x - GAP
	if at.x < first and not _dragging:
		return 0
	return clampi(int((at.x - first - GAP * 0.5) / (BAR + GAP)) + 1, 1, GameSettings.VOLUMES.size())


func _point_at(what: int) -> void:
	if _over != what:
		_over = what
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_point_at(_bar_at((event as InputEventMouseMotion).position))
		if _dragging:
			_choose(_over)
		accept_event()
	elif event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.button_index != MOUSE_BUTTON_LEFT:
			return
		if click.pressed:
			var at := _bar_at(click.position)
			_dragging = at > 0
			if at > 0:
				_choose(at)
			else:
				if _music:
					GameSettings.toggle_music()
				else:
					GameSettings.toggle_effects()
				UiKit.sound(&"click")
		else:
			_dragging = false
		accept_event()


func _choose(step: int) -> void:
	if step == _step():
		return
	if _music:
		GameSettings.set_music(step)
	else:
		GameSettings.set_effects(step)
	UiKit.sound(&"click")


func _draw() -> void:
	_shown = _step()
	draw_style_box(_plate[1 if _over == 0 else 0], Rect2(Vector2.ZERO, size))
	var middle := size.y * 0.5
	var ink := UiKit.INK if _shown > 0 else UiKit.INK.lerp(UiKit.PAPER, 0.5)
	var on := &"note" if _music else &"sound"
	var off := &"note_off" if _music else &"mute"
	UiKit.icon(self, on if _shown > 0 else off, Vector2(34.0, middle), 14.0, ink)
	if _named:
		UiKit.text(self, Vector2(64.0, middle), tr("VOLUME_MUSIC" if _music else "VOLUME_EFFECTS"), 28, ink, 0, HORIZONTAL_ALIGNMENT_LEFT)
	for step in range(1, GameSettings.VOLUMES.size() + 1):
		var bar := _bar(step)
		if _over == step:
			bar = bar.grow_individual(1.0, 4.0, 1.0, 0.0)
		var box := StyleBoxFlat.new()
		box.bg_color = UiKit.YELLOW if step <= _shown else UiKit.PAPER_SHADE
		box.border_color = UiKit.INK if step <= _shown else Color(UiKit.INK, 0.35)
		box.set_border_width_all(3)
		box.set_corner_radius_all(5)
		draw_style_box(box, bar)
