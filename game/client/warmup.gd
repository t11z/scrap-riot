class_name Warmup
extends Node3D
## Draws every kind of surface of a match once, too small to see, while
## the loading display is still up.
##
## The browser builds the program for a kind of surface the first time
## something is drawn with it, and a different one for single pieces than
## for many alike. Left to chance that happens in the middle of a match,
## when the first flag is taken or the first star flies, and stalls it for
## a moment that is long on a slow computer. Hang this node on the camera.
##
## The list has to name what a match really draws: a kind too many costs
## loading time, a kind too few stalls the match. To check it, play a match
## in the browser with tools/web/drive.mjs --calls: it says how many
## programs were built after the loading display had gone, and that should
## be none.

## A shader, whether single pieces are drawn with it, and whether many
## alike (through a MultiMesh).
const KINDS: Array[Array] = [
	[preload("res://client/shaders/terrain.gdshader"), true, false],
	[preload("res://client/shaders/scenery.gdshader"), true, true],
	[preload("res://client/shaders/flag.gdshader"), true, false],
	[preload("res://client/shaders/flag_shadow.gdshader"), true, false],
	[preload("res://client/shaders/figure.gdshader"), false, true],
	[preload("res://client/shaders/figure_shadow.gdshader"), false, true],
	[preload("res://client/shaders/ground_mark.gdshader"), false, true],
	[preload("res://client/shaders/supply_line.gdshader"), true, false],
	[preload("res://client/shaders/ghost.gdshader"), true, false],
	[preload("res://client/shaders/particle.gdshader"), false, true],
]
## How far in front of the camera the specks sit.
const AHEAD := 20.0
## Pictures the specks stay for.
const PICTURES := 3

var _left := PICTURES


func _ready() -> void:
	position = Vector3(0, 0, -AHEAD)
	var speck := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0)])
	# Some of the shaders ask for these.
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	speck.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for kind in KINDS:
		var mat := ShaderMaterial.new()
		mat.shader = kind[0]
		if kind[1]:
			var one := MeshInstance3D.new()
			one.mesh = speck
			one.material_override = mat
			add_child(one)
		if kind[2]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = speck
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			var many := MultiMeshInstance3D.new()
			many.multimesh = mm
			many.material_override = mat
			add_child(many)


func _process(_delta: float) -> void:
	_left -= 1
	if _left < 0:
		queue_free()
