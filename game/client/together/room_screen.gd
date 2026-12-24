class_name RoomScreen
extends Control
## The room before a match: its code, large enough to call out across a
## classroom, the seats with everybody on them, and the button that starts
## the match. Whoever has the room decides; everybody sees it at once.

signal start_pressed
signal leave_pressed
signal help_pressed
signal name_wanted
signal animal_wanted(animal: int)
signal seat_wanted(seat: int)
signal level_wanted(seat: int, level: int)
signal kick_wanted(seat: int)
signal lineup_wanted(which: int)
signal size_wanted(size: int)
signal emote_chosen(id: int)

const GAP := 30.0
## Between two sides that play against each other.
const APART := 128.0
const CARDS_TOP := 176.0


## The code on four tiles, and what to do with it.
class CodePlate:
	extends Control

	const TILE := Vector2(74.0, 86.0)
	const TILE_GAP := 10.0

	var code := "":
		set(v):
			if code != v:
				code = v
				_age = 0.0
	var _age := 0.0
	var _plate: StyleBoxFlat
	var _tile: StyleBoxFlat

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plate = UiKit.sticker(UiKit.PAPER, 28, 5, 8)
		_tile = UiKit.sticker(UiKit.YELLOW, 16, 4, 4)
		size = Vector2(4.0 * TILE.x + 3.0 * TILE_GAP + 170.0, TILE.y + 30.0)

	func _process(delta: float) -> void:
		_age += delta
		if _age < 1.0:
			queue_redraw()

	func _draw() -> void:
		draw_style_box(_plate, Rect2(Vector2.ZERO, size))
		UiKit.text(self, Vector2(72.0, size.y * 0.5 - 2.0), tr("ROOM_CODE"), 36, UiKit.INK, 0)
		for i in code.length():
			var t := clampf((_age - 0.1 - 0.09 * float(i)) / 0.3, 0.0, 1.0)
			if t <= 0.0:
				continue
			var middle := Vector2(144.0 + TILE.x * 0.5 + float(i) * (TILE.x + TILE_GAP), size.y * 0.5 - 1.0)
			draw_set_transform(middle, (1.0 - t) * 0.5, Vector2.ONE * (0.5 + 0.5 * t + 0.25 * sin(t * PI)))
			draw_style_box(_tile, Rect2(TILE * -0.5, TILE))
			UiKit.text(self, Vector2(0, -2), code[i], 62, UiKit.INK, 0)
		draw_set_transform(Vector2.ZERO)


var _shade: TextureRect
var _plate: CodePlate
var _link: StickerButton
var _hint: UiHeadline
var _cards: Array[SeatCard] = []
var _against: Array[UiHeadline] = []
var _start: StickerButton
var _wait: UiHeadline
## Who plays against whom, and with how much of the rules.
var _lineup: LineupSwitch
var _size: SizeSwitch
var _tray: EmoteTray
var _leave: StickerButton
var _help: StickerButton
var _room: Dictionary = {}
var _age := 0.0
var _copied := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiKit.theme()
	_shade = UiKit.shade(0.55, 0.9)
	add_child(_shade)
	_plate = CodePlate.new()
	add_child(_plate)
	_link = StickerButton.new("ROOM_LINK", UiKit.PAPER, 28)
	_link.pressed.connect(func() -> void:
		if PageLink.copy(PageLink.invitation(_plate.code), tr("ROOM_LINK")):
			_copied = 1.8
			_link.text = "ROOM_COPIED"
			_layout())
	add_child(_link)
	_hint = _line("ROOM_HINT_HERE" if PageLink.only_here() else "ROOM_HINT", 25)
	_start = StickerButton.new("ROOM_START", UiKit.YELLOW, 48)
	_start.pressed.connect(func() -> void: start_pressed.emit())
	add_child(_start)
	_wait = _line("", 34)
	_lineup = LineupSwitch.new()
	_lineup.chosen.connect(func(which: int) -> void: lineup_wanted.emit(which))
	add_child(_lineup)
	_size = SizeSwitch.new()
	_size.chosen.connect(func(which: int) -> void: size_wanted.emit(which))
	add_child(_size)
	_tray = EmoteTray.new(NetProtocol.EMOTES, 78.0)
	_tray.chosen.connect(func(id: int) -> void: emote_chosen.emit(id))
	add_child(_tray)
	_leave = StickerButton.new("ROOM_LEAVE", UiKit.PAPER, 28)
	_leave.pressed.connect(func() -> void: leave_pressed.emit())
	add_child(_leave)
	_help = StickerButton.new("TITLE_HOW", UiKit.PAPER, 28)
	_help.pressed.connect(func() -> void: help_pressed.emit())
	add_child(_help)
	resized.connect(_layout)


func _line(key: String, font_size: int) -> UiHeadline:
	var line := UiHeadline.new(key, font_size, UiKit.PAPER, 8)
	line.bounce = false
	add_child(line)
	return line


