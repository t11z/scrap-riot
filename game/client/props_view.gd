class_name PropsView
extends Node3D
## The scrap that stands around: wall pieces, wrecks, piles and the junk
## mountains around the yard. Each kind is one generated model, drawn many
## times. The map is cut into squares and every square draws its own pieces
## of a kind in one go, so that what lies outside the picture costs nothing.

## Edge length of the squares.
const REGION := 56.0

## How the pieces of a kind differ from each other. The map gives every
## piece a number from 0 to 3; each entry is [hue turn in radians, brightness].
const PLAIN: Array = [[0.0, 1.0], [0.0, 0.9], [0.05, 1.06], [-0.05, 0.95]]
const PAINTED: Array = [[0.0, 1.0], [0.13, 0.94], [-0.12, 1.04], [0.2, 0.98]]
const LOOKS := {
	&"wall_car": PAINTED, &"car": PAINTED,
	&"wall_drums": PAINTED, &"drums": PAINTED,
	&"wall_cubes": PAINTED, &"cubes": PAINTED,
}
## How deep a kind stands in the ground. Wall pieces sink into the ridge of
## scrap under them, the junk mountains into the bank.
const SINK := {
	&"wall_car": 0.3, &"wall_cubes": 0.3, &"wall_tires": 0.3, &"wall_fridges": 0.3, &"wall_drums": 0.3,
	&"pillar": 0.5, &"heap_a": 1.2, &"heap_b": 1.2, &"car": 0.25,
}

## Kinds that go over to their lighter shapes sooner than others, because
## they stand at the edge of the picture or are a tangle anyway: the part
## of the error that counts (see YardPicture.coarse).
const LIGHTER := {&"heap_a": 0.4, &"heap_b": 0.4, &"pillar": 0.6}

var map: SimMapData
## Kinds that have no model and are drawn as a plain block.
var missing: Array[StringName] = []
## How many batches and pieces there are, for the build report.
var batches := 0
var pieces := 0


func setup(p_map: SimMapData) -> void:
	map = p_map
	# kind -> square -> pieces
	var sorted := {}
	for p in map.props:
		var kind: StringName = p["kind"]
		var pos: Vector2 = p["pos"]
		var square := Vector2i(int(floor(pos.x / REGION)), int(floor(pos.y / REGION)))
		if not sorted.has(kind):
			sorted[kind] = {}
		var squares: Dictionary = sorted[kind]
		if not squares.has(square):
			squares[square] = []
		(squares[square] as Array).append(p)
	for kind: StringName in sorted:
		_add_kind(kind, sorted[kind])


## Where a piece of the map stands in the world. (The tool that works out
## the light of the yard asks as well.)
static func placement(p_map: SimMapData, p: Dictionary) -> Transform3D:
	var pos: Vector2 = p["pos"]
	var s: float = p["scale"]
	var sink: float = SINK.get(p["kind"], 0.08)
	var basis := Basis(Vector3.UP, -float(p["rot"])).scaled(Vector3.ONE * s)
	return Transform3D(basis, Vector3(pos.x, p_map.height_at(pos.x, pos.y) - sink * s, pos.y))


func _add_kind(kind: StringName, squares: Dictionary) -> void:
	var mesh := MeshKit.model_mesh(String(kind))
	var material: ShaderMaterial = null
	if mesh == null:
		missing.append(kind)
		mesh = MeshKit.tinted(MeshKit.box(Vector3(3, 3, 3)), Color(0.55, 0.5, 0.45, 0.5), Vector3(0, 1.5, 0))
		material = ShaderMaterial.new()
		material.shader = preload("res://client/shaders/prop.gdshader")
	else:
		material = MeshKit.model_material(String(kind))
	var looks: Array = LOOKS.get(kind, PLAIN)
	for square: Vector2i in squares:
		var list: Array = squares[square]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			var p: Dictionary = list[i]
			mm.set_instance_transform(i, placement(map, p))
			var look: Array = looks[int(p["tint"]) % looks.size()]
			mm.set_instance_custom_data(i, Color(float(look[0]), float(look[1]), 0.0, 1.0))
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = material
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.lod_bias = LIGHTER.get(kind, 1.0)
		inst.name = "%s_%d_%d" % [kind, square.x, square.y]
		add_child(inst)
		batches += 1
		pieces += list.size()
