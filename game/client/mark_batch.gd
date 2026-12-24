class_name MarkBatch
extends MultiMeshInstance3D
## Flat marks on the ground, all in one draw call: the bases of troops with
## their health, selection rings and the shadows of figures. Filled anew
## every frame: begin(), put() for every mark, commit().

const SHADOW := 0.0
const BASE := 1.0
const SELECT := 2.0
const RING := 4.0

var _buf := PackedFloat32Array()
var _count := 0
var _capacity := 0


func setup(capacity: int, bounds: AABB) -> void:
	_capacity = capacity
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = MeshKit.ground_quad()
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mm.custom_aabb = bounds
	multimesh = mm
	_buf.resize(capacity * 20)
	# A mark lies flat and is never turned: these entries of its row stay.
	_buf.fill(0.0)
	for i in capacity:
		_buf[i * 20 + 5] = 1.0
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/ground_mark.gdshader")
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func begin() -> void:
	_count = 0


## `slope` is the rise of the ground per unit along x and z, so that a wide
## mark lies on a slope instead of cutting into it.
func put(at: Vector2, y: float, size: float, color: Color, kind: float, fill: float = 0.0, symbol: float = 0.0, slope: Vector2 = Vector2.ZERO) -> void:
	if _count >= _capacity:
		return
	var o := _count * 20
	_buf[o] = size
	_buf[o + 3] = at.x
	_buf[o + 4] = slope.x * size
	_buf[o + 6] = slope.y * size
	_buf[o + 7] = y + 0.07 + kind * 0.012
	_buf[o + 10] = size
	_buf[o + 11] = at.y
	_buf[o + 12] = color.r
	_buf[o + 13] = color.g
	_buf[o + 14] = color.b
	_buf[o + 15] = color.a
	_buf[o + 16] = kind
	_buf[o + 17] = fill
	_buf[o + 18] = symbol
	_count += 1


func commit() -> void:
	multimesh.visible_instance_count = _count
	multimesh.buffer = _buf
