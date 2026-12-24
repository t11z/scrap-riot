class_name ModelViewer
extends Node3D
## Shows baked models side by side under the light of the game, to check
## size, facing and paint. A red bar on the ground points to the front (+X),
## the pawn next to each model is as tall as a figure.
##
##   --view=b_press,car   --view-turn=DEGREES   --view-gang=0..3
##   --view-pitch=DEGREES --view-dist=UNITS
##   --stamp=0..1    how far the press head is down
##   --spin=RADIANS  how far the dish has turned
##
## Or all that a figure does, one clip behind the other with a few moments of
## each side by side, heading to the right:
##
##   --view=rabauke|pusher|thrower   --view-clips=aim,shoot   --view-frames=8

const SHEET_COLUMN := 2.4
const SHEET_ROW := 3.1

var clock: float = 0.0


func start(options: Dictionary) -> void:
	Stage.build(self)
	var names := String(options.get("view", "")).split(",", false)
	var turn := deg_to_rad(float(options.get("view-turn", 0.0)))
	var gang := int(options.get("view-gang", -1))
	var x := 0.0
	var widest := 0.0
	var tallest := 0.0
	var first := true
	for model_name in names:
		var figure := "res://assets/figures/%s.res" % model_name
		if ResourceLoader.exists(figure):
			var size := _sheet(load(figure), options, turn, maxi(gang, 0))
			x = size.x
			widest = size.y
			tallest = 2.0
			break
		var mesh := MeshKit.model_mesh(model_name)
		if mesh == null:
			print("viewer: no model ", model_name)
			continue
		var box := mesh.get_aabb()
		var reach := maxf(box.size.x, box.size.z) * 0.5 + 1.5
		if not first:
			x += reach
		first = false
		var mat := BuildingView.make_material(model_name)
		mat.set_shader_parameter(&"team_color", Palette.paint(gang))
		mat.set_shader_parameter(&"stamp", float(options.get("stamp", 0.0)))
		mat.set_shader_parameter(&"spin", float(options.get("spin", 0.0)))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = Vector3(x, 0, 0)
		mi.rotation.y = turn
		add_child(mi)
		print("viewer: %s size %s" % [model_name, str(box.size)])
		var bar := MeshInstance3D.new()
		bar.mesh = MeshKit.tinted(MeshKit.box(Vector3(reach + 1.0, 0.08, 0.3)), Color(0.9, 0.15, 0.1), Vector3((reach + 1.0) * 0.5, 0.04, 0))
		bar.material_override = _plain()
		bar.position = Vector3(x, 0, 0)
		add_child(bar)
		var pawn := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.45
		cap.height = 2.0
		pawn.mesh = MeshKit.tinted(cap, Color(0.95, 0.95, 0.95), Vector3(0, 1.0, 0))
		pawn.material_override = _plain()
		pawn.position = Vector3(x, 0, box.size.z * 0.5 + 1.6)
		add_child(pawn)
		x += reach
		widest = maxf(widest, box.size.z)
		tallest = maxf(tallest, box.size.y)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	ground.mesh = plane
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://client/shaders/plain.gdshader")
	var tan := Color("b98a5e")
	gm.set_shader_parameter(&"colour", Vector3(tan.r, tan.g, tan.b))
	ground.material_override = gm
	add_child(ground)

	var cam := Camera3D.new()
	cam.fov = 30.0
	var pitch := float(options.get("view-pitch", rad_to_deg(CameraRig.PITCH)))
	var look := Vector3(x * 0.5, tallest * 0.35, 0.0)
	var span := maxf(x, 6.0)
	var dist := maxf(span * 1.15 / (2.0 * tan(deg_to_rad(15.0)) * 1.78), (tallest + widest) * 1.5)
	dist = float(options.get("view-dist", dist))
	var p := deg_to_rad(pitch)
	add_child(cam)
	cam.look_at_from_position(look + Vector3(0, sin(p), cos(p)) * dist, look, Vector3.UP)
	cam.current = true


## Returns how much ground the sheet covers.
func _sheet(data: FigureData, options: Dictionary, turn: float, gang: int) -> Vector2:
	var clips: Array = data.clips.keys()
	if options.has("view-clips"):
		clips = String(options["view-clips"]).split(",", false)
	var frames := int(options.get("view-frames", 8))
	var paints := FigureCrowd.materials(data)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = data.mesh
	mm.instance_count = clips.size() * frames
	for row in clips.size():
		var c := data.clip(StringName(clips[row]))
		print("viewer: %s, %d frames" % [clips[row], int(c.y)])
		for k in frames:
			var i := row * frames + k
			var at := Vector3((float(k) + 0.5) * SHEET_COLUMN, 0.0, (float(row) - float(clips.size() - 1) * 0.5) * SHEET_ROW)
			var frame := roundf(float(k) / float(maxi(frames - 1, 1)) * (c.y - 1.0))
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn), at))
			mm.set_instance_color(i, Color(0, 0, 0, 1))
			mm.set_instance_custom_data(i, Color(c.x + frame, c.x + frame, 0.0, float(gang)))
	for paint in paints:
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = paint
		add_child(node)
	return Vector2(float(frames) * SHEET_COLUMN, float(clips.size()) * SHEET_ROW)


func _plain() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://client/shaders/prop.gdshader")
	return m


func _process(delta: float) -> void:
	clock += delta
