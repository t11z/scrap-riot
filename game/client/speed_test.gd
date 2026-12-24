class_name SpeedTest
extends Control
## How fluidly the game runs on a computer one only visits (option
## `speedtest`): draws the heaviest load at one level of quality after the
## other and puts what came out on the screen.

const LEVELS: Array[int] = [Quality.HIGH, Quality.MEDIUM, Quality.LOW]
## Seconds measured at each level, and left alone after a change.
const SPAN := 12.0
const SETTLE := 2.0
## Pictures a second. The game itself takes a lighter level below FLUID.
const FLUID := AutoScale.SLOW
const PLAYABLE := 30.0


## Says how far the test is.
class Progress:
	extends Control

	const SIZE := Vector2(420, 92)

	var text := "":
		set(v):
			text = v
			queue_redraw()
	## From 0 to 1.
	var part := 0.0:
		set(v):
			# Drawing it must not count in what is measured.
			if absf(v - part) >= 0.01:
				part = v
				queue_redraw()

	var _plate := UiKit.sticker(UiKit.PAPER, 22, 4, 6)
	var _groove := UiKit.sticker(UiKit.PAPER_SHADE, 11, 3, 0)
	var _filling := UiKit.sticker(UiKit.YELLOW, 11, 3, 0)

	func _init() -> void:
		size = SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(_plate, Rect2(Vector2.ZERO, SIZE))
		UiKit.text(self, Vector2(SIZE.x * 0.5, 30.0), text, 21, UiKit.INK, 0)
		var bar := Rect2(26.0, 54.0, SIZE.x - 52.0, 22.0)
		draw_style_box(_groove, bar)
		bar.size.x = maxf(bar.size.x * part, bar.size.y)
		draw_style_box(_filling, bar)


## What one level brought.
class Outcome:
	extends Control

	var level := 0
	var rate := 0.0
	var _plate := UiKit.sticker(UiKit.PAPER_SHADE, 18, 3, 0)

	func _init(p_level: int, p_rate: float) -> void:
		level = p_level
		rate = p_rate
		custom_minimum_size = Vector2(250, 190)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(_plate, Rect2(Vector2.ZERO, size))
		var x := size.x * 0.5
		var word := "SPEED_FLUID" if rate >= FLUID else ("SPEED_PLAYABLE" if rate >= PLAYABLE else "SPEED_SLOW")
		var tint := UiKit.GREEN if rate >= FLUID else (UiKit.YELLOW if rate >= PLAYABLE else UiKit.RED)
		UiKit.text(self, Vector2(x, 28.0), tr("GRAPHICS_" + Quality.KEYS[level].to_upper()), 22, UiKit.INK, 0)
		UiKit.text(self, Vector2(x, 78.0), str(roundi(rate)), 58, UiKit.INK, 0)
		UiKit.text(self, Vector2(x, 118.0), tr("SPEED_RATE"), 19, Color(UiKit.INK, 0.75), 0)
		UiKit.text(self, Vector2(x, 158.0), tr(word), 26, tint, 7)


var _scene: MatchScene
var _meter: BenchMeter = null
var _rates: Array[float] = []
var _progress := Progress.new()


func _init(scene: MatchScene) -> void:
	_scene = scene
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_progress)


func _ready() -> void:
	resized.connect(_layout)
	_layout()
	_measure()


func _layout() -> void:
	# Between the buttons for the troops and the minimap.
	_progress.position = size - Progress.SIZE - Vector2(338.0, 24.0)


func _process(_delta: float) -> void:
	if _meter != null:
		var first := BenchMeter.WARM_UP + SPAN
		var further := SETTLE + SPAN
		var gone := _meter.part() * (_meter.warm_up + SPAN)
		if not _rates.is_empty():
			gone += first + further * float(_rates.size() - 1)
		_progress.part = gone / (first + further * float(LEVELS.size() - 1))


## Measures the next level, or shows the end.
func _measure() -> void:
	if _meter != null:
		_rates.append(_meter.rate)
		_meter.queue_free()
		_meter = null
	var next := _rates.size()
	if next == LEVELS.size():
		_progress.visible = false
		add_child(_result())
		return
	Quality.use(Quality.look_of(LEVELS[next]))
	_progress.text = tr("SPEED_STEP") % [next + 1, LEVELS.size(), tr("GRAPHICS_" + Quality.KEYS[LEVELS[next]].to_upper())]
	_meter = BenchMeter.new()
	_meter.scene = _scene
	_meter.label = Quality.KEYS[LEVELS[next]]
	_meter.seconds = SPAN
	if next > 0:
		_meter.warm_up = SETTLE
	_meter.finished.connect(_measure)
	add_child(_meter)


func _result() -> UiOverlay:
	var sheet := UiOverlay.new(0.6)
	sheet.box.add_child(UiHeadline.new("SPEED_TITLE", 56, UiKit.YELLOW, 12))
	var plates: Array[Control] = []
	for i in LEVELS.size():
		plates.append(Outcome.new(LEVELS[i], _rates[i]))
	sheet.row(plates, 14)
	var pixels := get_window().size
	_line(sheet, tr("SPEED_PICKS") % tr("GRAPHICS_" + Quality.KEYS[pick(_rates)].to_upper()), 26, 1.0)
	_line(sheet, tr("SPEED_LOAD") % [_scene.world.bodies.size(), pixels.x, pixels.y], 20, 0.75)
	_line(sheet, tr("SPEED_CHIP") % chip_name(_chip()), 20, 0.75)
	if OS.has_feature("web"):
		sheet.space(6)
		var play := StickerButton.new("TITLE_PLAY", UiKit.YELLOW, 34)
		play.pressed.connect(func() -> void: JavaScriptBridge.eval("location.assign(location.pathname)", true))
		var again := StickerButton.new("END_AGAIN", UiKit.PAPER, 28)
		again.pressed.connect(func() -> void: JavaScriptBridge.eval("location.reload()", true))
		sheet.row([play, again])
	return sheet


func _line(sheet: UiOverlay, text: String, font_size: int, strength: float) -> void:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", Color(UiKit.INK, strength))
	sheet.box.add_child(label)


## The level the game would settle on by itself with these rates, one for
## each of LEVELS.
static func pick(rates: Array[float]) -> int:
	for i in rates.size():
		if rates[i] >= FLUID:
			return LEVELS[i]
	return LEVELS[-1]


## What draws the pictures, in the words of the browser or the system.
static func _chip() -> String:
	if not OS.has_feature("web"):
		return RenderingServer.get_video_adapter_name()
	var told: Variant = JavaScriptBridge.eval("""(() => {
		const gl = document.createElement('canvas').getContext('webgl2');
		const more = gl && gl.getExtension('WEBGL_debug_renderer_info');
		return more ? gl.getParameter(more.UNMASKED_RENDERER_WEBGL) : '';
	})()""", true)
	return str(told) if told is String else ""


## The name of the chip alone. Browsers on Windows wrap it in the names of
## the layers below them: `ANGLE (AMD, AMD Radeon(TM) Graphics (0x000013C0)
## Direct3D11 vs_5_0 ps_5_0, D3D11)`.
static func chip_name(told: String) -> String:
	if told.begins_with("ANGLE ("):
		told = told.trim_prefix("ANGLE (")
		told = told.substr(told.find(",") + 1)
		for tail: String in [" (0x", " Direct3D", ","]:
			told = told.get_slice(tail, 0)
	return told.strip_edges() if told.strip_edges() != "" else "?"
