class_name YardPicture
extends CanvasLayer
## Draws the yard with fewer pixels than the window has and stretches that
## picture over the window, below the display, which stays as sharp as it
## was. For computers whose graphics cannot fill every pixel fast enough
## (see AutoScale, which decides when).
##
## The engine can shrink the 3D picture by itself (`scaling_3d_scale`), but
## that way made the game slower in the browser on Windows, not faster:
## measured at 1920x1080 on integrated graphics, 24 ms a picture at 80 %
## instead of 10.8 ms at full size. After each picture the engine copies
## the depth of the small picture into one of the window's size, and the
## layer between browser and graphics there (ANGLE on Direct3D 11) does
## such a copy on the processor. So the yard is drawn here by a second
## camera into a small picture of its own, which needs no such copy: 8.6 ms
## at 80 %. That camera follows the camera of the game in every frame; the
## game keeps working with its own camera, which only stops drawing.

## The part of the window's width and height the yard is drawn at. At 1
## nothing is done: the window draws the yard itself.
static var part := 1.0
## How often the edges of things are sampled.
static var smooth := Viewport.MSAA_4X
## Figures and flags throw shadows in the sun.
static var shadows := true
## How far, in pixels, a lighter version of a shape may be off before the
## engine takes the next fuller one. The engine measures the farthest any
## corner is away, and the relief of the textures hides most of that:
## compared at 2560x1440 and the closest zoom, 8 pixels look like the full
## shapes, at 16 round things show corners. It counts: 60 pictures a second
## became 90 on weak graphics from 1 pixel to 8.
static var coarse := 8.0

var _port: SubViewport
var _eye: Camera3D
var _picture: TextureRect
var _on := false


func _ready() -> void:
	layer = -20
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After everything that moves the camera of the game.
	process_priority = 1000
	_port = SubViewport.new()
	_port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_port.msaa_3d = smooth
	_port.gui_disable_input = true
	add_child(_port)
	_eye = Camera3D.new()
	_port.add_child(_eye)
	_picture = TextureRect.new()
	_picture.texture = _port.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picture.visible = false
	add_child(_picture)


func _process(_delta: float) -> void:
	var window := get_tree().root
	var cam := window.get_camera_3d()
	var wanted := part < 0.9999 and cam != null
	window.mesh_lod_threshold = coarse
	_port.mesh_lod_threshold = coarse
	if window.msaa_3d != smooth:
		window.msaa_3d = smooth
		_port.msaa_3d = smooth
	if wanted != _on:
		_on = wanted
		window.disable_3d = wanted
		_port.render_target_update_mode = SubViewport.UPDATE_ALWAYS if wanted else SubViewport.UPDATE_DISABLED
		_picture.visible = wanted
		if not wanted:
			# Hand the memory of the small picture back.
			_port.size = Vector2i(2, 2)
	if not _on:
		return
	var size := Vector2i((Vector2(window.size) * part).round()).max(Vector2i(2, 2))
	if _port.size != size:
		_port.size = size
	_eye.global_transform = cam.global_transform
	_eye.projection = cam.projection
	_eye.keep_aspect = cam.keep_aspect
	_eye.fov = cam.fov
	_eye.size = cam.size
	_eye.near = cam.near
	_eye.far = cam.far
	_eye.h_offset = cam.h_offset
	_eye.v_offset = cam.v_offset
	_eye.cull_mask = cam.cull_mask
	_eye.environment = cam.environment
	_eye.attributes = cam.attributes
