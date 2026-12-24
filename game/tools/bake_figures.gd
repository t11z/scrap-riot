extends SceneTree
## Bakes the animal figures for the crowd renderer.
##
##   blender -b --python-exit-code 1 -P tools/assets/bake_gear.py
##   godot --headless --path game --quit-after 3 --script res://tools/bake_figures.gd [-- --quick]
##   godot --headless --path game --quit-after 3 --script res://tools/bake_figures.gd -- --analyze
##
## Reads the rigged models of the four animals and their clips from
## assets/meshy/ next to the project and the gear and colours the first
## command prepared, poses the skeletons on the CPU and writes one FigureData
## per animal and kind of figure to res://assets/figures/ANIMAL/: a mesh, an
## image that holds the place of every corner in every frame, and one with
## the way it faces there and how much of the light around still reaches it
## between arms, tail and gear.
## Machines (MACHINES) have no clips: they are taken from the models that
## tools/bake_models.gd wrote, and their wheels are cut out so that the shader
## can turn them. Loose things (THINGS) come from the sets of gear.
## `--only=NAME` bakes one of them (`--only=crow/rabauke`), and
## `--only=crow|machines|things|mascots` all of a sort. `--only=colour` makes only
## the picture with the colours. Each of these can run beside the others.
## `--quick` works the light out roughly, for trying how gear sits.
## `--analyze` only prints how the bones move in each clip, to pick the
## parts worth baking.

const SRC := "../assets/meshy"
const PREPARED := "../build/bake/figures"
const OUT := "res://assets/figures"
const TARGET_HEIGHT := 2.0
const FPS := 15.0
const MAX_WIDTH := 4096
const HIPS := "mixamorig_Hips"
const HEAD := "mixamorig_Head"
## Lighter meshes for small figures are kept as long as they stray no
## further than this from the full shape, and those for shadows no further
## than that. A figure is two units tall. Both are what the simplifier
## fears, not what it does: the shapes stay much closer.
const MAX_OFF := 0.13
const MAX_OFF_FLAT := 0.4
## How far something may be from a spot and still take light from it, and
## how much of the light the ground takes.
const REACH := 1.1
const GROUND_SHUTS := 0.55

## The animals: where their colours are in the picture (the upper left corner
## of their part, see ANIMALS in tools/assets/bake_gear.py), and how their
## things sit on them other than on the raccoon, which FIGURES is made for:
## `hat` moves what is on the head, `hat_size` scales it, and `load` moves
## what is on the back.
const ANIMALS := {
	"raccoon": {"at": Vector2(0.0, 0.0)},
	"crow": {"at": Vector2(0.5, 0.0), "hat": Vector3(-0.02, 0.0, 0.0), "hat_size": 0.97, "load": Vector3(-0.03, 0.0, 0.0)},
	"rat": {"at": Vector2(0.75, 0.0), "hat": Vector3(0.07, 0.03, 0.0), "hat_size": 0.97, "load": Vector3(0.09, 0.0, 0.0)},
	"opossum": {"at": Vector2(0.5, 0.5), "hat": Vector3(0.03, 0.0, 0.0), "hat_size": 0.92, "load": Vector3(-0.01, 0.0, 0.0)},
}
const PART := Vector2(0.25, 0.5)
## Places are kept in steps of this, a two hundredth of what one sees: the
## rest would only make the files larger.
const STEP := 1.0 / 256.0

## Clips of the source files by the name the bake uses for them. Every animal
## has the same files.
const SOURCES := {
	&"idle": ["%s_a1_anims/animation.glb", "Idle"],
	&"aim": ["%s_a1_anims/animation.glb", "Archery_Aim_with_Lateral_Scan"],
	&"throw": ["%s_a1_anims/animation.glb", "Over_Shoulder_Throw"],
	&"cheer": ["%s_a1_anims/animation.glb", "Cheer_with_Both_Hands_Up"],
	&"push": ["%s_a1_anims/animation.glb", "Push_and_Walk_Forward"],
	&"fall": ["%s_a1_anims/animation.glb", "Fall1"],
	&"run": ["%s_a1_rig/running.glb", "Running"],
	&"stance": ["%s_a1_m2/animation.glb", "Combat_Stance"],
	&"sit": ["%s_a1_m2/animation.glb", "Chair_Sit_Idle_M"],
	&"sit_cheer": ["%s_a1_m2/animation.glb", "Sit_Cheer_with_Left_Hand"],
	&"pull": ["%s_a1_m2/animation.glb", "Pull_Radish"],
	&"axe": ["%s_a1_m2/animation.glb", "Axe_Spin_Attack"],
}

## Parts of the source clips, as the game plays them.
##   from, to   seconds in the source clip; to < from plays it backwards
##   speed      how much faster than the source it plays
##   rate       frames a second, for slow clips that need fewer than FPS
##   turn       degrees around the vertical axis, to make it look ahead
##   look       how much of the way neck and head turn on from the source
##              until the face looks ahead as well (0 to 1)
##   centre     true: the hips sit in the origin, for figures in the air
##   pong       true: plays to the end and back again
const CLIPS := {
	&"idle": {"src": &"idle", "from": 0.0, "to": 4.0, "loop": true, "rate": 7.5},
	&"run": {"src": &"run", "from": 0.0, "to": -1.0, "loop": true, "speed": 1.15},
	# The archer's stance is the slingshot stance: arm stretched at the target.
	&"aim": {"src": &"aim", "from": 0.3, "to": 0.5, "loop": true, "turn": -90.0, "look": 0.85},
	# After a shot the arms drop and draw again.
	&"shoot": {"src": &"aim", "from": 3.4, "to": 4.6, "loop": false, "turn": -90.0, "speed": 1.6, "look": 0.85},
	&"throw": {"src": &"throw", "from": 3.1, "to": 3.75, "loop": false, "turn": 180.0},
	&"push": {"src": &"push", "from": 2.0, "to": 3.6, "loop": true, "speed": 3.0},
	&"cheer": {"src": &"cheer", "from": 0.2, "to": 1.4, "loop": true},
	&"fall": {"src": &"fall", "from": 1.2, "to": 2.3, "loop": true, "speed": 1.4, "centre": true},
	# Side on to where the board rolls, the face ahead.
	&"ride": {"src": &"stance", "from": 0.0, "to": -1.0, "loop": true, "turn": 90.0, "look": 0.8},
	# Once around with the mop, on the board.
	&"mop": {"src": &"axe", "from": 0.3, "to": 1.5, "loop": false, "turn": 60.0, "speed": 1.9},
	&"sit": {"src": &"sit", "from": 0.0, "to": 1.3, "loop": true, "rate": 10.0, "pong": true},
	&"sit_cheer": {"src": &"sit_cheer", "from": 0.0, "to": -1.0, "loop": true, "rate": 10.0, "speed": 1.3},
	# Both hands on a winch, up and down.
	&"crank": {"src": &"pull", "from": 2.6, "to": 3.5, "loop": true, "speed": 2.2, "pong": true},
}

