class_name FilmGate
extends CanvasLayer
## For recordings that are made in several parts at the same time (--film,
## see tools/film.mjs): every part plays the whole match, but its picture is
## to be seen only during its own stretch. For the rest one plain colour lies
## over everything. That takes next to no room, and the engine's film files
## end at 4 GB, which a few minutes in good quality go beyond.
##
## Prints the number of the picture where the match and where its stretch
## begins, so that the parts can be put together to the picture, and quits at
## the end of the stretch.

## The size the display is made for. A film gets its size through the size of
## the project, and the display would come out small in a large one.
const DISPLAY_SIZE := Vector2i(1600, 900)

## The stretch, in seconds of the match.
var from := 0.0
var to := INF
## Seconds since the match began, or below zero before it does.
var clock: Callable

var _lid: ColorRect
var _begun := false


func _init(stretch: String) -> void:
	var parts := stretch.split(",")
	from = float(parts[0])
	if parts.size() > 1:
		to = float(parts[1])
	layer = 120
	# After everything that moves the clock on.
	process_priority = 1000
	process_mode = Node.PROCESS_MODE_ALWAYS
	_lid = ColorRect.new()
	_lid.color = Color.BLACK
	_lid.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_lid)


func _ready() -> void:
	get_window().content_scale_size = DISPLAY_SIZE


func _process(_delta: float) -> void:
	var now: float = clock.call()
	if now < 0.0:
		return
	# The film gets one picture for every turn of the engine.
	if not _begun:
		_begun = true
		print("FILM match %d" % Engine.get_process_frames())
	if _lid.visible and now >= from and now < to:
		_lid.visible = false
		print("FILM from %d" % Engine.get_process_frames())
	elif now >= to:
		_lid.visible = true
		print("FILM to %d" % Engine.get_process_frames())
		get_tree().quit()
