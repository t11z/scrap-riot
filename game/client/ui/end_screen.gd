class_name EndScreen
extends UiOverlay
## The match is over: who won and why, a few numbers, and what next.

signal again_pressed
signal menu_pressed
## On to the next opponent, or to another one.
signal next_pressed
signal other_pressed
## A sticker for the others, after a match with them.
signal emote_chosen(id: int)


## The opponent next to the plate: dizzy when beaten, jumping when he won.
## After the tutorial the coach is there instead.
class Rival:
	extends Control

	const TALL := 330.0

	var level: int = 0
	var animal: int = 0
	var beaten: bool = false
	var coach: bool = false
	var _time := 0.0
	var _text := ""
	var _plate: StyleBoxFlat
	var _portrait: Node2D
	var _stars: Node2D
	var _bubble: Node2D

	func _init(p_level: int, p_animal: int, p_beaten: bool, p_coach: bool = false) -> void:
		level = p_level
		animal = p_animal
		beaten = p_beaten and not p_coach
		coach = p_coach
		_text = tr("TUTOR_END") if coach else tr(AiLevels.text(level, "BEATEN" if beaten else "WINS"))
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_plate = UiKit.sticker(UiKit.PAPER, 20, 4, 6)
		_portrait = UiKit.layer(self, func(part: CanvasItem) -> void:
			if coach:
				OpponentArt.coach(part, Vector2.ZERO, TALL, true)
			else:
				OpponentArt.stand(part, OpponentArt.of(level, animal, beaten), Vector2.ZERO, TALL))
		if not coach:
			UiKit.layer(self, func(part: CanvasItem) -> void: OpponentArt.name_plate(part, level, Vector2(-4.0, -2.0), 28, -0.05))
		_stars = UiKit.layer(self, _draw_stars)
		_stars.visible = beaten
		_bubble = UiKit.layer(self, _draw_bubble)

	## The origin is the middle of the ground he stands on.
	func _process(delta: float) -> void:
		_time += delta
		var come := clampf((_time - 0.25) / 0.35, 0.0, 1.0)
		var pop := come * (1.0 + 0.35 * sin(come * PI) * (1.0 - come))
		if beaten:
			_portrait.rotation = 0.05 * sin(_time * 1.9)
		else:
			_portrait.rotation = 0.05 * sin(_time * 5.2)
			_portrait.position = Vector2(0, -absf(sin(_time * 5.2)) * 16.0)
		_portrait.scale = Vector2.ONE * maxf(pop, 0.001)
		_stars.queue_redraw()
		var say := clampf((_time - 0.6) / 0.25, 0.0, 1.0)
		_bubble.position = Vector2(0.0, -TALL - 34.0)
		_bubble.scale = Vector2.ONE * maxf(say * (1.0 + 0.3 * sin(say * PI)), 0.001)

	## Stars that circle around his head.
	func _draw_stars(part: CanvasItem) -> void:
		var at := (OpponentArt.head(OpponentArt.of(level, animal, true), TALL) - Vector2(0.0, 46.0)).rotated(_portrait.rotation) * _portrait.scale
		for i in 5:
			var a := _time * 2.6 + TAU * float(i) / 5.0
			var p := at + Vector2(cos(a) * 98.0, sin(a) * 26.0)
			var near := 0.75 + 0.25 * sin(a)
			UiKit.star(part, p, 17.0 * near, _time * 2.0 + float(i), UiKit.YELLOW)

	func _draw_bubble(part: CanvasItem) -> void:
		var f := UiKit.font()
		var lines := f.get_multiline_string_size(_text, HORIZONTAL_ALIGNMENT_CENTER, 250.0, 25)
		var r := Rect2(-minf(lines.x, 250.0) * 0.5 - 20.0, -lines.y - 34.0, minf(lines.x, 250.0) + 40.0, lines.y + 26.0)
		part.draw_style_box(_plate, r)
		part.draw_colored_polygon(PackedVector2Array([Vector2(-15, -14), Vector2(2, 20), Vector2(17, -14)]), UiKit.INK)
		part.draw_colored_polygon(PackedVector2Array([Vector2(-9, -16), Vector2(2, 8), Vector2(11, -16)]), UiKit.PAPER)
		part.draw_multiline_string(f, Vector2(-125.0, r.position.y + 13.0 + f.get_ascent(25)), _text, HORIZONTAL_ALIGNMENT_CENTER, 250.0, 25, -1, UiKit.INK)