## What each figure is made of: its clips and its gear.
## Gear (see tools/assets/bake_gear.py) is placed where a bone is in one
## pose, in the axes of the game (x ahead, y up, z to the right), and follows
## that bone from then on.
## With "bone": "" it stands still in the figure instead, `offset` away from
## its foot, and `falls` says where it is while the figure flies. Such gear
## comes last. `lift` raises the animal, for what it stands on.
##   pose    [clip of CLIPS, seconds into the source]
##   offset  from the bone, in world units
##   turn    euler angles in degrees
const FIGURES := {
	"rabauke": {
		"clips": [&"idle", &"run", &"aim", &"shoot", &"cheer", &"fall"],
		"gear": [
			{"model": "slingshot", "bone": "mixamorig_LeftHand", "pose": [&"aim", 0.4],
				"offset": Vector3(0.10, -0.02, 0.0), "turn": Vector3(0, 0, 0), "scale": 1.0},
			# Back to front and askew, as ruffians wear it.
			{"model": "cap", "bone": "mixamorig_Head", "pose": [&"idle", 0.0],
				"offset": Vector3(-0.02, 0.36, 0.03), "turn": Vector3(0, 160, 6), "scale": 1.0},
		],
	},
	"pusher": {
		"clips": [&"idle", &"push", &"cheer", &"fall"],
		"gear": [
			{"model": "pot", "bone": "mixamorig_Head", "pose": [&"idle", 0.0],
				"offset": Vector3(-0.02, 0.34, 0.03), "turn": Vector3(0, 12, 8), "scale": 1.0},
		],
	},
	"thrower": {
		"clips": [&"idle", &"run", &"throw", &"cheer", &"fall"],
		"gear": [
			{"model": "crate", "bone": "mixamorig_Spine2", "pose": [&"idle", 0.0],
				"offset": Vector3(-0.16, 0.0, 0.0), "turn": Vector3(0, 0, 0), "scale": 1.0},
		],
	},
	# On a skateboard, with a mop for a lance.
	"roller": {
		"clips": [&"ride", &"mop", &"cheer", &"fall"],
		"lift": 0.44,
		"gear": [
			{"model": "helmet", "bone": "mixamorig_Head", "pose": [&"idle", 0.0],
				"offset": Vector3(0.0, 0.36, 0.03), "turn": Vector3(0, 0, 0), "scale": 1.0},
			{"model": "mop", "bone": "mixamorig_RightHand", "pose": [&"ride", 0.0],
				"offset": Vector3(0.0, 0.0, 0.0), "turn": Vector3(0, 0, 24), "scale": 1.0},
			{"model": "board", "bone": "", "offset": Vector3.ZERO, "falls": Vector3(-0.2, -1.1, 0.5)},
		],
	},
	# In a seat, for the buggy and the crane.
	"driver": {
		"clips": [&"sit", &"sit_cheer", &"fall"],
		"gear": [
			{"model": "aviator", "bone": "mixamorig_Head", "pose": [&"idle", 0.0],
				"offset": Vector3(-0.02, 0.34, 0.03), "turn": Vector3(0, 0, 0), "scale": 1.0},
		],
	},
	# On foot, for the catapult and the jammer.
	"hand": {
		"clips": [&"idle", &"push", &"crank", &"cheer", &"fall"],
		"gear": [
			{"model": "visor", "bone": "mixamorig_Head", "pose": [&"idle", 0.0],
				"offset": Vector3(-0.02, 0.18, 0.03), "turn": Vector3(0, 0, 0), "scale": 1.0},
		],
	},
}

## Machines: models of tools/bake_models.gd that have no clips, but parts
## that turn around an axle. A part is what lies in a pipe around the axle:
##   at      a place on the axle
##   along   its direction
##   r       how far from it
##   from, to   between which places along it; `both` takes the mirrored
##           stretch as well (a pair of wheels)
##   drive   which of the three values that the view hands over turns it
const MACHINES := {
	"cart": {"height": 1.6},
	"buggy": {"height": 2.0, "parts": [
		{"at": Vector3(-1.17, 0.457, 0), "along": Vector3.BACK, "r": 0.475, "from": 0.8, "to": 1.3, "both": true, "drive": 0},
		{"at": Vector3(1.225, 0.457, 0), "along": Vector3.BACK, "r": 0.475, "from": 0.8, "to": 1.3, "both": true, "drive": 0},
	]},
	"jammer": {"height": 3.4, "parts": [
		{"at": Vector3(-1.10, 0.386, 0), "along": Vector3.BACK, "r": 0.41, "from": 0.6, "to": 1.3, "both": true, "drive": 0},
		{"at": Vector3(1.215, 0.386, 0), "along": Vector3.BACK, "r": 0.41, "from": 0.6, "to": 1.3, "both": true, "drive": 0},
	]},
	"crane": {"height": 3.0, "parts": [
		{"at": Vector3(-2.286, 0.586, 0), "along": Vector3.BACK, "r": 0.60, "from": 0.78, "to": 1.5, "both": true, "drive": 0},
		{"at": Vector3(-1.07, 0.586, 0), "along": Vector3.BACK, "r": 0.60, "from": 0.78, "to": 1.5, "both": true, "drive": 0},
		{"at": Vector3(1.40, 0.586, 0), "along": Vector3.BACK, "r": 0.60, "from": 0.78, "to": 1.5, "both": true, "drive": 0},
	]},
	"catapult": {"height": 2.5, "parts": [
		{"at": Vector3(-1.114, 0.41, 0), "along": Vector3.BACK, "r": 0.44, "from": 0.9, "to": 1.3, "both": true, "drive": 0},
		{"at": Vector3(1.157, 0.41, 0), "along": Vector3.BACK, "r": 0.44, "from": 0.9, "to": 1.3, "both": true, "drive": 0},
		# The drum of the winch.
		{"at": Vector3(-1.41, 1.01, 0), "along": Vector3.BACK, "r": 0.40, "from": 0.0, "to": 0.42, "both": true, "drive": 1},
	]},
	"drone": {"height": 1.6, "rotors": [
		{"at": Vector3(-0.72, 1.44, -1.0), "way": 1.0},
		{"at": Vector3(0.95, 1.22, -0.71), "way": -1.0},
		{"at": Vector3(-0.94, 1.44, 1.3), "way": -1.0},
		{"at": Vector3(0.78, 1.22, 1.32), "way": 1.0},
	]},
	"toaster": {"height": 1.4},
	"tower": {"height": 2.4},
	"barricade": {"height": 2.1},
}

## `rotors` are built here, on top of the motors of the drone:
##   at      the middle of the hub
##   way     which way it turns
const ROTOR_BLADES := 3
const ROTOR_LONG := 0.68
const BLADE_PAINT := Color(0.86, 0.68, 0.22)

