class_name FogView
extends SubViewport
## How well the side at this screen sees each place of the yard, as a small
## picture: white is in sight, black is not. The shaders of the ground and of
## all that stands on it lay dust over what is dark in it (yard_veil in
## yard_light.gdshaderinc), and so does the minimap.
##
## It is drawn on the graphics card from the eyes the rules have worked out
## (see SimSight): a disc for every eye. The picture is never wiped. Each time
## it fades a little and the discs are laid over it again, thin, so that the
## dust parts and closes softly.

## Metres of the yard along the side of a pixel.
const PIXEL := 1.0
## Pictures per second.
const RATE := 15.0
## How much fades from one picture to the next, and how much a disc adds.
const FADE := 0.16
const GAIN := 0.34
## How much of the dust goes with every picture once everything lies open.
const LIFT := 0.12
## How much a jammer takes away again.
const NOISE := 0.62
## Pixels of the picture of a disc.
const DISC := 128

var world: SimWorld
## The gang whose side looks.
var gang: int = 0
## Everything lies open: after the end of the match, and for whoever is out
## of it and looks on.
var open: bool = false

var _board: Node2D
var _disc: ImageTexture
var _half := Vector2.ZERO
var _wait := 0.0
var _first := true


func setup(p_world: SimWorld, map: SimMapData, p_gang: int) -> void:
	world = p_world
	gang = p_gang
	_half = map.size * 0.5
	size = Vector2i((map.size / PIXEL).ceil())
	disable_3d = true
	gui_disable_input = true
	render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_disc = _make_disc()
	_board = Node2D.new()
	_board.draw.connect(_draw_board)
	add_child(_board)
	RenderingServer.global_shader_parameter_set(&"yard_fog_tex", get_texture())
	RenderingServer.global_shader_parameter_set(&"yard_fog_scale", Vector2.ONE / map.size)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"yard_fog_scale", Vector2.ZERO)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = maxf(_wait + 1.0 / RATE, 0.0)
	_board.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw_board() -> void:
	var all := Rect2(Vector2.ZERO, Vector2(size))
	var gain := 1.0 if _first else GAIN
	if open and not _first:
		_board.draw_rect(all, Color(1, 1, 1, LIFT))
		return
	_board.draw_rect(all, Color(0, 0, 0, 1.0 if _first else FADE))
	_first = false
	var team := world.gangs[gang].team
	if team >= world.eyes.size():
		return
	var light := Color(1, 1, 1, gain)
	for g in world.gangs:
		if g.team == team and g.mark_left > 0.0 and g.mark_sector >= 0:
			var line := PackedVector2Array()
			for p in world.map.sector_polygons[g.mark_sector]:
				line.append((p + _half) / PIXEL)
			_board.draw_colored_polygon(line, light)
	var eyes := world.eyes[team]
	_draw_eyes(eyes, INF, light)
	# In the noise of a jammer nobody sees farther than a few steps.
	var noisy := false
	for i in world.jam_places.size():
		if world.jam_teams[i] != team:
			noisy = true
			_draw_disc(world.jam_places[i], world.jam_radii[i], Color(0, 0, 0, NOISE))
	if noisy:
		_draw_eyes(eyes, SimDefs.JAM_SIGHT, Color(1, 1, 1, maxf(gain, 0.5)))


func _draw_eyes(eyes: PackedFloat32Array, most: float, color: Color) -> void:
	for i in range(0, eyes.size(), 3):
		_draw_disc(Vector2(eyes[i], eyes[i + 1]), minf(eyes[i + 2], most), color)


func _draw_disc(at: Vector2, r: float, color: Color) -> void:
	# The disc fades from full to nothing around its radius.
	var reach := Vector2.ONE * (r + 1.5) / PIXEL
	_board.draw_texture_rect(_disc, Rect2((at + _half) / PIXEL - reach, reach * 2.0), false, color)


static func _make_disc() -> ImageTexture:
	var img := Image.create(DISC, DISC, false, Image.FORMAT_RGBA8)
	for y in DISC:
		for x in DISC:
			var d := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(Vector2(DISC, DISC) * 0.5) / (float(DISC) * 0.5)
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(0.86, 0.99, d)))
	return ImageTexture.create_from_image(img)
