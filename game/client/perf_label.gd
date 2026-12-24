class_name PerfLabel
extends CanvasLayer
## A small readout for check runs: frames per second, the slowest frame of
## the last second, what the engine needs for a frame (without waiting for
## the screen where the platform lets it measure that) and how much is drawn.
## Switched on with the option `fps`.

var _label: Label
var _frames := 0
var _since := 0.0
var _worst := 0.0
var _last_usec := 0
## Extra text set from outside, shown on a second line.
var note := ""


func _ready() -> void:
	layer = 90
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_font_size_override(&"font_size", 20)
	_label.add_theme_color_override(&"font_color", Color(1, 1, 1))
	_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0))
	_label.add_theme_constant_override(&"outline_size", 6)
	add_child(_label)
	_last_usec = Time.get_ticks_usec()
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	# Real time, whatever the speed of the game clock.
	var now := Time.get_ticks_usec()
	var real := float(now - _last_usec) / 1000000.0
	_last_usec = now
	_frames += 1
	_since += real
	_worst = maxf(_worst, real)
	if _since < 1.0:
		return
	var fps := float(_frames) / _since
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var work_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var text := "%.0f fps   worst %.1f ms   work %.2f ms   %d draws   %dk tris" % [fps, _worst * 1000.0, work_ms, calls, prims / 1000]
	if note != "":
		text += "\n" + note
	_label.text = text
	print("perf: ", text.replace("\n", " | "))
	_frames = 0
	_since = 0.0
	_worst = 0.0