## Loose things of the same picture as the figures, from the sets of gear.
## The rope is built here: a metre long, hanging down.
const THINGS: Array[String] = ["washer", "toast", "magnet", "arm", "bolt", "rope",
	"mascot_raccoon", "mascot_crow", "mascot_rat", "mascot_opossum"]
const ROPE_PAINT := Color(0.24, 0.20, 0.17)


## One loaded source file: its skeleton, its skinned mesh and its clips.
class Source:
	var root: Node3D
	var skeleton: Skeleton3D
	var player: AnimationPlayer
	var to_root: Transform3D
	var verts: PackedVector3Array
	var normals: PackedVector3Array
	var bones: PackedInt32Array
	var weights: PackedFloat32Array
	var per: int = 4
	var binds: Array[Transform3D] = []
	var bind_bone: PackedInt32Array = PackedInt32Array()
	## Pose of every bone in the space of the skeleton, as _pose left it.
	var globals: Array[Transform3D] = []
	var mesh: Mesh


## A stretch of the animation as the bake works on it: the places and the
## ways of all columns, one array per frame.
class Rows:
	var places: Array[PackedVector3Array] = []
	var ways: Array[PackedVector3Array] = []
	## Whether the figure stands on the ground in a frame.
	var grounded: Array[bool] = []


var _sources: Dictionary = {}
## The animal at work.
var _animal := "raccoon"
var _gear: Dictionary = {}
var _failed := false
## For the threads that work out the light: the frames, the columns of all
## triangles, the rays, and what comes out for each frame.
var _rows: Rows = null
var _soup := PackedInt32Array()
var _rays := PackedVector3Array()
var _open: Array = []


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("--analyze"):
		for key: StringName in SOURCES:
			_analyze(key)
		_analyze_faces()
		quit(0)
		return
	for animal: String in ANIMALS:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.path_join(animal)))
	_rays = _bundle(16 if OS.get_cmdline_user_args().has("--quick") else 72)
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	if only in ["", "colour"]:
		_bake_colours()
	for animal: String in ANIMALS:
		_animal = animal
		for fig_name: String in FIGURES:
			if only in ["", animal, animal + "/" + fig_name]:
				_bake(fig_name, FIGURES[fig_name])
	for model: String in MACHINES:
		if only == "" or only == "machines" or only == model:
			_bake_machine(model, MACHINES[model])
	for thing in THINGS:
		if only in ["", "things", thing] or (only == "mascots" and thing.begins_with("mascot")):
			_bake_thing(thing)
	print("RESULT: %s" % ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


func _fail(what: String) -> void:
	print("ERROR: ", what)
	_failed = true


# --- Reading the sources ----------------------------------------------------------

func _source(file: String) -> Source:
	if _sources.has(file):
		return _sources[file]
	var path := ProjectSettings.globalize_path("res://").path_join(SRC).path_join(file)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		_fail("cannot read %s" % path)
		return null
	var s := Source.new()
	s.root = doc.generate_scene(state)
	get_root().add_child(s.root)
	s.skeleton = _find(s.root, "Skeleton3D")
	s.player = _find(s.root, "AnimationPlayer")
	var mesh_instance: MeshInstance3D = null
	if s.skeleton != null:
		for child in s.skeleton.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).skin != null:
				mesh_instance = child
	if mesh_instance == null or s.player == null:
		_fail("%s has no skinned mesh with clips" % file)
		return null
	s.mesh = mesh_instance.mesh
	var arrays := s.mesh.surface_get_arrays(0)
	s.verts = arrays[Mesh.ARRAY_VERTEX]
	s.normals = arrays[Mesh.ARRAY_NORMAL]
	s.bones = arrays[Mesh.ARRAY_BONES]
	s.weights = arrays[Mesh.ARRAY_WEIGHTS]
	s.per = s.bones.size() / s.verts.size()
	# Skinned corners come out in the space of the skeleton.
	s.to_root = _to_root(s.skeleton, s.root)
	var skin := mesh_instance.skin
	for i in skin.get_bind_count():
		s.binds.append(skin.get_bind_pose(i))
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = s.skeleton.find_bone(skin.get_bind_name(i))
		s.bind_bone.append(bone)
	_sources[file] = s
	return s


func _find(node: Node, type: String) -> Node:
	if node.is_class(type):
		return node
	for child in node.get_children():
		var found := _find(child, type)
		if found != null:
			return found
	return null


func _to_root(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func _clip_source(src_key: StringName) -> Source:
	var src: Array = SOURCES[src_key]
	return _source(String(src[0]) % _animal)


func _clip_anim(src_key: StringName) -> Animation:
	var src: Array = SOURCES[src_key]
	var s := _source(String(src[0]) % _animal)
	if s == null:
		return null
	var anim := s.player.get_animation(src[1])
	if anim == null:
		_fail("no clip %s in %s" % [src[1], src[0]])
	return anim


# --- Posing -------------------------------------------------------------------------

## Puts the skeleton into the pose of a clip at a time.
func _pose(s: Source, anim: Animation, t: float) -> void:
	s.skeleton.reset_bone_poses()
	if anim != null:
		for track in anim.get_track_count():
			var path := anim.track_get_path(track)
			if path.get_subname_count() == 0:
				continue
			var bone := s.skeleton.find_bone(path.get_subname(0))
			if bone < 0:
				continue
			match anim.track_get_type(track):
				Animation.TYPE_POSITION_3D:
					s.skeleton.set_bone_pose_position(bone, anim.position_track_interpolate(track, t))
				Animation.TYPE_ROTATION_3D:
					s.skeleton.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(track, t))
				Animation.TYPE_SCALE_3D:
					s.skeleton.set_bone_pose_scale(bone, anim.scale_track_interpolate(track, t))
	# The engine walks the bones down from their parents only between
	# frames, which a bake does not have.
	var n := s.skeleton.get_bone_count()
	s.globals.resize(n)
	var done := PackedByteArray()
	done.resize(n)
	for b in n:
		_global_of(s, b, done)


func _global_of(s: Source, bone: int, done: PackedByteArray) -> Transform3D:
	if done[bone] == 1:
		return s.globals[bone]
	var parent := s.skeleton.get_bone_parent(bone)
	var local := s.skeleton.get_bone_pose(bone)
	var g := local if parent < 0 else _global_of(s, parent, done) * local
	s.globals[bone] = g
	done[bone] = 1
	return g


## Which way the face looks, in the space of the scene root. Models look
## along +z while nothing is posed.
func _face(s: Source) -> Vector3:
	var head := s.skeleton.find_bone(HEAD)
	var rest := s.skeleton.get_bone_global_rest(head).basis
	return (s.to_root.basis * (s.globals[head].basis * rest.inverse()) * s.to_root.basis.inverse() * Vector3.BACK).normalized()