func show_room(room: Dictionary) -> void:
	_room = room
	var seats: Array = room["seats"]
	var me := int(room["you"])
	var mine := int(room["host"]) == me
	var lineup := Lineup.parse(str(room["lineup"]))
	_plate.code = room["code"]
	if _cards.size() != seats.size():
		for card in _cards:
			card.queue_free()
		for word in _against:
			word.queue_free()
		_cards.clear()
		_against.clear()
		for i in seats.size():
			var card := SeatCard.new(i)
			card.animal_wanted.connect(func(animal: int) -> void: animal_wanted.emit(animal))
			card.level_wanted.connect(func(seat: int, level: int) -> void: level_wanted.emit(seat, level))
			card.seat_wanted.connect(func(seat: int) -> void: seat_wanted.emit(seat))
			card.kick_wanted.connect(func(seat: int) -> void: kick_wanted.emit(seat))
			card.name_wanted.connect(func() -> void: name_wanted.emit())
			add_child(card)
			_cards.append(card)
		if seats.size() % 2 == 0:
			var word := UiHeadline.new("ROOM_AGAINST", 40, UiKit.YELLOW, 11)
			add_child(word)
			_against.append(word)
	var animals := PackedInt32Array()
	var taken := PackedInt32Array()
	for i in seats.size():
		animals.append(int(seats[i]["animal"]))
		if seats[i]["person"] and i != me:
			taken.append(animals[i])
	for i in seats.size():
		_cards[i].show_seat(seats[i], i == me, i == int(room["host"]), mine, taken)
	_tray.animal = animals[me]
	_lineup.animals = Animals.deal(animals)
	for word in _against:
		word.visible = seats.size() == 2 or Lineup.in_teams(lineup)
	_start.visible = mine
	_wait.visible = not mine
	_wait.plain = tr("ROOM_WAIT") % Nickname.of_seat(seats[int(room["host"])])
	_lineup.shown = lineup
	_lineup.locked = not mine
	# Only what has a seat for everybody who is here.
	var people := seats.filter(func(s: Dictionary) -> bool: return s["person"]).size()
	var barred: Array[int] = []
	for which in Lineup.COUNT:
		if Lineup.seats(which) < people:
			barred.append(which)
	_lineup.barred = barred
	_size.shown = RiotSize.parse(str(room["size"]))
	_size.locked = not mine
	_layout()


## Where a sticker from this seat shows up.
func emote_spot(seat: int) -> Vector2:
	if seat < 0 or seat >= _cards.size():
		return size * 0.5
	return _cards[seat].position + Vector2(SeatCard.SIZE.x * 0.5, 128.0)


func _ready() -> void:
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _room.is_empty():
		show_room.call_deferred(_room)


func _layout() -> void:
	var s := size
	_link.reset_size()
	var x := (s.x - _plate.size.x - 24.0 - _link.size.x) * 0.5
	_plate.position = Vector2(x, 16.0)
	_link.position = Vector2(x + _plate.size.x + 24.0, 16.0 + (_plate.size.y - _link.size.y) * 0.5)
	_centre(_hint, 138.0)
	var n := _cards.size()
	if n == 0:
		return
	var split := n % 2 == 0 and _against[0].visible
	var wide := float(n) * SeatCard.SIZE.x + float(n - 1) * GAP + (APART - GAP if split else 0.0)
	var squeeze := minf(1.0, (s.x - 24.0) / wide)
	x = (s.x - wide * squeeze) * 0.5
	var top := CARDS_TOP + maxf(0.0, (s.y - 900.0) * 0.35)
	for i in n:
		_cards[i].position = Vector2(x, top)
		x += (SeatCard.SIZE.x + GAP) * squeeze
		if split and i == n / 2 - 1:
			x += (APART - GAP) * squeeze
	for word in _against:
		word.size = word.custom_minimum_size
		word.position = Vector2(s.x * 0.5 - word.size.x * 0.5, top + SeatCard.SIZE.y * 0.5 - word.size.y * 0.5 + 10.0)
	var below := top + SeatCard.SIZE.y
	_tray.position = Vector2((s.x - _tray.size.x) * 0.5, s.y - _tray.size.y - 14.0)
	var middle := (below + _tray.position.y) * 0.5
	_start.reset_size()
	_start.position = Vector2((s.x - _start.size.x) * 0.5, middle - _start.size.y * 0.5)
	# The button stands between the two, or the line below them.
	var apart := (_start.size.x if _start.visible else 0.0) * 0.5 + 30.0
	var row := middle - TileSwitch.TALL * 0.5 - (0.0 if _start.visible else 24.0)
	_lineup.position = Vector2(s.x * 0.5 - apart - _lineup.size.x, row)
	_size.position = Vector2(s.x * 0.5 + apart, row)
	_centre(_wait, middle + 38.0)
	_leave.reset_size()
	_leave.position = Vector2(20.0, s.y - _leave.size.y - 26.0)
	_help.reset_size()
	_help.position = s - _help.size - Vector2(20.0, 26.0)


func _centre(line: UiHeadline, y: float) -> void:
	line.size = line.custom_minimum_size
	line.position = Vector2((size.x - line.size.x) * 0.5, y - line.size.y * 0.5 + 14.0)


func _process(delta: float) -> void:
	_age += delta
	modulate.a = clampf(_age / 0.18, 0.0, 1.0)
	if _copied > 0.0:
		_copied -= delta
		if _copied <= 0.0:
			_link.text = "ROOM_LINK"
			_layout()
	for i in _cards.size():
		var t := clampf((_age - 0.05 - 0.08 * float(i)) / 0.3, 0.0, 1.0)
		_cards[i].modulate.a = minf(t * 3.0, 1.0)
		_cards[i].rotation = (1.0 - t) * 0.12 * (1.0 if i > 0 else -1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		leave_pressed.emit()
