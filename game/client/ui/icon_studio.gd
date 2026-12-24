class_name IconStudio
extends Node
## Takes the pictures of troops and buildings that the buttons of the
## interface show: the real models, in the colour of the gang, in a small
## booth of their own. Each picture is taken once and kept as a plain
## texture, which the booth fills a moment after it was asked for; the booth
## itself, with all its buffers, is gone then.

## How far machines are turned to the camera, in degrees.
const MACHINE_TURN := -52.0
const SIZE := 192
## The booth has even light from all around instead of the yard's, and the
## sun (strength of each; see `booth` in yard_light.gdshaderinc).
const BOOTH_LIGHT := Vector3(1.9, 1.0, 0.0)
## Milliseconds of a frame that go into fetching pictures.
const FETCH := 8

var _units: UnitLayer
var _cache: Dictionary = {}
## Booths whose pictures still have to be fetched: [booth, texture, frames
## since it was opened].
var _open: Array = []


func setup(units: UnitLayer) -> void:
	_units = units


## The picture of a troop of the given kind.
func unit_icon(kind: int, gang: int) -> Texture2D:
	var key := "u%d_%d" % [kind, gang]
	if _cache.has(key):
		return _cache[key]
	var booth := _booth()
	var root: Node3D = booth.get_child(0)
	if kind != SimDefs.UNIT_BLECHKARREN and MachineLook.SPECS.has(kind) or kind == SimDefs.UNIT_ROLLBRETT:
		_frame(booth, _machine(root, kind, gang), MACHINE_TURN, 20.0)
		_cache[key] = _keep(booth)
		return _cache[key]
	var span := 3.2
	var look := Vector3(0, 1.0, 0)
	match kind:
		SimDefs.UNIT_BLECHKARREN:
			_figure(root, FigureCrowd.CART, Vector3(0.75, 0, 0), 0.0, &"", 0, gang)
			_figure(root, FigureCrowd.PUSHER, Vector3(-0.95, 0, 0), 0.0, &"push", 6, gang)
			span = 3.5
			look = Vector3(0.05, 1.0, 0)
		SimDefs.UNIT_DOSENWERFER:
			# It looks over its shoulder: both the crate and the face show.
			_figure(root, FigureCrowd.THROWER, Vector3(0.05, 0, 0.0), -1.45, &"idle", 33, gang)
			span = 2.55
			look = Vector3(-0.1, 1.05, 0)
		_:
			_figure(root, FigureCrowd.RABAUKE, Vector3(-0.3, 0, -0.62), -0.25, &"idle", 20, gang)
			_figure(root, FigureCrowd.RABAUKE, Vector3(-0.42, 0, 0.62), 0.3, &"idle", 0, gang)
			_figure(root, FigureCrowd.RABAUKE, Vector3(0.55, 0, 0.05), 0.0, &"aim", 0, gang)
			span = 3.05
			look = Vector3(0.05, 1.0, 0)
	_aim(booth, look, span, -52.0, 20.0)
	_cache[key] = _keep(booth)
	return _cache[key]


## The picture of a building, by the name of its model.
func building_icon(model: String, gang: int) -> Texture2D:
	var key := "b%s_%d" % [model, gang]
	if _cache.has(key):
		return _cache[key]
	var booth := _booth()
	var root: Node3D = booth.get_child(0)
	var mesh := MeshKit.model_mesh(model)
	var span := 10.0
	var look := Vector3(0, 3.0, 0)
	if mesh != null:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var mat := BuildingView.make_material(model)
		mat.set_shader_parameter(&"team_color", Palette.paint(gang))
		mat.set_shader_parameter(&"booth", BOOTH_LIGHT)
		node.material_override = mat
		root.add_child(node)
		var box := mesh.get_aabb()
		span = maxf(box.size.y, maxf(box.size.x, box.size.z)) * 1.08
		look = box.get_center()
	_aim(booth, look, span, -58.0, 30.0)
	_cache[key] = _keep(booth)
	return _cache[key]