## Degrees around the vertical by which the face looks past what is ahead in
## the clip.
func _face_off(s: Source, clip: Dictionary) -> float:
	var face := _face(s).rotated(Vector3.UP, deg_to_rad(float(clip.get("turn", 0.0))))
	return rad_to_deg(Vector3.BACK.signed_angle_to(Vector3(face.x, 0.0, face.z).normalized(), Vector3.UP))


## Poses a figure as a clip of the game wants it at a time of its source.
func _pose_clip(s: Source, clip: Dictionary, t: float) -> void:
	_pose(s, _clip_anim(clip["src"]), t)
	var look: float = clip.get("look", 0.0)
	if look <= 0.0:
		return
	var off := deg_to_rad(_face_off(s, clip)) * look
	_swing(s, "mixamorig_Neck", -off * 0.45)
	_swing(s, HEAD, -off * 0.55)


## Turns a bone and all that hangs on it around the vertical through it.
func _swing(s: Source, bone_name: String, angle: float) -> void:
	var bone := s.skeleton.find_bone(bone_name)
	if bone < 0:
		_fail("no bone called %s" % bone_name)
		return
	var pivot := (s.to_root * s.globals[bone]).origin
	var around := s.to_root.affine_inverse() * Transform3D(Basis.IDENTITY, pivot) * Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, -pivot) * s.to_root
	for b in s.globals.size():
		var up := b
		while up >= 0 and up != bone:
			up = s.skeleton.get_bone_parent(up)
		if up == bone:
			s.globals[b] = around * s.globals[b]


## A bone in the space of the scene root.
func _bone(s: Source, bone_name: String) -> Transform3D:
	return s.to_root * s.globals[s.skeleton.find_bone(bone_name)]


## Places and ways of the columns in the space of the scene root: first the
## body, then the gear, which hangs on bones.
func _skin(s: Source, first_of_column: PackedInt32Array, gear: Array[Dictionary]) -> Array[PackedVector3Array]:
	var mats: Array[Transform3D] = []
	for i in s.binds.size():
		mats.append(s.to_root * s.globals[s.bind_bone[i]] * s.binds[i])
	var places := PackedVector3Array()
	var ways := PackedVector3Array()
	places.resize(first_of_column.size())
	ways.resize(first_of_column.size())
	for c in first_of_column.size():
		var i := first_of_column[c]
		var v := s.verts[i]
		var n := s.normals[i]
		var p := Vector3.ZERO
		var d := Vector3.ZERO
		var sum := 0.0
		for k in s.per:
			var w := s.weights[i * s.per + k]
			if w <= 0.0:
				continue
			var m := mats[s.bones[i * s.per + k]]
			p += (m * v) * w
			d += (m.basis * n) * w
			sum += w
		places[c] = p / sum
		ways[c] = d.normalized()
	for g in gear:
		var b := _bone(s, g["bone"])
		var at: PackedVector3Array = g["places"]
		var way: PackedVector3Array = g["ways"]
		for i in at.size():
			places.append(b * at[i])
			ways.append((b.basis * way[i]).normalized())
	return [places, ways]


func _analyze(key: StringName) -> void:
	var s := _clip_source(key)
	var anim := _clip_anim(key)
	if s == null or anim == null:
		return
	print("== %s (%s, %.2f s)" % [key, SOURCES[key][1], anim.length])
	print("   t     hips x/y/z          right hand - hips     left hand - hips      feet y (l, r)   head-hips")
	var t := 0.0
	while t <= anim.length + 0.001:
		_pose(s, anim, t)
		var hips := _bone(s, HIPS).origin
		var rh := _bone(s, "mixamorig_RightHand").origin - hips
		var lh := _bone(s, "mixamorig_LeftHand").origin - hips
		var lf := _bone(s, "mixamorig_LeftFoot").origin
		var rf := _bone(s, "mixamorig_RightFoot").origin
		var head := _bone(s, "mixamorig_Head").origin - hips
		print("  %4.2f  %6.2f %5.2f %6.2f   %5.2f %5.2f %5.2f   %5.2f %5.2f %5.2f   %5.2f %5.2f   %5.2f %5.2f %5.2f" % [
			t, hips.x, hips.y, hips.z, rh.x, rh.y, rh.z, lh.x, lh.y, lh.z, lf.y, rf.y, head.x, head.y, head.z])
		t += 0.1 if anim.length < 2.0 else 0.2


func _analyze_faces() -> void:
	print("== Face off straight ahead, in degrees, through each clip")
	for clip_name: StringName in CLIPS:
		var c: Dictionary = CLIPS[clip_name]
		var s := _clip_source(c["src"])
		var anim := _clip_anim(c["src"])
		if s == null or anim == null:
			return
		var to: float = c["to"] if float(c["to"]) >= 0.0 else anim.length
		var line := ""
		for i in 9:
			_pose_clip(s, c, lerpf(c["from"], to, float(i) / 8.0))
			line += " %6.1f (%5.1f)" % [_face_off(s, c), rad_to_deg(asin(clampf(_face(s).y, -1.0, 1.0)))]
		print("  %-6s %s" % [clip_name, line])


# --- Baking -------------------------------------------------------------------------

## The colours of the animals and their gear, one picture for all figures.
func _bake_colours() -> void:
	var from := ProjectSettings.globalize_path("res://").path_join(PREPARED).path_join("color.png")
	var img := Image.load_from_file(from)
	if img == null:
		_fail("cannot read %s, run tools/assets/bake_gear.py first" % from)
		return
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_SRGB)
	var tex := PortableCompressedTexture2D.new()
	# Outside the editor the packed picture is dropped after upload unless
	# asked for, and then there is nothing to save.
	tex.keep_compressed_buffer = true
	tex.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_BPTC)
	var path := OUT + "/colour.res"
	if ResourceSaver.save(tex, path, ResourceSaver.FLAG_COMPRESS) != OK:
		_fail("cannot save %s" % path)


## A piece of gear as the arrays of its mesh, or an empty array.
func _gear_arrays(piece: String) -> Array:
	if _gear.is_empty():
		var path := ProjectSettings.globalize_path("res://").path_join(PREPARED).path_join("gear.glb")
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) != OK:
			_fail("cannot read %s, run tools/assets/bake_gear.py first" % path)
			return []
		var root := doc.generate_scene(state)
		for node in MeshKit.mesh_nodes(root):
			var arrays := node.mesh.surface_get_arrays(0)
			var xf := _to_root(node, root)
			var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var way: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in at.size():
				at[i] = xf * at[i]
				way[i] = (xf.basis * way[i]).normalized()
			arrays[Mesh.ARRAY_VERTEX] = at
			arrays[Mesh.ARRAY_NORMAL] = way
			_gear[String(node.name)] = arrays
		root.free()
	if not _gear.has(piece):
		_fail("no gear called %s" % piece)
		return []
	return _gear[piece]


