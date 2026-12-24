class_name SunShadow
extends Node
## The shadows of everything that stands in the yard, as one picture.
##
## Buildings and scrap never move, so what the sun sees of them is drawn
## once: a camera looks at the yard from the sun's side and notes for every
## ray how high the first thing stands that it meets. A spot lies in shadow
## if the ray through it met something higher before. Every shader of the
## yard reads the picture (see yard_light.gdshaderinc), so walls throw
## shadows on each other, on themselves and on the figures, and nothing is
## drawn twice per frame for it.

## Pixels along the longer side of the picture: about eight centimetres of
## the yard each.
const LONG_SIDE := 4096
## Lowest height the picture can hold and the span above it, in metres.
const SPAN := Vector2(-2.0, 40.0)

## Axes of the picture in the world and half its extent along each: the
## place of a point in the picture is (dot(p, right), -dot(p, up)) / half.
var right := Vector3.RIGHT
var up := Vector3.BACK
var half := Vector2.ONE
## True once the shadows show.
var ready_to_read := false

var _shapes: SubViewport
var _texture: ImageTexture


## Takes the picture of every mesh below the given nodes. Nodes with the
## meta "no_sun_shadow" and what hangs below them are left out.
func setup(map: SimMapData, sun_dir: Vector3, casters: Array[Node3D]) -> void:
	RenderingServer.global_shader_parameter_set(&"yard_shade_span", Vector2.ZERO)
	var d := sun_dir.normalized()
	right = d.cross(Vector3.UP).normalized()
	up = right.cross(d).normalized()
	# The picture has to hold whatever stands on the ground.
	var reach := Vector2.ZERO
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			for h: float in [0.0, 24.0]:
				var corner := Vector3(map.size.x * sx, h, map.size.y * sz)
				reach = reach.max(Vector2(absf(corner.dot(right)), absf(corner.dot(up))))
	half = reach + Vector2(2.0, 2.0)
	var pixels := Vector2i(LONG_SIDE, int(round(float(LONG_SIDE) * half.y / half.x))) if half.x >= half.y \
			else Vector2i(int(round(float(LONG_SIDE) * half.x / half.y)), LONG_SIDE)

	_shapes = SubViewport.new()
	_shapes.own_world_3d = true
	_shapes.transparent_bg = true
	_shapes.size = pixels
	# The full shapes: with lighter ones the yard would shade itself in spots.
	_shapes.mesh_lod_threshold = 0.0
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = half.y * 2.0
	cam.near = 1.0
	cam.far = 1200.0
	_shapes.add_child(cam)
	cam.transform = Transform3D(Basis(right, up, -d), -d * 600.0)
	cam.current = true
	var coat := ShaderMaterial.new()
	coat.shader = preload("res://client/shaders/height.gdshader")
	coat.set_shader_parameter(&"height_span", SPAN)
	for node in casters:
		_copy(node, node.transform, coat)
	_shapes.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_shapes)


## The picture, for checks.
func picture() -> Image:
	return _texture.get_image()


func _ready() -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	# Kept as a plain texture of the two channels that count: the viewport
	# would hold on to four and a depth of its own as well.
	var img := _shapes.get_texture().get_image()
	img.convert(Image.FORMAT_RG8)
	_texture = ImageTexture.create_from_image(img)
	_shapes.queue_free()
	_shapes = null
	RenderingServer.global_shader_parameter_set(&"yard_shade_tex", _texture)
	RenderingServer.global_shader_parameter_set(&"yard_shade_right", right)
	RenderingServer.global_shader_parameter_set(&"yard_shade_up", up)
	RenderingServer.global_shader_parameter_set(&"yard_shade_half", half)
	RenderingServer.global_shader_parameter_set(&"yard_shade_span", SPAN)
	ready_to_read = true


func _copy(node: Node, xform: Transform3D, coat: ShaderMaterial) -> void:
	if node.has_meta(&"no_sun_shadow"):
		return
	var twin: GeometryInstance3D = null
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := MeshInstance3D.new()
		mi.mesh = (node as MeshInstance3D).mesh
		twin = mi
	elif node is MultiMeshInstance3D:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = (node as MultiMeshInstance3D).multimesh
		twin = mmi
	if twin != null:
		twin.material_override = coat
		twin.transform = xform
		_shapes.add_child(twin)
	for child in node.get_children():
		if child is Node3D:
			_copy(child, xform * (child as Node3D).transform, coat)