## Saves every picture taken so far, for a look at them in check runs.
func dump(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for key: String in _cache:
		var tex: Texture2D = _cache[key]
		tex.get_image().save_png(dir.path_join(key + ".png"))
	print("icons saved: ", dir, " ", _cache.size())


# --- The booth -------------------------------------------------------------------

## The texture a booth will fill. It is empty until then.
func _keep(booth: SubViewport) -> ImageTexture:
	var empty := Image.create(booth.size.x, booth.size.y, true, Image.FORMAT_RGBA8)
	var out := ImageTexture.create_from_image(empty)
	_open.append([booth, out, 0])
	return out


func _process(_delta: float) -> void:
	if _open.is_empty():
		return
	var until := Time.get_ticks_msec() + FETCH
	for it: Array in _open:
		it[2] = int(it[2]) + 1
	# A booth is drawn at the end of the frame it was opened in.
	while not _open.is_empty() and int(_open[0][2]) > 2 and Time.get_ticks_msec() <= until:
		var it: Array = _open.pop_front()
		var booth: SubViewport = it[0]
		var picture := booth.get_texture().get_image()
		if picture != null and not picture.is_empty():
			picture.convert(Image.FORMAT_RGBA8)
			picture.fix_alpha_edges()
			picture.generate_mipmaps()
			(it[1] as ImageTexture).set_image(picture)
		booth.queue_free()


## All pictures have been fetched.
func is_done() -> bool:
	return _open.is_empty()


## An empty picture with its own world. The light is the yard's, which the
## materials work out themselves, made brighter by BOOTH_LIGHT.
func _booth() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var root := Node3D.new()
	vp.add_child(root)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.5
	cam.far = 200.0
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam.environment = env
	vp.add_child(cam)
	add_child(vp)
	return vp


## Turns the subject to the camera and frames it. The camera stands in the
## south like the one of the game, so the light falls the same way.
func _aim(booth: SubViewport, look: Vector3, span: float, turn_degrees: float, pitch_degrees: float) -> void:
	var root: Node3D = booth.get_child(0)
	root.rotation.y = deg_to_rad(turn_degrees)
	var cam: Camera3D = booth.get_child(1)
	cam.size = span
	var pitch := deg_to_rad(pitch_degrees)
	var target := root.transform * look
	cam.look_at_from_position(target + Vector3(0.0, sin(pitch), cos(pitch)) * 60.0, target, Vector3.UP)


## A troop on wheels or a building with its crew and loose parts, as it
## stands in the yard (see MachineLook). Returns the room it takes.
func _machine(root: Node3D, kind: int, gang: int) -> AABB:
	var room := AABB()
	if kind == SimDefs.UNIT_ROLLBRETT:
		for at: Vector3 in [Vector3(0.75, 0, 0.1), Vector3(-0.55, 0, 0.8), Vector3(-0.75, 0, -0.75)]:
			_figure(root, FigureCrowd.ROLLER, at, 0.0, &"ride", int(at.x * 10.0) + 12, gang)
		return AABB(Vector3(-1.5, 0.0, -1.35), Vector3(3.1, 2.1, 2.8))
	var spec: Dictionary = MachineLook.SPECS[kind]
	# Each part with its place; the first one is the machine itself.
	var parts: Array = [[int(spec["fig"]), Transform3D.IDENTITY]]
	# What the sign of the gang stands on.
	var on := Transform3D.IDENTITY
	match kind:
		SimDefs.UNIT_MAGNETKRAN:
			parts.append([FigureCrowd.MAGNET, Transform3D(Basis.IDENTITY, MachineLook.BOOM)])
		SimDefs.UNIT_KATAPULT:
			var arm := MachineLook._arm_at(MachineLook.ARM_LOADED)
			parts.append([FigureCrowd.ARM, arm])
			parts.append([FigureCrowd.WASHER, arm * Transform3D(Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)), MachineLook.TUB)])
		SimDefs.UNIT_TOASTERTURM:
			on = Transform3D(Basis.IDENTITY, Vector3(0, MachineLook.TOWER_TOP, 0))
			parts.append([FigureCrowd.TOASTER, on])
	# It looks at the camera, as it does in the yard.
	var looks := Basis(Vector3.UP, deg_to_rad(-MACHINE_TURN)) * MachineLook.SIGN_LOOKS
	parts.append([FigureCrowd.mascot(gang), MachineLook.sign_place(spec, on, looks)])
	for part: Array in parts:
		var data := _units.figure_data(part[0])
		var where: Transform3D = part[1]
		_part(root, part[0], where, Color(0, 0, 0, float(gang)))
		var own := where * data.mesh.get_aabb()
		room = own if room.size == Vector3.ZERO else room.merge(own)
	for who: Array in spec["crew"]:
		_figure(root, who[0], who[1], 0.0, who[2], 8, gang)
	return room


## Turns a subject to the camera so that the room it takes fills the picture.
func _frame(booth: SubViewport, room: AABB, turn_degrees: float, pitch_degrees: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(turn_degrees))
	var pitch := deg_to_rad(pitch_degrees)
	var up := Vector3(0.0, cos(pitch), -sin(pitch))
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for i in 8:
		var p := turn * room.get_endpoint(i)
		var seen := Vector2(p.x, p.dot(up))
		low = low.min(seen)
		high = high.max(seen)
	var middle := room.get_center()
	var off := (low + high) * 0.5 - Vector2((turn * middle).x, (turn * middle).dot(up))
	# The picture may be narrower than the box around it: its corners are air.
	_aim(booth, middle + turn.inverse() * (Vector3.RIGHT * off.x + up * off.y), maxf(high.x - low.x, high.y - low.y) * 0.94, turn_degrees, pitch_degrees)


## One figure, standing still in one of its clips, so many fifteenths of a
## second after the clip began.
func _figure(root: Node3D, fig: int, at: Vector3, yaw: float, clip: StringName, when: int, gang: int) -> void:
	var row := FigureCrowd.of(fig, gang)
	var data := _units.figure_data(row)
	var c := data.clip(clip)
	var frame := roundi(float(when) / 15.0 * data.rate(clip))
	var first := c.x + float(clampi(frame, 0, maxi(int(c.y) - 1, 0)))
	_part(root, row, Transform3D(Basis(Vector3.UP, -yaw), at), Color(first, first, 0.0, float(gang)))


func _part(root: Node3D, fig: int, where: Transform3D, pose: Color) -> void:
	var data := _units.figure_data(fig)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = data.mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, where)
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, pose)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	var mat := _units.crowd.material(fig).duplicate() as ShaderMaterial
	mat.set_shader_parameter(&"booth", BOOTH_LIGHT)
	node.material_override = mat
	root.add_child(node)
