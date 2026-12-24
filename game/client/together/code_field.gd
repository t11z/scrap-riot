class_name CodeField
extends Control
## Four tiles for the code of a room and below them the letters a code can
## have. Takes keys, clicks and pasted text alike and speaks up as soon as
## the last tile is filled.

signal complete(code: String)

const TILE := Vector2(88.0, 104.0)
const GAP := 14.0
const KEY := 50.0
const KEY_GAP := 7.0
const KEYS_A_ROW := 7

## Waits for an answer: takes nothing in.
var busy := false:
	set(v):
		busy = v
		queue_redraw()

var _code := ""
var _over := -1
var _down := -1
var _shake := 0.0
var _time := 0.0
var _popped := PackedFloat32Array([9.0, 9.0, 9.0, 9.0])
var _tile: StyleBoxFlat
var _tile_next: StyleBoxFlat
var _tile_full: StyleBoxFlat
var _key: StyleBoxFlat
var _key_over: StyleBoxFlat


func _init() -> void:
	var rows := ceilf(float(NetProtocol.CODE_LETTERS.length()) / float(KEYS_A_ROW))
	custom_minimum_size = Vector2(TILE.x * 4.0 + GAP * 3.0, TILE.y + 26.0 + rows * (KEY + KEY_GAP))
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tile = UiKit.sticker(UiKit.PAPER_SHADE, 18, 4, 0)
	_tile_next = UiKit.sticker(Color.WHITE, 18, 5, 5)
	_tile_full = UiKit.sticker(UiKit.YELLOW, 18, 4, 5)
	_key = UiKit.sticker(UiKit.PAPER, 13, 3, 3)
	_key_over = UiKit.sticker(UiKit.YELLOW, 13, 3, 3)
	mouse_exited.connect(func() -> void:
		_over = -1
		_down = -1
		queue_redraw())


## The code was wrong: the tiles shake it off.
func refuse() -> void:
	busy = false
	_shake = 0.45
	queue_redraw()


func fill(text: String) -> void:
	_code = NetProtocol.tidy_code(text)
	queue_redraw()


func _add(letter: String) -> void:
	if busy or _shake > 0.0:
		return
	if _code.length() >= NetProtocol.CODE_LENGTH:
		return
	_popped[_code.length()] = 0.0
	_code += letter
	UiKit.sound(&"pick")
	queue_redraw()
	if _code.length() == NetProtocol.CODE_LENGTH:
		complete.emit(_code)


func _remove() -> void:
	if busy or _code == "":
		return
	_code = _code.left(-1)
	UiKit.sound(&"hover")
	queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not is_visible_in_tree():
		return
	if key.keycode == KEY_BACKSPACE:
		_remove()
	elif key.keycode == KEY_V and (key.ctrl_pressed or key.meta_pressed):
		_paste()
	elif key.unicode > 32 and not key.ctrl_pressed and not key.alt_pressed and not key.meta_pressed and not key.echo:
		var letter := char(key.unicode).to_upper()
		if NetProtocol.CODE_LETTERS.contains(letter):
			_add(letter)
		else:
			UiKit.sound(&"deny")
	else:
		return
	get_viewport().set_input_as_handled()


## Takes a code, or a link that ends in one.
func _paste() -> void:
	var text := DisplayServer.clipboard_get().strip_edges()
	var at := text.find("room=")
	if at >= 0:
		text = text.substr(at + 5).get_slice("&", 0)
	var code := NetProtocol.tidy_code(text)
	if code == "":
		UiKit.sound(&"deny")
	elif not busy:
		_code = ""
		for letter in code:
			_add(letter)


func _key_rect(i: int) -> Rect2:
	var n := NetProtocol.CODE_LETTERS.length()
	var row := i / KEYS_A_ROW
	var in_row := mini(KEYS_A_ROW, n - row * KEYS_A_ROW)
	var wide := float(in_row) * KEY + float(in_row - 1) * KEY_GAP
	return Rect2((size.x - wide) * 0.5 + float(i % KEYS_A_ROW) * (KEY + KEY_GAP), TILE.y + 26.0 + float(row) * (KEY + KEY_GAP), KEY, KEY)


func _key_at(at: Vector2) -> int:
	for i in NetProtocol.CODE_LETTERS.length():
		if _key_rect(i).grow(KEY_GAP * 0.5).has_point(at):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _key_at((event as InputEventMouseMotion).position)
		if over != _over:
			_over = over
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if over >= 0 else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var at := _key_at(mb.position)
		if mb.pressed:
			_down = at
			if at < 0 and mb.position.y < TILE.y:
				_remove()
		elif at >= 0 and at == _down:
			_down = -1
			_add(NetProtocol.CODE_LETTERS[at])
		accept_event()
		queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _shake > 0.0:
		_shake -= delta
		if _shake <= 0.0:
			_code = ""
		queue_redraw()
	elif busy or _code.length() < NetProtocol.CODE_LENGTH:
		queue_redraw()
	for i in _popped.size():
		if _popped[i] < 0.3:
			_popped[i] += delta
			queue_redraw()


func _draw() -> void:
	var off := sin(_shake * 55.0) * 26.0 * _shake
	for i in NetProtocol.CODE_LENGTH:
		var r := Rect2(Vector2(float(i) * (TILE.x + GAP) + off, 0.0), TILE)
		if busy:
			r.position.y -= maxf(0.0, sin(_time * 7.0 - float(i) * 0.8)) * 9.0
		var full := i < _code.length()
		var next := i == _code.length() and not busy
		draw_style_box(_tile_full if full else (_tile_next if next else _tile), r)
		if full:
			var pop := clampf(_popped[i] / 0.25, 0.0, 1.0)
			var tall := int(70.0 * (1.0 + 0.35 * sin(pop * PI)))
			UiKit.text(self, r.get_center() + Vector2(0, -2), _code[i], tall, UiKit.INK, 0)
		elif next and fmod(_time, 1.0) < 0.55:
			draw_rect(Rect2(r.get_center() + Vector2(-22, 26), Vector2(44, 6)), UiKit.INK)
	for i in NetProtocol.CODE_LETTERS.length():
		var r := _key_rect(i)
		var over := i == _over and not busy
		if i == _down and over:
			r.position.y += 2.0
		draw_style_box(_key_over if over else _key, r)
		UiKit.text(self, r.get_center() + Vector2(0, -1), NetProtocol.CODE_LETTERS[i], 28, Color(UiKit.INK, 0.4 if busy else 1.0), 0)