## The boss of the own gang, who jumps for joy after a win.
class Boss:
	extends Control

	const TALL := 310.0

	var _time := 0.0
	var _portrait: Node2D

	func _init(animal: int) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_portrait = UiKit.layer(self, func(part: CanvasItem) -> void:
			OpponentArt.stand(part, OpponentArt.boss_of(animal), Vector2.ZERO, TALL))

	## The origin is the middle of the ground he stands on.
	func _process(delta: float) -> void:
		_time += delta
		var come := clampf((_time - 0.1) / 0.35, 0.0, 1.0)
		var beat := _time * 5.6
		_portrait.rotation = 0.05 * sin(beat)
		_portrait.position = Vector2(0, -absf(sin(beat)) * 20.0)
		_portrait.scale = Vector2.ONE * maxf(come * (1.0 + 0.35 * sin(come * PI) * (1.0 - come)), 0.001)


## Paper snippets raining over a win.
class Confetti:
	extends Control

	var colors: Array[Color] = []
	var _bits: Array = []
	var _time := 0.0

	func _init(p_colors: Array[Color]) -> void:
		colors = p_colors
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 140:
			# x in parts of the width, start height, fall speed, sway, spin, size, colour index
			_bits.append([rng.randf(), -rng.randf() * 1.2, rng.randf_range(0.16, 0.42), rng.randf_range(0.0, TAU),
					rng.randf_range(2.0, 7.0), rng.randf_range(7.0, 15.0), rng.randi() % colors.size()])

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		for bit: Array in _bits:
			var fall: float = fposmod(float(bit[1]) + _time * float(bit[2]), 1.25) - 0.12
			var at := Vector2(float(bit[0]) * size.x + sin(_time * 1.7 + float(bit[3])) * 26.0, fall * size.y)
			var turn: float = _time * float(bit[4]) + float(bit[3])
			var w: float = float(bit[5])
			draw_set_transform(at, turn, Vector2(1.0, absf(cos(turn * 0.7)) * 0.8 + 0.2))
			draw_rect(Rect2(-w * 0.5, -w * 0.3, w, w * 0.6), colors[int(bit[6])])
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## One number with its name.
class Stat:
	extends Control

	var key: String = ""
	var value: String = ""
	var _plate: StyleBoxFlat

	func _init(p_key: String, p_value: String) -> void:
		key = p_key
		value = p_value
		custom_minimum_size = Vector2(178, 96)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plate = UiKit.sticker(UiKit.PAPER_SHADE, 16, 3, 0)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			queue_redraw()

	func _draw() -> void:
		draw_style_box(_plate, Rect2(Vector2.ZERO, size))
		UiKit.text(self, Vector2(size.x * 0.5, 34.0), value, 38, UiKit.INK, 0)
		UiKit.text(self, Vector2(size.x * 0.5, 72.0), tr(key), 19, Color(UiKit.INK, 0.75), 0)


## How one of three or four gangs did: its shape with its sectors, its hearts
## and its name. The best wears the crown.
class Place:
	extends Control

	var place: Dictionary
	var won: bool
	var _plate: StyleBoxFlat

	func _init(p_place: Dictionary) -> void:
		place = p_place
		won = place["won"]
		custom_minimum_size = Vector2(178, 128)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plate = UiKit.sticker(UiKit.YELLOW if won else UiKit.PAPER_SHADE, 16, 3, 0)

	func _draw() -> void:
		var gang := int(place["gang"])
		var middle := size.x * 0.5
		draw_style_box(_plate, Rect2(Vector2.ZERO, size))
		var at := Vector2(46.0, 48.0)
		UiKit.symbol(self, gang, at, 32.0, UiKit.INK)
		UiKit.symbol(self, gang, at, 27.5, Palette.gang(gang) if place["alive"] else UiKit.STEEL)
		if place["alive"]:
			UiKit.text(self, at + Vector2(0, 3 if gang == 2 else -2), str(place["sectors"]), 25 if gang == 2 else 30, Color.WHITE, 6)
		else:
			UiKit.star(self, at, 14.0, 0.2, UiKit.PAPER)
		if won:
			UiKit.icon(self, &"crown", at + Vector2(0, -34), 15.5, UiKit.INK)
			UiKit.icon(self, &"crown", at + Vector2(0, -33.5), 11.0, UiKit.PAPER)
		if int(place["of"]) > 1:
			TugBar.draw_hearts(self, Vector2(104.0, 50.0), int(place["of"]), int(place["lives"]), 99.0, false)
		var title := String(place["title"])
		var tall := 22
		while UiKit.text_width(title, tall) > size.x - 20.0 and tall > 11:
			tall -= 1
		UiKit.text(self, Vector2(middle, 104.0), title, tall, UiKit.INK, 0)


