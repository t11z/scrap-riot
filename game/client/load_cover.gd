class_name LoadCover
extends Control
## Hides the game while it builds itself: the logo on the colour of the
## engine's own start picture, at the same place and size, so that nobody
## sees where the one ends and the other begins. In the browser the loading
## display of the page lies on top of it.

const LOGO := preload("res://assets/ui/logo.png")
## Width of the logo in the engine's start picture, in pixels of the screen
## (assets/ui/splash.png).
const SPLASH_WIDTH := 620.0

var _back: ColorRect
var _logo: TextureRect


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_back = ColorRect.new()
	_back.color = ProjectSettings.get_setting("application/boot_splash/bg_color", Color("211a14"))
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_back)
	_logo = TextureRect.new()
	_logo.texture = LOGO
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_SCALE
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)


func _ready() -> void:
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	# The engine draws its start picture pixel for pixel; the interface is
	# scaled with the window.
	var per_unit := get_viewport().get_final_transform().get_scale().x
	var w := SPLASH_WIDTH / maxf(per_unit, 0.01)
	_logo.size = Vector2(w, w * float(LOGO.get_height()) / float(LOGO.get_width()))
	_logo.position = ((size - _logo.size) * 0.5).round()


## Fades away and removes itself.
func lift() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.35)
	t.tween_callback(queue_free)
