class_name MeshKit
extends RefCounted
## Small helpers for meshes the client builds itself.


## Colour for the corner of a mesh. Corners hold linear light, colours in
## code are written as they look on screen. Alpha passes through: it says
## what kind of paint a corner is (see prop.gdshader).
static func paint(color: Color) -> Color:
	var c := color.srgb_to_linear()
	c.a = color.a
	return c


## A primitive with one colour on every corner, moved by `offset`.
static func tinted(primitive: PrimitiveMesh, color: Color, offset: Vector3 = Vector3.ZERO) -> ArrayMesh:
	var arrays := primitive.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(verts.size())
	var lin := paint(color)
	for i in verts.size():
		verts[i] += offset
		colors[i] = lin
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Several primitives as one mesh. Each part is [primitive, transform,
## colour]; every part keeps flat faces of its own.
static func merged(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in parts:
		var primitive: PrimitiveMesh = part[0]
		var xf: Transform3D = part[1]
		var arrays := primitive.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		st.set_color(paint(part[2]))
		for i in idx:
			st.add_vertex(xf * verts[i])
	# Shading takes the face normal in the shader, but shadows and ambient
	# light need normals on the corners.
	st.generate_normals()
	return st.commit()


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func cylinder(radius: float, height: float, sides: int = 8, top_radius: float = -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = radius
	c.top_radius = radius if top_radius < 0.0 else top_radius
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return c


static func at(origin: Vector3, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), origin)


## Every mesh node below `node`.
static func mesh_nodes(node: Node, into: Array[MeshInstance3D] = []) -> Array[MeshInstance3D]:
	if node is MeshInstance3D:
		into.append(node)
	for child in node.get_children():
		mesh_nodes(child, into)
	return into


## A flat square on the ground, one unit to each side, facing up.
static func ground_quad() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


const MODEL_DIR := "res://assets/models/"


## The baked mesh of a model, or null when it is not there.
static func model_mesh(model: String) -> Mesh:
	var path := MODEL_DIR + model + ".res"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Mesh


## One of the textures that belong to a baked model: "color", "normal" or
## "orm" (see tools/assets/bake_maps.py).
static func model_texture(model: String, map: String = "color") -> Texture2D:
	return Pictures.take("models/%s_%s" % [model, map])


## A material with the textures of a baked model.
static func model_material(model: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/scenery.gdshader")
	mat.set_shader_parameter(&"colour_tex", model_texture(model, "color"))
	mat.set_shader_parameter(&"relief_tex", model_texture(model, "normal"))
	mat.set_shader_parameter(&"surface_tex", model_texture(model, "orm"))
	return mat


## First mesh found in a scene file, or null when the file does not exist.
static func mesh_from_scene(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path)
	if scene == null:
		return null
	var root := scene.instantiate()
	var found := _find_mesh(root)
	root.free()
	return found


static func _find_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for child in node.get_children():
		var m := _find_mesh(child)
		if m != null:
			return m
	return null


## Writes a transform into a MultiMesh buffer at float offset `at`.
static func put_transform(buf: PackedFloat32Array, at: int, basis: Basis, origin: Vector3) -> void:
	buf[at] = basis.x.x
	buf[at + 1] = basis.y.x
	buf[at + 2] = basis.z.x
	buf[at + 3] = origin.x
	buf[at + 4] = basis.x.y
	buf[at + 5] = basis.y.y
	buf[at + 6] = basis.z.y
	buf[at + 7] = origin.y
	buf[at + 8] = basis.x.z
	buf[at + 9] = basis.y.z
	buf[at + 10] = basis.z.z
	buf[at + 11] = origin.z