var _rival: Rival = null
var _boss: Boss = null
var _tray: EmoteTray = null


## `result` is 1 for a win, -1 for a loss, 0 for a draw and 2 when only
## watching. `stats` are pairs of a key and a value, both text. `level` is
## the opponent, one of AiLevels, or -1 after a match with others. After
## the tutorial (`lesson`) the first real match comes next. `places` tells how
## everybody did when more than two played (see GangBar.places). `mine` and
## `theirs` are the animals that played against each other.
func _init(result: int, title: String, reason_key: String, gang_color: Color, stats: Array, level: int, lesson: bool, places: Array[Dictionary], mine: int, theirs: int) -> void:
	super._init(0.5)
	if result > 0:
		var colors: Array[Color] = [gang_color, UiKit.YELLOW, UiKit.PAPER, gang_color.lightened(0.4)]
		var confetti := Confetti.new(colors)
		add_child(confetti)
		move_child(confetti, 1)
	if result == 1:
		_boss = Boss.new(mine)
		add_child(_boss)
	var head_color := UiKit.YELLOW
	if result == 1 or result == 2:
		head_color = gang_color
	elif result == -1:
		head_color = UiKit.RED
	var head := UiHeadline.new("", 84, head_color, 14)
	head.plain = title
	box.add_child(head)
	if reason_key != "":
		var reason := Label.new()
		reason.text = reason_key
		reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reason.add_theme_font_size_override(&"font_size", 27)
		box.add_child(reason)
	if result == 1 and level == AiLevels.HARD and not lesson:
		box.add_child(UiHeadline.new("END_KING", 36, UiKit.YELLOW, 9))
	space(4)
	if not places.is_empty():
		var table: Array[Control] = []
		for place: Dictionary in places:
			table.append(Place.new(place))
		row(table, 12)
	var plates: Array[Control] = []
	for pair: Array in stats:
		plates.append(Stat.new(String(pair[0]), String(pair[1])))
	if not plates.is_empty():
		row(plates, 12)
	space(8)
	if level < 0:
		# On to the next match with the others.
		var room := StickerButton.new("END_ROOM", UiKit.YELLOW, 38)
		room.pressed.connect(func() -> void: again_pressed.emit())
		var leave := StickerButton.new("END_MENU", UiKit.PAPER, 30)
		leave.pressed.connect(func() -> void: menu_pressed.emit())
		row([room, leave], 18)
		_tray = EmoteTray.new(NetProtocol.EMOTES, 78.0)
		_tray.animal = mine
		_tray.chosen.connect(func(id: int) -> void: emote_chosen.emit(id))
		add_child(_tray)
		return
	# After a win the next opponent waits, otherwise a rematch comes first.
	var goes_on := result == 1 and (lesson or level + 1 < AiLevels.COUNT)
	var again := StickerButton.new("END_AGAIN", UiKit.PAPER if goes_on else UiKit.YELLOW, 30 if goes_on else 38)
	again.pressed.connect(func() -> void: again_pressed.emit())
	var menu := StickerButton.new("END_MENU", UiKit.PAPER, 30)
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	if goes_on:
		var next := StickerButton.new("", UiKit.YELLOW, 38)
		next.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		next.text = tr("END_NEXT") % tr(AiLevels.text(AiLevels.EASY if lesson else level + 1, "NAME"))
		next.pressed.connect(func() -> void: next_pressed.emit())
		row([next, again, menu], 18)
	else:
		var other := StickerButton.new("END_OTHER", UiKit.PAPER, 30)
		other.pressed.connect(func() -> void: other_pressed.emit())
		row([again, other, menu], 18)
	if result == 1 or result == -1:
		_rival = Rival.new(level, theirs, result == 1, lesson and result == 1)
		add_child(_rival)


func _process(delta: float) -> void:
	super._process(delta)
	if _tray != null:
		_tray.position = Vector2((size.x - _tray.size.x) * 0.5, panel.position.y + panel.size.y + 34.0)
	if _rival != null:
		# He stands at the lower right corner of the plate.
		_rival.position = Vector2(minf(panel.position.x + panel.size.x + 142.0, size.x - 172.0), panel.position.y + panel.size.y + 22.0)
	if _boss != null:
		_boss.position = Vector2(maxf(panel.position.x - 142.0, 172.0), panel.position.y + panel.size.y + 22.0)
