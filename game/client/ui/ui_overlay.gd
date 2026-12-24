class_name UiOverlay
extends Control
## A sheet over the whole screen with a plate in its middle: the base of
## the pause menu, the how-to and the end of a match. Keeps running while
## the match stands still.

var dim: ColorRect
var panel: PanelContainer
var box: VBoxContainer

var _age := 0.0


func _init(dim_alpha: float = 0.55, panel_color: Color = UiKit.PAPER) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UiKit.theme()
	dim = ColorRect.new()
	dim.color = Color(0.09, 0.065, 0.045, dim_alpha)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	panel = PanelContainer.new()
	var plate := UiKit.sticker(panel_color, 30, 5, 10)
	plate.set_content_margin_all(34)
	plate.content_margin_top = 24
	panel.add_theme_stylebox_override(&"panel", plate)
	centre.add_child(panel)
	box = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)


func _process(delta: float) -> void:
	# The plate pops in.
	if _age < 0.3:
		_age += delta
		var t := clampf(_age / 0.3, 0.0, 1.0)
		panel.pivot_offset = panel.size * 0.5
		panel.scale = Vector2.ONE * (0.82 + 0.18 * t + 0.1 * sin(t * PI))
		dim.modulate.a = t
		panel.modulate.a = minf(1.0, t * 2.5)


## A row of controls next to each other, centred.
func row(controls: Array[Control], gap: int = 16) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override(&"separation", gap)
	for c in controls:
		h.add_child(c)
	box.add_child(h)
	return h


func space(height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
