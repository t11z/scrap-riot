class_name TitleScreen
extends Control
## The first thing on screen: the logo over a match the computer plays
## against itself, and the way into a match of one's own.

signal play_pressed
signal together_pressed
signal help_pressed

const LOGO := preload("res://assets/ui/logo.png")

var _shade: TextureRect
var _logo: TextureRect
var _tagline: UiHeadline
var _play: StickerButton
var _together: StickerButton
var _how: StickerButton
var _lang: StickerButton
var _graphics: StickerButton
var _notices: StickerButton
## Only there where somebody has said who runs the server.
var _imprint: StickerButton
var _effects: VolumeBar
var _music: VolumeBar
var _time := 0.0

## Another screen lies over the title: only the yard stays to be seen.
var away: bool = false


## `with_others` offers to play together.
func _init(with_others: bool) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiKit.theme()

	_shade = UiKit.shade(0.30, 0.86)
	add_child(_shade)

	_logo = TextureRect.new()
	_logo.texture = LOGO
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)

	_tagline = UiHeadline.new("TITLE_TAGLINE", 38, UiKit.PAPER, 10)
	_tagline.bounce = false
	add_child(_tagline)

	_play = StickerButton.new("TITLE_PLAY", UiKit.YELLOW, 52)
	_play.pressed.connect(func() -> void: play_pressed.emit())
	add_child(_play)
	_together = StickerButton.new("TITLE_TOGETHER", UiKit.GREEN, 40)
	_together.pressed.connect(func() -> void: together_pressed.emit())
	_together.visible = with_others
	add_child(_together)
	_how = StickerButton.new("TITLE_HOW", UiKit.PAPER, 28)
	_how.pressed.connect(func() -> void: help_pressed.emit())
	add_child(_how)
	_lang = StickerButton.new("PAUSE_LANG", UiKit.PAPER, 28)
	_lang.pressed.connect(func() -> void: GameSettings.next_language())
	add_child(_lang)
	_graphics = StickerButton.new(Quality.text_key(), UiKit.PAPER, 28)
	_graphics.pressed.connect(func() -> void: GameSettings.next_quality())
	add_child(_graphics)
	_notices = StickerButton.new("TITLE_NOTICES", UiKit.PAPER, 18)
	_notices.pressed.connect(func() -> void: Notices.open())
	add_child(_notices)
	var imprint := PageLink.imprint()
	_imprint = StickerButton.new("TITLE_IMPRINT", UiKit.PAPER, 18)
	_imprint.pressed.connect(func() -> void: PageLink.open("%s?lang=%s" % [imprint, TranslationServer.get_locale().left(2)]))
	_imprint.visible = imprint != ""
	add_child(_imprint)
	_effects = VolumeBar.new(false, false)
	add_child(_effects)
	_music = VolumeBar.new(true, false)
	add_child(_music)
	OpponentArt.keep_ready()
	resized.connect(_layout)


func _ready() -> void:
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _play != null:
		# The buttons change their width with the language.
		_layout.call_deferred()


func _layout() -> void:
	var s := size
	var logo_h := minf(s.y * 0.60, 560.0)
	var logo_w := logo_h * float(LOGO.get_width()) / float(LOGO.get_height())
	_logo.size = Vector2(logo_w, logo_h)
	_logo.pivot_offset = _logo.size * 0.5
	_logo.position = Vector2((s.x - logo_w) * 0.5, s.y * 0.02)
	_tagline.size = _tagline.custom_minimum_size
	_tagline.position = Vector2((s.x - _tagline.size.x) * 0.5, s.y * 0.02 + logo_h - 12.0)
	_play.reset_size()
	_play.size = Vector2(maxf(_play.get_combined_minimum_size().x + 60.0, 320.0), _play.get_combined_minimum_size().y)
	_together.reset_size()
	_together.size = Vector2(_together.get_combined_minimum_size().x + 28.0, _play.size.y)
	var beside := _together.size.x + 26.0 if _together.visible else 0.0
	_play.position = Vector2((s.x - _play.size.x - beside) * 0.5, s.y * 0.735)
	_together.position = _play.position + Vector2(_play.size.x + 26.0, 0.0)
	var x := 0.0
	for button: StickerButton in [_how, _lang, _graphics]:
		button.reset_size()
		x += button.size.x + 20.0
	x = (s.x - x + 20.0) * 0.5
	for button: StickerButton in [_how, _lang, _graphics]:
		button.position = Vector2(x, s.y * 0.735 + _play.size.y + 26.0)
		x += button.size.x + 20.0
	_notices.reset_size()
	_notices.position = s - _notices.size - Vector2(16.0, 14.0)
	_imprint.reset_size()
	_imprint.position = Vector2(16.0, _notices.position.y)
	_effects.position = Vector2(s.x - _effects.size.x - 16.0, 14.0)
	_music.position = _effects.position + Vector2(0.0, _effects.size.y + 12.0)


## Lets the title come in only after `seconds`, while something on top of
## it is still fading away.
func hold_back(seconds: float) -> void:
	_time = -seconds
	visible = false


func _process(delta: float) -> void:
	_time += delta
	visible = _time >= 0.0 and not away
	# The game may settle on another look by itself.
	var graphics := Quality.text_key()
	if _graphics.text != graphics:
		_graphics.text = graphics
		_layout()
	modulate.a = clampf(_time / 0.25, 0.0, 1.0)
	# The logo floats a little: it is a sticker that is not quite stuck on.
	_logo.rotation = sin(_time * 0.9) * 0.014
	var breathe := 1.0 + sin(_time * 1.7) * 0.012
	var pop := clampf(_time / 0.5, 0.0, 1.0)
	_logo.scale = Vector2.ONE * breathe * (0.7 + 0.3 * pop + 0.12 * sin(pop * PI))
	_logo.modulate.a = pop
