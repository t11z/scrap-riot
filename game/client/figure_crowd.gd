class_name FigureCrowd
extends Node3D
## The crowds that all figures of a match are drawn in: animals, machines and
## the loose things on them. Each kind of figure has one MultiMesh, and a
## flat one for its shadows, so a full army costs a handful of draw calls.
## Every frame is begin(), a row for each figure, commit().
##
## The kinds below are what a figure does. Where it is drawn also depends on
## whose it is: the first six are animals, and each gang has its own. of()
## leads from the one to the other. Whatever `figures`, `buffers`, `counts`
## and all the functions here call a kind is what of() returns.

const RABAUKE := 0
const PUSHER := 1
const THROWER := 2
const ROLLER := 3
const DRIVER := 4
const HAND := 5
const CART := 6
const BUGGY := 7
const JAMMER := 8
const CRANE := 9
const CATAPULT := 10
const DRONE := 11
const TOWER := 12
const TOASTER := 13
const BARRICADE := 14
const ARM := 15
const WASHER := 16
const MAGNET := 17
const ROPE := 18
const BOLT := 19
const TOAST := 20
## What the machines and the headquarters of a gang carry as its sign: one
## for each animal, in the order of Animals.
const MASCOT := 21
## Kinds that are animals, and all there are for one gang.
const ROLES := 6
const SHARED := MASCOT + Animals.COUNT
## Behind them follow the figures of the other three animals.
const KINDS := SHARED + ROLES * (Animals.COUNT - 1)
const FILES: Array[String] = ["rabauke", "pusher", "thrower", "roller", "driver", "hand", "cart", "buggy", "jammer", "crane",
	"catapult", "drone", "tower", "toaster", "barricade", "arm", "washer", "magnet", "rope", "bolt", "toast",
	"mascot_raccoon", "mascot_crow", "mascot_rat", "mascot_opossum"]
## Figures of one kind that are drawn at most.
const ROOM := 144
## Numbers for each figure: twelve for where it is, four for its shadow and
## four for its pose (see figure_pose.gdshaderinc).
const STRIDE := 20
## Small figures are drawn with a lighter mesh (see FigureData.lighter). A
## mesh is taken once it strays from the full shape by no more than the
## first value on screen, in pixels, and given up when it strays by more
## than the second. The gap keeps the meshes from flipping back and forth.
const OFF_TAKE := 2.2
const OFF_DROP := 2.6

## Whatever nobody has asked for yet is missing in all of these lists.
var figures: Array[FigureData] = []
## The rows of the kinds, and how many of them are taken in this frame.
var buffers: Array[PackedFloat32Array] = []
var counts := PackedInt32Array()
## Figures drawn as stand-ins, for the build report.
var missing: Array[String] = []
## The figures throw shadows in the sun.
var sun_shadows := true
## Keeps the figures on one mesh, for check runs: 0 is the full one, 1 and
## up the lighter ones. -1 picks by size.
var pin_mesh := -1

