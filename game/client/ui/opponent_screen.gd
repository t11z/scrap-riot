class_name OpponentScreen
extends Control
## Before a match: who plays, with how much of the rules, and how good is the
## computer? A switch for the lineup and one between the little and the big
## riot, the own gang on the left, and three opponents, the easiest first. A
## ribbon marks where to go on. Below them is the way into the tutorial.

signal chosen(level: int)
signal lesson_chosen
signal back_pressed

const GAP := 36.0
## Between the own gang and the opponents, and between two of these.
const APART := 40.0
const BETWEEN := 26.0

var _shade: TextureRect
var _head: UiHeadline
var _back: StickerButton
## What there is to choose besides the opponent, side by side.
var _above: Array[TileSwitch] = []
var _lineup: LineupSwitch
var _gang: GangCard
var _lesson: LessonCard
var _cards: Array[OpponentCard] = []
var _age := 0.0
var _done := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiKit.theme()
	_shade = UiKit.shade(0.55, 0.9)
	add_child(_shade)
	_head = UiHeadline.new("LEVEL_TITLE", 54, UiKit.PAPER, 12)
	add_child(_head)
	_lineup = LineupSwitch.new()
	_lineup.shown = GameSettings.lineup
	_lineup.chosen.connect(GameSettings.choose_lineup)
	add_child(_lineup)
	_above.append(_lineup)
	var riot := SizeSwitch.new()
	riot.shown = GameSettings.riot
	riot.chosen.connect(GameSettings.choose_riot)
	add_child(riot)
	_above.append(riot)
	_gang = GangCard.new(GameSettings.animal)
	_gang.chosen.connect(func(which: int) -> void:
		GameSettings.choose_animal(which)
		_show_animals())
	add_child(_gang)
	var next := next_level()
	var newcomer := next == 0 and not GameSettings.lesson_done
	for level in AiLevels.COUNT:
		var card := OpponentCard.new(level)
		card.beaten = GameSettings.has_beaten(level)
		if level == next and not newcomer:
			card.tag = "LEVEL_START" if level == 0 else "LEVEL_NEXT"
		card.chosen.connect(_on_chosen)
		add_child(card)
		_cards.append(card)
	_lesson = LessonCard.new()
	_lesson.fresh = newcomer
	_lesson.chosen.connect(func() -> void:
		if not _done:
			_done = true
			lesson_chosen.emit())
	add_child(_lesson)
	_back = StickerButton.new("BACK", UiKit.PAPER, 28)
	_back.pressed.connect(func() -> void: back_pressed.emit())
	add_child(_back)
	_show_animals()
	resized.connect(_layout)


## Nobody comes as what the person at this screen plays.
func _show_animals() -> void:
	_lineup.animals = Animals.from(GameSettings.animal)
	for card in _cards:
		card.animal = OpponentArt.animal(card.level, GameSettings.animal)


## The one after the hardest who was beaten so far, or -1 when nobody is
## left.
static func next_level() -> int:
	for level in range(AiLevels.COUNT - 1, -1, -1):
		if GameSettings.has_beaten(level):
			return level + 1 if level + 1 < AiLevels.COUNT else -1
	return 0


func _ready() -> void:
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _back != null:
		_layout.call_deferred()


func _on_chosen(level: int) -> void:
	if not _done:
		_done = true
		chosen.emit(level)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not is_visible_in_tree():
		return
	match key.keycode:
		KEY_ESCAPE:
			back_pressed.emit()
		KEY_LEFT, KEY_RIGHT:
			_above[1].step(-1 if key.keycode == KEY_LEFT else 1)
		KEY_UP, KEY_DOWN:
			_above[0].step(-1 if key.keycode == KEY_UP else 1)
		KEY_TAB:
			_gang.next()
		KEY_1, KEY_2, KEY_3:
			_cards[key.keycode - KEY_1].choose()
		KEY_KP_1, KEY_KP_2, KEY_KP_3:
			_cards[key.keycode - KEY_KP_1].choose()
		_:
			return
	get_viewport().set_input_as_handled()


func _layout() -> void:
	var s := size
	var wide := GangCard.SIZE.x + APART + OpponentCard.SIZE.x * float(_cards.size()) + BETWEEN * float(_cards.size() - 1)
	var left := (s.x - wide) * 0.5
	var top := _top()
	_head.size = _head.custom_minimum_size
	var row := -GAP
	for part in _above:
		row += part.size.x + GAP
	var free := top - _head.size.y - _above[0].size.y
	_head.position = Vector2((s.x - _head.size.x) * 0.5, free * 0.36)
	var x := (s.x - row) * 0.5
	for part in _above:
		part.position = Vector2(x, _head.position.y + _head.size.y + free * 0.18)
		x += part.size.x + GAP
	_gang.position = Vector2(left, top)
	for i in _cards.size():
		_cards[i].position = Vector2(left + GangCard.SIZE.x + APART + float(i) * (OpponentCard.SIZE.x + BETWEEN), top)
	_back.reset_size()
	var below := top + OpponentCard.SIZE.y
	_lesson.position = Vector2((s.x - _lesson.size.x) * 0.5, below + maxf((s.y - below - _lesson.size.y) * 0.5, 16.0))
	# Next to it, where the first card begins.
	_back.position = Vector2(minf(left, _lesson.position.x - _back.size.x - 24.0), _lesson.position.y + (_lesson.size.y - _back.size.y) * 0.5)


## Where the cards begin.
func _top() -> float:
	return maxf(size.y * 0.5 - OpponentCard.SIZE.y * 0.5 + 22.0, 188.0)


func _process(delta: float) -> void:
	_age += delta
	modulate.a = clampf(_age / 0.18, 0.0, 1.0)
	# The cards are dealt one after the other.
	var dealt: Array[Control] = [_gang]
	dealt.append_array(_cards)
	for i in dealt.size():
		var t := clampf((_age - 0.05 - 0.08 * float(i)) / 0.3, 0.0, 1.0)
		dealt[i].modulate.a = minf(t * 3.0, 1.0)
		if t < 1.0:
			dealt[i].rotation = (1.0 - t) * 0.12 * (1.0 if i > 0 else -1.0)
			dealt[i].position.y = _top() + (1.0 - t) * (1.0 - t) * 90.0
		else:
			dealt[i].rotation = 0.0
			dealt[i].position.y = _top()