## Rays spread over the half of the sky a surface sees along +z, more of
## them where light counts more.
func _bundle(count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in count:
		var r := sqrt((float(i) + 0.5) / float(count))
		var a := float(i) * PI * (1.0 + sqrt(5.0))
		out.append(Vector3(r * cos(a), r * sin(a), sqrt(maxf(0.0, 1.0 - r * r))))
	return out


## How much of the light around reaches each column in one frame. Runs in
## threads, one frame each.
func _light_up(frame: int) -> void:
	var places := _rows.places[frame]
	var ways := _rows.ways[frame]
	var grounded := _rows.grounded[frame]
	var soup := PackedVector3Array()
	soup.resize(_soup.size())
	for i in _soup.size():
		soup[i] = places[_soup[i]]
	var solid := TriangleMesh.new()
	solid.create_from_faces(soup)
	var out := PackedFloat32Array()
	out.resize(places.size())
	for c in places.size():
		var n := ways[c]
		var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(n)
		var from := places[c] + n * 0.02
		var shut := 0.0
		for ray in _rays:
			var d := side * ray.x + up * ray.y + n * ray.z
			var hit := solid.intersect_segment(from, from + d * REACH)
			if not hit.is_empty():
				var far := from.distance_to(hit["position"]) / REACH
				shut += 1.0 - far * far
			elif grounded and d.y < 0.0:
				var far := maxf(from.y, 0.0) / -d.y / REACH
				if far < 1.0:
					shut += GROUND_SHUTS * (1.0 - far * far)
		out[c] = 1.0 - shut / float(_rays.size())
	_open[frame] = out


func _bake(fig_name: String, spec: Dictionary) -> void:
	var base := _clip_source(&"idle")
	if base == null:
		return
	var arrays := base.mesh.surface_get_arrays(0)
	var animal: Dictionary = ANIMALS[_animal]
	var uvs := PackedVector2Array()
	for uv in (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array):
		uvs.append((animal["at"] as Vector2) + Vector2(fposmod(uv.x, 1.0), uv.y) * PART)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var count := base.verts.size()

	# Corners that share a place, a way and a skinning move together: they
	# share a column of the animation images.
	var column_of := PackedInt32Array()
	column_of.resize(count)
	var first_of_column := PackedInt32Array()
	var seen := {}
	for i in count:
		var v := base.verts[i]
		var n := base.normals[i]
		var key := "%d,%d,%d,%d,%d,%d" % [roundi(v.x * 20000.0), roundi(v.y * 20000.0), roundi(v.z * 20000.0),
				roundi(n.x * 50.0), roundi(n.y * 50.0), roundi(n.z * 50.0)]
		for k in base.per:
			key += ",%d:%d" % [base.bones[i * base.per + k], roundi(base.weights[i * base.per + k] * 200.0)]
		if not seen.has(key):
			seen[key] = first_of_column.size()
			first_of_column.append(i)
		column_of[i] = seen[key]
	var body_width := first_of_column.size()

	# The size of the figure comes from its rest pose.
	_pose(base, null, 0.0)
	var rest := _skin(base, first_of_column, [])[0]
	var low := INF
	var high := -INF
	for p in rest:
		low = minf(low, p.y)
		high = maxf(high, p.y)
	var scale := TARGET_HEIGHT / (high - low)
	# Models look along +z, the game along +x.
	var fix := Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * scale), Vector3(0, -low * scale, 0))

	# Gear is rigid: every corner of it follows one bone.
	var gear: Array[Dictionary] = []
	var gear_flags := PackedFloat32Array()
	gear_flags.resize(count)
	var width := body_width
	var rooted: Array[Dictionary] = []
	for g: Dictionary in spec["gear"]:
		var ga := _gear_arrays(g["model"])
		if ga.is_empty():
			continue
		if g["bone"] == "":
			var single := _add_gear(ga, Transform3D.IDENTITY, width, column_of, uvs, gear_flags, indices)
			width += single[0].size()
			rooted.append({"places": single[0], "ways": single[1], "at": g["offset"], "falls": g["falls"]})
			continue
		var pose: Array = g["pose"]
		var clip: Dictionary = CLIPS[pose[0]]
		var s := _clip_source(clip["src"])
		_pose_clip(s, clip, float(pose[1]))
		var bone := _bone(s, g["bone"])
		var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(float(clip.get("turn", 0.0)))), Vector3.ZERO)
		var to_game := turn * Transform3D(fix.basis, Vector3.ZERO)
		var rot: Vector3 = g["turn"]
		var at: Vector3 = to_game * bone.origin + (g["offset"] as Vector3)
		var size := float(g["scale"])
		if g["bone"] == HEAD:
			at += animal.get("hat", Vector3.ZERO)
			size *= float(animal.get("hat_size", 1.0))
		elif g["bone"] == "mixamorig_Spine2":
			at += animal.get("load", Vector3.ZERO)
		var placed := Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z))).scaled(Vector3.ONE * size), at)
		var to_bone := bone.affine_inverse() * to_game.affine_inverse() * placed
		var hung := _add_gear(ga, to_bone, width, column_of, uvs, gear_flags, indices)
		width += hung[0].size()
		gear.append({"bone": g["bone"], "places": hung[0], "ways": hung[1]})
	if width > MAX_WIDTH:
		_fail("%s needs %d columns, more than %d" % [fig_name, width, MAX_WIDTH])
		return

	_rows = Rows.new()
	var clips := {}
	var rates := {}
	for clip_name: StringName in spec["clips"]:
		var c: Dictionary = CLIPS[clip_name]
		var s := _clip_source(c["src"])
		var anim := _clip_anim(c["src"])
		if s == null or anim == null:
			return
		if s.verts.size() != count:
			_fail("the source of %s has another mesh than the base model" % clip_name)
			return
		var from: float = c["from"]
		var to: float = c["to"] if float(c["to"]) >= 0.0 else anim.length
		var loops: bool = c["loop"]
		var seconds := absf(to - from) / float(c.get("speed", 1.0))
		var rate: float = c.get("rate", FPS)
		if rate != FPS:
			rates[clip_name] = rate
		var frames := maxi(2, roundi(seconds * rate))
		var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(float(c.get("turn", 0.0)))), Vector3.ZERO)
		# The hips stand over the origin, and a clip that walks away is held
		# in place: its travel is taken out evenly, the sway around it stays.
		_pose(s, anim, from)
		var hips_from := _bone(s, HIPS).origin
		_pose(s, anim, to)
		var hips_to := _bone(s, HIPS).origin
		var travel := Vector3(hips_to.x - hips_from.x, 0.0, hips_to.z - hips_from.z)
		if not loops:
			travel = Vector3.ZERO
		var centre := Vector3(hips_from.x, 0.0, hips_from.z)
		clips[clip_name] = Vector3(_rows.places.size(), frames, 1.0 if loops else 0.0)
		for f in frames:
			var part := float(f) / float(frames if loops else frames - 1)
			if c.get("pong", false):
				part = 1.0 - absf(part * 2.0 - 1.0)
			_pose_clip(s, c, lerpf(from, to, part))
			var skinned := _skin(s, first_of_column, gear)
			var places := skinned[0]
			var ways := skinned[1]
			var shift := -(centre + travel * part)
			var flies: bool = c.get("centre", false)
			if flies:
				shift = Vector3(0, low, 0) - _bone(s, HIPS).origin
			var lift := Vector3(0, 0.0 if flies else float(spec.get("lift", 0.0)), 0)
			for i in places.size():
				places[i] = turn * (fix * (places[i] + shift)) + lift
				ways[i] = (turn.basis * (fix.basis * ways[i])).normalized()
			for g in rooted:
				var at: PackedVector3Array = g["places"]
				var by: Vector3 = g["falls"] if flies else g["at"]
				for i in at.size():
					places.append(at[i] + by)
				ways.append_array(g["ways"])
			_rows.places.append(places)
			_rows.ways.append(ways)
			_rows.grounded.append(not flies)
		print("  %s.%s: %d frames (%.2f s), travel %.2f" % [fig_name, clip_name, frames, float(frames) / rate, travel.length() * scale])

	var height := _rows.places.size()
	_soup.resize(indices.size())
	for i in indices.size():
		_soup[i] = column_of[indices[i]]
	_open.clear()
	_open.resize(height)
	var began := Time.get_ticks_msec()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_light_up, height, -1, true))
	print("  %s: light worked out in %.1f s" % [fig_name, float(Time.get_ticks_msec() - began) / 1000.0])
	_smooth_light(clips)

	var img := Image.create(width, height, false, Image.FORMAT_RGBAH)
	var sides := Image.create(width, height, false, Image.FORMAT_RGBA8)
	var mean := 0.0
	for y in height:
		var places := _rows.places[y]
		var ways := _rows.ways[y]
		var open: PackedFloat32Array = _open[y]
		for x in width:
			var p := places[x].snapped(Vector3.ONE * STEP)
			var n := ways[x] * 0.5 + Vector3(0.5, 0.5, 0.5)
			img.set_pixel(x, y, Color(p.x, p.y, p.z, 1.0))
			sides.set_pixel(x, y, Color(n.x, n.y, n.z, open[x]))
			mean += open[x]

	# The mesh stands as in the first frame of the first clip, so that it
	# has a sensible size before the shader moves it.
	var out_mesh := ArrayMesh.new()
	var whole := []
	whole.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv2s := PackedVector2Array()
	for i in column_of.size():
		verts.append(_rows.places[0][column_of[i]])
		normals.append(_rows.ways[0][column_of[i]])
		uv2s.append(Vector2(column_of[i], gear_flags[i]))
	whole[Mesh.ARRAY_VERTEX] = verts
	whole[Mesh.ARRAY_NORMAL] = normals
	whole[Mesh.ARRAY_TEX_UV] = uvs
	whole[Mesh.ARRAY_TEX_UV2] = uv2s
	whole[Mesh.ARRAY_INDEX] = indices
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whole)
	# Figures move far from where the mesh stands; a generous box keeps them
	# from being culled.
	out_mesh.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 7, 6))

	var data := FigureData.new()
	data.mesh = out_mesh
	_add_lighter(fig_name, data, whole)
	data.pack(img, sides)
	if data.places().get_data() != img.get_data() or data.sides().get_data() != sides.get_data():
		_fail("the images of %s do not come out of their packing as they went in" % fig_name)
	data.colours = "figures/colour"
	data.fps = FPS
	data.clips = clips
	data.rates = rates
	data.height = TARGET_HEIGHT
	var path := "%s/%s/%s.res" % [OUT, _animal, fig_name]
	var err := ResourceSaver.save(data, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		_fail("cannot save %s: %d" % [path, err])
	print("%s/%s: %d triangles, %d corners in %d columns (%d of gear), %d frames, open %.2f, %d KB" % [_animal, fig_name, indices.size() / 3,
			column_of.size(), width, width - body_width, height, mean / float(width * height), FileAccess.get_file_as_bytes(path).size() / 1024])
	_check_picture(fig_name, clips, body_width)


## Puts a piece of gear into the lists of a figure. Returns its columns: the
## places and the ways of its corners after `by`, each pair once.
func _add_gear(ga: Array, by: Transform3D, width: int, column_of: PackedInt32Array, uvs: PackedVector2Array,
		gear_flags: PackedFloat32Array, indices: PackedInt32Array) -> Array[PackedVector3Array]:
	var gv: PackedVector3Array = ga[Mesh.ARRAY_VERTEX]
	var gn: PackedVector3Array = ga[Mesh.ARRAY_NORMAL]
	var gu: PackedVector2Array = ga[Mesh.ARRAY_TEX_UV]
	var places := PackedVector3Array()
	var ways := PackedVector3Array()
	var known := {}
	var first := column_of.size()
	for i in gv.size():
		var key := [Vector3i((gv[i] * 20000.0).round()), Vector3i((gn[i] * 50.0).round())]
		if not known.has(key):
			known[key] = width + places.size()
			places.append(by * gv[i])
			ways.append((by.basis * gn[i]).normalized())
		column_of.append(known[key])
		uvs.append(gu[i])
		gear_flags.append(1.0)
	for i in (ga[Mesh.ARRAY_INDEX] as PackedInt32Array):
		indices.append(first + i)
	return [places, ways]


## Takes the flicker of single rays out of the light: each frame is mixed
## with its neighbours in the clip.
func _smooth_light(clips: Dictionary) -> void:
	var rough := _open.duplicate()
	for clip_name: StringName in clips:
		var c: Vector3 = clips[clip_name]
		var first := int(c.x)
		var count := int(c.y)
		for f in count:
			var before := posmod(f - 1, count) if c.z > 0.5 else maxi(f - 1, 0)
			var after := posmod(f + 1, count) if c.z > 0.5 else mini(f + 1, count - 1)
			var a: PackedFloat32Array = rough[first + before]
			var b: PackedFloat32Array = rough[first + f]
			var d: PackedFloat32Array = rough[first + after]
			var out := PackedFloat32Array()
			out.resize(b.size())
			for i in b.size():
				out[i] = a[i] * 0.25 + b[i] * 0.5 + d[i] * 0.25
			_open[first + f] = out


func _bake_machine(model: String, spec: Dictionary) -> void:
	var mesh := MeshKit.model_mesh(model) as ArrayMesh
	if mesh == null:
		_fail("no %s, run tools/bake_models.gd first" % model)
		return
	var from := mesh.surface_get_arrays(0)
	var whole := []
	whole.resize(Mesh.ARRAY_MAX)
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		whole[k] = from[k]
	var data := FigureData.new()
	data.colours = "models/%s_color" % model
	data.height = spec["height"]
	var part_of := _cut_parts(model, whole, spec.get("parts", []), data)
	if spec.has("rotors"):
		_add_rotors(whole, part_of, spec["rotors"], data, _spot_of("models/%s_color" % model, BLADE_PAINT))
	_finish_solid(model, data, whole, part_of, true)


func _bake_thing(thing: String) -> void:
	var from := _rope() if thing == "rope" else _gear_arrays(thing)
	if from.is_empty():
		return
	var whole := []
	whole.resize(Mesh.ARRAY_MAX)
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
		whole[k] = from[k]
	var data := FigureData.new()
	data.colours = "figures/colour"
	data.height = 1.0
	var none := PackedInt32Array()
	none.resize((whole[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	_finish_solid(thing, data, whole, none, false)


## The place in a picture where it is most evenly of a colour, for what is
## built without a picture of its own.
func _spot_of(picture: String, want: Color) -> Vector2:
	var path := "res://assets/%s.res" % picture
	var tex := load(path) as Texture2D
	if tex == null:
		_fail("no picture %s" % path)
		return Vector2.ZERO
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var wide := 96
	img.resize(wide, wide, Image.INTERPOLATE_TRILINEAR)
	var best := Vector2.ZERO
	var least := INF
	for y in range(1, wide - 1):
		for x in range(1, wide - 1):
			var off := 0.0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var c := img.get_pixel(x + dx, y + dy)
					off += absf(c.r - want.r) + absf(c.g - want.g) + absf(c.b - want.b) + c.a * 0.5
			if off < least:
				least = off
				best = Vector2(float(x) + 0.5, float(y) + 0.5) / float(wide)
	print("  %s: paint like %s at %s, off by %.2f" % [picture, want.to_html(false), best, least / 9.0])
	return best


func _add_rotors(whole: Array, part_of: PackedInt32Array, rotors: Array, data: FigureData, paint: Vector2) -> void:
	var verts: PackedVector3Array = whole[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = whole[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = whole[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = whole[Mesh.ARRAY_INDEX]
	for r: Dictionary in rotors:
		var hub: Vector3 = r["at"]
		var way: float = r["way"]
		data.part_pivots.append(hub)
		data.part_axes.append(Vector3.UP)
		data.part_drives.append(Vector3(0, 0, way))
		var part := data.part_pivots.size()
		for k in ROTOR_BLADES:
			var turn := Basis(Vector3.UP, TAU * float(k) / float(ROTOR_BLADES))
			# Wider towards its end and set at an angle, seen from both sides.
			var rows := [[0.05, 0.05], [ROTOR_LONG * 0.55, 0.13], [ROTOR_LONG, 0.10]]
			for side: float in [1.0, -1.0]:
				var first := verts.size()
				for row: Array in rows:
					for edge: float in [1.0, -1.0]:
						var p := Vector3(row[0], edge * row[1] * 0.42 * way, edge * row[1])
						verts.append(hub + turn * p)
						normals.append(turn * Vector3(0.0, side * 0.92, -side * 0.38 * way).normalized())
						uvs.append(paint)
						part_of.append(part)
				for q in rows.size() - 1:
					var a := first + q * 2
					var quad := [a, a + 1, a + 2, a + 1, a + 3, a + 2] if side > 0.0 else [a, a + 2, a + 1, a + 1, a + 2, a + 3]
					for i: int in quad:
						indices.append(i)
	whole[Mesh.ARRAY_VERTEX] = verts
	whole[Mesh.ARRAY_NORMAL] = normals
	whole[Mesh.ARRAY_TEX_UV] = uvs
	whole[Mesh.ARRAY_INDEX] = indices


func _rope() -> Array:
	var paint := _spot_of("figures/colour", ROPE_PAINT)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in 6:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * float(i) / 6.0)
		for y: float in [0.0, -1.0]:
			verts.append(way * 0.055 + Vector3(0, y, 0))
			normals.append(way)
			uvs.append(paint)
		var a := i * 2
		var b := ((i + 1) % 6) * 2
		for k: int in [a, a + 1, b, b, a + 1, b + 1]:
			indices.append(k)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = indices
	return out


## Takes the parts that turn out of a model: corners they share with the rest
## are doubled. Returns the number of the part each corner belongs to, 0 for
## the body.
func _cut_parts(model: String, whole: Array, parts: Array, data: FigureData) -> PackedInt32Array:
	var verts: PackedVector3Array = whole[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = whole[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = whole[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = whole[Mesh.ARRAY_INDEX]
	var part_of := PackedInt32Array()
	part_of.resize(verts.size())
	var taken := PackedByteArray()
	taken.resize(verts.size())
	var twins := {}
	var count := PackedInt32Array()
	count.resize(parts.size() + 1)
	for t in range(0, indices.size(), 3):
		var part := 0
		for p in parts.size():
			var spec: Dictionary = parts[p]
			var inside := true
			for k in 3:
				if not _in_pipe(verts[indices[t + k]], spec):
					inside = false
					break
			if inside:
				part = p + 1
				break
		count[part] += 1
		for k in 3:
			var i := indices[t + k]
			if taken[i] == 0:
				taken[i] = 1
				part_of[i] = part
			elif part_of[i] != part:
				var key := Vector2i(i, part)
				if not twins.has(key):
					twins[key] = verts.size()
					verts.append(verts[i])
					normals.append(normals[i])
					uvs.append(uvs[i])
					taken.append(1)
					part_of.append(part)
				indices[t + k] = twins[key]
	whole[Mesh.ARRAY_VERTEX] = verts
	whole[Mesh.ARRAY_NORMAL] = normals
	whole[Mesh.ARRAY_TEX_UV] = uvs
	whole[Mesh.ARRAY_INDEX] = indices
	for p in parts.size():
		var spec: Dictionary = parts[p]
		var drive := Vector3.ZERO
		drive[int(spec["drive"])] = float(spec.get("gain", 1.0))
		data.part_pivots.append(spec["at"])
		data.part_axes.append((spec["along"] as Vector3).normalized())
		data.part_drives.append(drive)
		if count[p + 1] == 0:
			_fail("%s: nothing lies in the pipe of part %d" % [model, p + 1])
	if not parts.is_empty():
		print("  %s: triangles of the body and its parts %s, %d corners doubled" % [model, count, twins.size()])
	return part_of


func _in_pipe(p: Vector3, spec: Dictionary) -> bool:
	var along: Vector3 = (spec["along"] as Vector3).normalized()
	var off: Vector3 = p - (spec["at"] as Vector3)
	var t := off.dot(along)
	if (off - along * t).length() > float(spec["r"]):
		return false
	if spec.get("both", false):
		t = absf(t)
	return t >= float(spec["from"]) and t <= float(spec["to"])


## Works out how open each corner of a solid thing lies to the light around,
## makes its lighter meshes and writes it.
func _finish_solid(file: String, data: FigureData, whole: Array, part_of: PackedInt32Array, grounded: bool) -> void:
	_rows = Rows.new()
	_rows.places.append(whole[Mesh.ARRAY_VERTEX])
	_rows.ways.append(whole[Mesh.ARRAY_NORMAL])
	_rows.grounded.append(grounded)
	_soup = whole[Mesh.ARRAY_INDEX]
	_open.clear()
	_open.resize(1)
	_light_up(0)
	var open: PackedFloat32Array = _open[0]
	var uv2s := PackedVector2Array()
	var mean := 0.0
	for i in part_of.size():
		uv2s.append(Vector2(part_of[i], open[i]))
		mean += open[i] / float(part_of.size())
	whole[Mesh.ARRAY_TEX_UV2] = uv2s
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whole)
	data.solid = true
	data.mesh = mesh
	if (whole[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 300:
		_add_lighter(file, data, whole)
	var path := "%s/%s.res" % [OUT, file]
	if ResourceSaver.save(data, path, ResourceSaver.FLAG_COMPRESS) != OK:
		_fail("cannot save %s" % path)
	print("%s: %d triangles, open %.2f, %d KB" % [file, (whole[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, mean, FileAccess.get_file_as_bytes(path).size() / 1024])


## Seen from afar a figure is a few dozen pixels tall and most of its
## triangles are smaller than a pixel. Lighter meshes leave them out.
func _add_lighter(fig_name: String, data: FigureData, whole: Array) -> void:
	var box := data.mesh.custom_aabb if data.mesh.custom_aabb.has_volume() else data.mesh.get_aabb()
	var full := (whole[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	for light: Array in _lighter(whole, MAX_OFF):
		data.lighter.append(_mesh_of(light[0], box))
		data.lighter_off.append(float(light[1]))
		print("  %s, lighter: %d of %d triangles, off by up to %.3f" % [fig_name,
				((light[0] as Array)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, full, float(light[1])])
	var flat := _lighter(_places_only(whole, data.solid), MAX_OFF_FLAT)
	if flat.is_empty():
		_fail("no outline for %s" % fig_name)
		return
	var last: Array = flat[-1]
	data.outline = _mesh_of(last[0], box)
	print("  %s, for its shadow: %d triangles, off by up to %.3f" % [fig_name,
			((last[0] as Array)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, float(last[1])])


func _mesh_of(arrays: Array, box: AABB) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = box
	return mesh


## The surface with one corner for all that share a place, and without its
## picture and its ways: what a shadow needs of it. It can be thinned out
## much further, because nothing has to be kept apart at seams. `parts`: the
## second UV set tells parts that turn on their own, which stay apart.
func _places_only(arrays: Array, parts: bool) -> Array:
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var columns: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var known := {}
	var one := PackedInt32Array()
	var places := PackedVector3Array()
	var uv2s := PackedVector2Array()
	for i in at.size():
		var spot := (at[i] * 20000.0).round()
		var key := Vector4i(int(spot.x), int(spot.y), int(spot.z), int(columns[i].x) if parts else 0)
		if not known.has(key):
			known[key] = places.size()
			places.append(at[i])
			uv2s.append(columns[i] if not columns.is_empty() else Vector2.ZERO)
		one.append(known[key])
	var out := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		var a := one[indices[t]]
		var b := one[indices[t + 1]]
		var c := one[indices[t + 2]]
		if a != b and b != c and c != a:
			out.append_array([a, b, c])
	var whole := []
	whole.resize(Mesh.ARRAY_MAX)
	whole[Mesh.ARRAY_VERTEX] = places
	whole[Mesh.ARRAY_TEX_UV2] = uv2s
	whole[Mesh.ARRAY_INDEX] = out
	return whole


## The same surface with fewer triangles, as the engine's simplifier offers
## it: each entry is [arrays, how far it strays from the full shape], the
## lightest last. They are made of corners of the full surface, so each
## corner keeps its column in the animation image and moves exactly as in
## the full mesh.
func _lighter(arrays: Array, most_off: float) -> Array:
	var simplifier := ImporterMesh.new()
	simplifier.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	simplifier.generate_lods(60.0, 60.0, [])
	var out := []
	for l in simplifier.get_surface_lod_count(0):
		var off := simplifier.get_surface_lod_size(0, l)
		if off <= most_off:
			out.append([_picked(arrays, simplifier.get_surface_lod_indices(0, l)), off])
	return out


## The surface with only the triangles of `picked`, and without the corners
## none of them uses.
func _picked(arrays: Array, picked: PackedInt32Array) -> Array:
	var place := PackedInt32Array()
	place.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	place.fill(-1)
	var used := PackedInt32Array()
	var indices := PackedInt32Array()
	for i in picked:
		if place[i] < 0:
			place[i] = used.size()
			used.append(i)
		indices.append(place[i])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if arrays[kind] == null:
			continue
		var from: Variant = arrays[kind]
		var to: Variant = from.duplicate()
		to.resize(used.size())
		for i in used.size():
			to[i] = from[used[i]]
		out[kind] = to
	out[Mesh.ARRAY_INDEX] = indices
	return out


## A picture of some frames of every clip, from the side (ahead is to the
## right) and from above (ahead is to the right, the figure's right is
## down), to check a bake without starting the game.
func _check_picture(fig_name: String, clips: Dictionary, body_width: int) -> void:
	var cell := 150
	var per_clip := 8
	var zoom := 48.0
	var img := Image.create(cell * per_clip * 2, cell * clips.size(), false, Image.FORMAT_RGB8)
	img.fill(Color(0.12, 0.12, 0.14))
	var line := 0
	for clip_name: StringName in clips:
		var c: Vector3 = clips[clip_name]
		for k in per_clip:
			var f := int(c.x) + int(float(k) / float(per_clip - 1) * (c.y - 1.0))
			var row := _rows.places[f]
			var ox := cell * k + cell / 2
			var oy := cell * line + cell - 14
			var tx := cell * (per_clip + k) + cell / 2
			var ty := cell * line + cell / 2
			for x in range(-60, 61):
				img.set_pixel(ox + x, oy, Color(0.3, 0.3, 0.32))
			for x in range(0, 40):
				img.set_pixel(tx + x, ty, Color(0.5, 0.25, 0.25))
			for i in row.size():
				var p := row[i]
				var gear := i >= body_width
				var sx := ox + int(p.x * zoom)
				var sy := oy - int(p.y * zoom)
				if sx >= 0 and sx < img.get_width() and sy >= 0 and sy < img.get_height():
					img.set_pixel(sx, sy, Color(1.0, 0.35, 0.3) if gear else Color(0.95, 0.75, 0.35))
				var ux := tx + int(p.x * zoom)
				var uy := ty + int(p.z * zoom)
				if ux >= 0 and ux < img.get_width() and uy >= 0 and uy < img.get_height():
					img.set_pixel(ux, uy, Color(1.0, 0.35, 0.3) if gear else Color(0.45, 0.8, 0.95).lerp(Color(1, 1, 1), clampf(p.y / 2.0, 0.0, 1.0) * 0.6))
		line += 1
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/figures")
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join("%s.png" % fig_name))