var _meshes: Array[MultiMesh] = []
var _flats: Array[MultiMesh] = []
var _nodes: Array[MultiMeshInstance3D] = []
var _shades: Array[MultiMeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []
## Mesh each kind of figure is drawn with: 0 the full one, then the lighter.
var _detail := PackedInt32Array()
## The kinds that are there.
var _here := PackedInt32Array()
var _bounds := AABB()


## Gets everything ready for a match between so many gangs.
func setup(size: Vector2, gangs: int = Animals.COUNT) -> void:
	_bounds = AABB(Vector3(-size.x, -10, -size.y), Vector3(size.x * 2.0, 140, size.y * 2.0))
	figures.resize(KINDS)
	buffers.resize(KINDS)
	counts.resize(KINDS)
	_meshes.resize(KINDS)
	_flats.resize(KINDS)
	_nodes.resize(KINDS)
	_shades.resize(KINDS)
	_materials.resize(KINDS)
	_detail.resize(KINDS)
	for gang in gangs:
		for role in ROLES:
			_bring(of(role, gang))
		_bring(mascot(gang))
	for k in range(ROLES, MASCOT):
		_bring(k)


## Where the figures of a kind are drawn that belong to this gang.
static func of(kind: int, gang: int) -> int:
	var animal := Animals.of(gang)
	if kind >= ROLES or animal < 1 or animal >= Animals.COUNT:
		return kind
	return SHARED + (animal - 1) * ROLES + kind


static func mascot(gang: int) -> int:
	return MASCOT + clampi(Animals.of(gang), 0, Animals.COUNT - 1)


## The file of a kind, without its ending.
static func file_of(k: int) -> String:
	if k >= ROLES and k < SHARED:
		return FILES[k]
	var animal := 0 if k < ROLES else 1 + (k - SHARED) / ROLES
	return "%s/%s" % [Animals.NAMES[animal], FILES[k if k < ROLES else (k - SHARED) % ROLES]]


## What the figures of a kind are made of. Gangs that do not play in this
## match come when they are asked for: some picture may show one.
func figure(k: int) -> FigureData:
	if figures[k] == null:
		_bring(k)
	return figures[k]


func _bring(k: int) -> void:
	var data := _load(k)
	figures[k] = data
	var paints := materials(data)
	_materials[k] = paints[0]
	_meshes[k] = _crowd(data.mesh, _bounds)
	# The same figures once more, laid flat by the shader.
	_flats[k] = _crowd(data.outline if data.outline != null else data.mesh, _bounds)
	_nodes[k] = _show(_meshes[k], paints[0])
	_shades[k] = _show(_flats[k], paints[1])
	var buf := PackedFloat32Array()
	buf.resize(ROOM * STRIDE)
	buf.fill(0.0)
	buffers[k] = buf
	_here.append(k)


func _crowd(mesh: Mesh, bounds: AABB) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# The colour holds what the shadow has to know (see figure_shadow).
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = ROOM
	mm.visible_instance_count = 0
	mm.custom_aabb = bounds
	return mm


func _show(mm: MultiMesh, paint: ShaderMaterial) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


## The material that draws a figure and the one that draws its shadow.
static func materials(data: FigureData) -> Array[ShaderMaterial]:
	# On the ground come first the shadows, then the rings (MarkBatch, 0),
	# which stay bright, then the figures, and last the effects (FxLayer, 2).
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/figure.gdshader")
	mat.render_priority = 1
	var paints := PackedColorArray()
	for gang in Palette.GANGS.size():
		paints.append(Palette.paint(gang))
	mat.set_shader_parameter(&"gang_colors", paints)
	mat.set_shader_parameter(&"albedo_tex", Pictures.take(data.colours))
	var shade := ShaderMaterial.new()
	shade.shader = preload("res://client/shaders/figure_shadow.gdshader")
	shade.render_priority = -1
	if data.animated():
		var places := ImageTexture.create_from_image(data.places())
		mat.set_shader_parameter(&"vat_side", ImageTexture.create_from_image(data.sides()))
		for m: ShaderMaterial in [mat, shade]:
			m.set_shader_parameter(&"vat_tex", places)
			m.set_shader_parameter(&"vat_enabled", true)
	elif data.solid:
		for m: ShaderMaterial in [mat, shade]:
			m.set_shader_parameter(&"parts_enabled", true)
			m.set_shader_parameter(&"part_pivot", _padded(data.part_pivots))
			m.set_shader_parameter(&"part_axis", _padded(data.part_axes))
			m.set_shader_parameter(&"part_drive", _padded(data.part_drives))
	return [mat, shade]


## Parts of a machine the shader has room for (PARTS in figure_pose).
const PARTS := 6


static func _padded(values: PackedVector3Array) -> PackedVector3Array:
	var out := values.duplicate()
	out.resize(PARTS)
	return out


func material(kind: int) -> ShaderMaterial:
	return _materials[kind]


func _load(k: int) -> FigureData:
	var path := "res://assets/figures/%s.res" % file_of(k)
	if ResourceLoader.exists(path):
		var loaded: FigureData = load(path)
		if loaded != null:
			return loaded
	# Stand-in until the figure is baked: a plain box or pawn, which comes
	# out in the gang's colour because it has no picture.
	missing.append(file_of(k))
	var data := FigureData.new()
	if k >= ROLES and k < SHARED:
		data.mesh = MeshKit.tinted(MeshKit.box(Vector3(1.9, 1.0, 1.3)), Color.WHITE, Vector3(0, 0.8, 0))
		data.height = 1.6
		return data
	var cap := CapsuleMesh.new()
	cap.radius = 0.42
	cap.height = 1.9
	cap.radial_segments = 8
	cap.rings = 3
	data.mesh = MeshKit.tinted(cap, Color.WHITE, Vector3(0, 0.95, 0))
	data.height = 1.9
	return data


## Picks the meshes for a picture in which a metre on the ground is so many
## pixels wide.
func look(size: float) -> void:
	for k in _here:
		var data := figures[k]
		var detail := _detail[k]
		if pin_mesh >= 0:
			detail = mini(pin_mesh, data.lighter.size())
		else:
			# The lightest mesh that is close enough, by the strict measure
			# and by the lenient one. Between the two the mesh stays.
			var strict := 0
			var lenient := 0
			for i in data.lighter.size():
				var off := data.lighter_off[i] * size
				if off <= OFF_TAKE:
					strict = i + 1
				if off <= OFF_DROP:
					lenient = i + 1
			detail = clampi(detail, strict, lenient)
		if detail != _detail[k]:
			_detail[k] = detail
			_meshes[k].mesh = data.mesh if detail == 0 else data.lighter[detail - 1]


func begin() -> void:
	counts.fill(0)


## One figure. `pose` is what the shader makes of it: for animals the two
## rows of the images and how far it is between them, for machines the
## angles of their parts. `w` is the gang and the flash, `slope` the rise of
## the ground per metre, `lift` how high above the ground its origin is.
func put(kind: int, at: Transform3D, pose: Vector3, w: float, slope: Vector2 = Vector2.ZERO, lift: float = 0.0, shade: float = 1.0) -> void:
	var n := counts[kind]
	if n >= ROOM:
		return
	var buf := buffers[kind]
	var i := n * STRIDE
	MeshKit.put_transform(buf, i, at.basis, at.origin)
	buf[i + 12] = slope.x
	buf[i + 13] = slope.y
	buf[i + 14] = lift
	buf[i + 15] = shade
	buf[i + 16] = pose.x
	buf[i + 17] = pose.y
	buf[i + 18] = pose.z
	buf[i + 19] = w
	counts[kind] = n + 1


func commit() -> void:
	for k in _here:
		var n := counts[k]
		_nodes[k].visible = n > 0
		_shades[k].visible = n > 0 and sun_shadows
		if n == 0:
			continue
		_meshes[k].visible_instance_count = n
		_meshes[k].buffer = buffers[k]
		if sun_shadows:
			_flats[k].visible_instance_count = n
			_flats[k].buffer = buffers[k]
