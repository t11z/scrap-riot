class_name BuildingView
extends Node3D
## The building and the flag of every sector. Buildings take the colour of
## the gang that holds the sector and move while they work; flags sink
## while someone takes them and rise in the new colour.

## The pole with the cup on top, and where the cloth hangs from its rope:
## how far from the middle of the pole, and how high when it is up and when
## it is down.
const POLE_HEIGHT := 7.9
const ROPE := 0.46
const CLOTH_UP := 6.85
const CLOTH_DOWN := 3.3
const CLOTH := Vector2(3.8, 2.75)
## Flags all blow the same way: across the picture, and across the sun, so
## that it shines through them and their shadows are wide.
const WIND_WAY := 0.3
## The part of the box around a building that stands for it under the mouse.
## The rest of the box is mostly air: over the corners, and behind the roof.
const SOLID := 0.8
## Model per sector type.
const MODELS := {
	SimDefs.SECTOR_HOME: "b_hq",
	SimDefs.DOCTRINE_MASSE: "b_press",
	SimDefs.DOCTRINE_MOBIL: "b_garage",
	SimDefs.DOCTRINE_TECHNIK: "b_workshop",
	SimDefs.DOCTRINE_SICHT: "b_dish",
	SimDefs.DOCTRINE_FESTUNG: "b_fort",
	SimDefs.SECTOR_MARKET: "b_market",
}
## What moves on a model and where its smoke rises, in the model's own
## space (front along +X). The moving parts themselves are marked in the
## model by tools/bake_models.gd; the numbers here were read off the baked
## model and change with it.
const MODEL_FX := {
	"b_hq": {"smoke": Vector3(1.85, 8.4, -5.4)},
	"b_garage": {"smoke": Vector3(1.7, 7.4, 3.05)},
	"b_workshop": {"smoke": Vector3(-1.9, 7.8, 6.2)},
	"b_press": {
		"stamp_drop": 3.85, "stamp_bottom": 5.62,
		"squash_base": 1.24, "squash_top": 2.66, "squash_centre": Vector2(-0.86, 0.18),
		"smoke": Vector3(-0.8, 7.3, 5.8), "dust": Vector3(-0.86, 1.6, 0.18),
	},
	"b_dish": {"spin_centre": Vector2(-0.11, -0.07)},
	# The star turns all the way round and glitters.
	"b_market": {"spin_centre": Vector2(1.665, 0.22), "turns": 1.5, "gleam": Vector3(1.665, 8.3, 0.22)},
}
## The sign of the gang that lives in a headquarters stands on the roof of the
## bus: its foot on the model, and how high it is. It looks at the camera,
## which is always in the south, and a little the way the house looks.
const SIGN_AT := Vector3(0.9, 7.62, 0.4)
const SIGN_HIGH := 3.0
## How far it reaches over the highest part of the house.
const SIGN_OVER := 1.0
## What a building is closed with that nobody can use in this match, and where
## on the model it hangs: its foot, its turn towards the ground in degrees
## and its size.
const BOARDS := "boards"
const BOARDS_AT := {
	"b_garage": [Vector3(3.55, 0.35, -0.2), 3.0, 0.95],
	"b_dish": [Vector3(3.95, 0.25, 0.0), -4.0, 0.88],
}


class Site:
	var sector: int = 0
	var type: int = 0
	var model: String = ""
	var node: MeshInstance3D = null
	var material: ShaderMaterial = null
	## On a headquarters: the sign of its gang, and whose it is.
	var sign_node: MeshInstance3D = null
	var sign_animal: int = -1
	var fx: Dictionary = {}
	## Boarded up: it does nothing for whoever holds it.
	var closed: bool = false
	var stamps: bool = false
	var spins: bool = false
	var stamp_t: float = 9.0
	var stamp_shown: float = 0.0
	var next_idle_stamp: float = 0.0
	var next_puff: float = 0.0
	var next_gleam: float = 0.0
	var next_work: float = 0.0
	## Which way the dish turns: counts up with every turn back.
	var swing: int = 0
	var smoke_at: Vector3 = Vector3.ZERO
	var dust_at: Vector3 = Vector3.ZERO
	var cloth: MeshInstance3D = null
	var cloth_mat: ShaderMaterial = null
	## The same cloth once more, laid flat on the ground by its shader.
	var shade: MeshInstance3D = null
	var shade_mat: ShaderMaterial = null
	var pole_at: Vector3 = Vector3.ZERO
	var cloth_gang: int = -2
	var cloth_h: float = 0.0
	var gust: float = 1.0
	var bump: float = 0.0
	## How hard, as a part of the usual jolt.
	var force: float = 1.0


signal smoke(at: Vector3, heavy: bool)
signal dust(at: Vector3)
signal stamped(at: Vector3)
signal gleamed(at: Vector3)
## Heard at its work: something a building of this type does now and then.
signal worked(type: int, at: Vector3)

var map: SimMapData
var world: SimWorld
var terrain: TerrainView
## Models that were not found and are drawn as plain blocks.
var missing: Array[String] = []
## The flags throw shadows in the sun.
var flag_shadows := true:
	set(on):
		flag_shadows = on
		for site in _sites:
			site.shade.visible = on and site.cloth.visible

var _sites: Array[Site] = []
var _clock := 0.0


func setup(p_map: SimMapData, p_world: SimWorld, p_terrain: TerrainView) -> void:
	map = p_map
	world = p_world
	terrain = p_terrain
	var pole_mesh := MeshKit.model_mesh("flag_pole")
	var pole_mat := MeshKit.model_material("flag_pole")
	if pole_mesh == null:
		missing.append("flag_pole")
		pole_mesh = MeshKit.tinted(MeshKit.cylinder(0.16, POLE_HEIGHT, 6, 0.12), Color("8a6a4a"), Vector3(0, POLE_HEIGHT * 0.5, 0))
		pole_mat.shader = preload("res://client/shaders/prop.gdshader")
	var cloth_mesh := _cloth_mesh()
	var cloth_picture := MeshKit.model_texture("flag_cloth")
	for i in map.sector_count():
		var site := Site.new()
		site.sector = i
		# The house stays the one the map has there, even if it is of no use.
		site.model = MODELS.get(map.sector_types[i], "b_hq")
		site.type = world.sectors[i].type
		site.closed = site.type == SimDefs.SECTOR_CLOSED
		site.fx = MODEL_FX.get(site.model, {})
		site.stamps = site.fx.has("stamp_drop")
		site.spins = site.fx.has("spin_centre")
		site.node = MeshInstance3D.new()
		site.node.mesh = MeshKit.model_mesh(site.model)
		if site.node.mesh == null:
			if not missing.has(site.model):
				missing.append(site.model)
			site.node.mesh = MeshKit.tinted(MeshKit.box(Vector3(10, 6, 10)), Color(0.55, 0.5, 0.45), Vector3(0, 3, 0))
			site.material = ShaderMaterial.new()
			site.material.shader = preload("res://client/shaders/prop.gdshader")
		else:
			site.material = make_material(site.model)
		site.node.material_override = site.material
		site.node.transform = placement(map, i)
		add_child(site.node)
		if site.closed:
			_board_up(site)
		if site.type == SimDefs.SECTOR_HOME:
			_put_up_sign(site)
		var top := site.node.mesh.get_aabb().end.y
		# This view stays at the origin, so the node's own placement is the world's.
		site.smoke_at = site.node.transform * (site.fx.get("smoke", Vector3(0, top, 0)) as Vector3)
		site.dust_at = site.node.transform * (site.fx.get("dust", Vector3(0, 1, 0)) as Vector3)
		site.next_puff = 1.0 + fmod(float(i) * 1.37, 3.0)
		site.next_work = 2.0 + fmod(float(i) * 2.93, 7.0)

		var f := map.sector_flags[i]
		site.pole_at = Vector3(f.x, map.height_at(f.x, f.y), f.y)
		var pole := MeshInstance3D.new()
		pole.mesh = pole_mesh
		pole.material_override = pole_mat
		pole.position = site.pole_at
		pole.rotation.y = WIND_WAY
		add_child(pole)
		site.cloth = MeshInstance3D.new()
		site.cloth_mat = ShaderMaterial.new()
		site.cloth_mat.shader = preload("res://client/shaders/flag.gdshader")
		site.cloth_mat.set_shader_parameter(&"cloth_tex", cloth_picture)
		site.shade = MeshInstance3D.new()
		site.shade_mat = ShaderMaterial.new()
		site.shade_mat.shader = preload("res://client/shaders/flag_shadow.gdshader")
		site.shade_mat.set_shader_parameter(&"foot", site.pole_at)
		# With those of the figures, before the marks on the ground.
		site.shade_mat.render_priority = -1
		for piece: MeshInstance3D in [site.cloth, site.shade]:
			var mat := site.cloth_mat if piece == site.cloth else site.shade_mat
			mat.set_shader_parameter(&"phase", float(i) * 1.7)
			mat.set_shader_parameter(&"cloth_size", CLOTH)
			piece.mesh = cloth_mesh
			piece.material_override = mat
			piece.visible = false
			piece.set_meta(&"no_sun_shadow", true)
			add_child(piece)
		_sites.append(site)
		var s := world.sectors[i]
		site.cloth_h = 1.0 if s.owner >= 0 else 0.0
		_show_owner(site, s)


## Planks across the front, with a chain and a lock.
func _board_up(site: Site) -> void:
	var boards := MeshInstance3D.new()
	boards.mesh = MeshKit.model_mesh(BOARDS)
	if boards.mesh == null:
		if not missing.has(BOARDS):
			missing.append(BOARDS)
		boards.mesh = MeshKit.tinted(MeshKit.box(Vector3(0.4, 1.0, 6.4)), Color("a98a5e"), Vector3(0, 2.5, 0))
	boards.material_override = MeshKit.model_material(BOARDS)
	var front := site.node.mesh.get_aabb()
	var hangs: Array = BOARDS_AT.get(site.model, [Vector3(front.end.x, front.position.y, front.get_center().z), 0.0, 1.0])
	boards.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(hangs[1])).scaled(Vector3.ONE * float(hangs[2])), hangs[0])
	site.node.add_child(boards)


func _put_up_sign(site: Site) -> void:
	site.sign_node = MeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://client/shaders/scenery.gdshader")
	mat.set_shader_parameter(&"colour_tex", Pictures.take("figures/colour"))
	# It has no relief, and is as rough all over.
	mat.set_shader_parameter(&"relief_tex", _plain(Color(0.5, 0.5, 1.0)))
	mat.set_shader_parameter(&"surface_tex", _plain(Color(0.75, 0.6, 0.0)))
	mat.set_shader_parameter(&"team_paint", true)
	site.sign_node.material_override = mat
	var ahead := site.node.basis.x
	var look := Vector2(ahead.x, ahead.z).normalized() * 0.4 + Vector2(0.0, 1.0)
	var turn := site.node.basis.inverse() * Basis(Vector3.UP, -look.angle())
	site.sign_node.transform = Transform3D(turn.scaled(Vector3.ONE * SIGN_HIGH), SIGN_AT)
	site.sign_node.visible = false
	site.node.add_child(site.sign_node)


static func _plain(colour: Color) -> ImageTexture:
	var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
	img.fill(colour)
	return ImageTexture.create_from_image(img)


## The sign of an animal for the shader of the buildings, which wants to know
## how the picture lies on it.
static func sign_mesh(animal: int) -> ArrayMesh:
	var data := load("res://assets/figures/%s.res" % FigureCrowd.FILES[FigureCrowd.MASCOT + animal]) as FigureData
	if data == null:
		return null
	var tool := SurfaceTool.new()
	tool.create_from(data.mesh, 0)
	tool.generate_tangents()
	return tool.commit()


## Where the building of a sector stands in the world.
static func placement(p_map: SimMapData, sector: int) -> Transform3D:
	var b := p_map.sector_buildings[sector]
	return Transform3D(Basis(Vector3.UP, -b.z), Vector3(b.x, p_map.height_at(b.x, b.y) - 0.05, b.y))


## The material of a building model, with its moving parts set up.
static func make_material(model: String) -> ShaderMaterial:
	var mat := MeshKit.model_material(model)
	mat.set_shader_parameter(&"team_paint", true)
	var fx: Dictionary = MODEL_FX.get(model, {})
	for key: String in fx:
		if key == "stamp_drop" or key == "spin_centre":
			mat.set_shader_parameter(&"has_parts", true)
		if not (fx[key] is Vector3):
			mat.set_shader_parameter(StringName(key), fx[key])
	return mat


## The cloth hangs from its top-left corner: x runs away from the pole, y
## down. The shaders move it (see flag_wave.gdshaderinc).
func _cloth_mesh() -> ArrayMesh:
	var cols := 22
	var rows := 10
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for y in rows + 1:
		for x in cols + 1:
			var u := float(x) / float(cols)
			var v := float(y) / float(rows)
			verts.append(Vector3(u * CLOTH.x, -v * CLOTH.y, 0.0))
			uvs.append(Vector2(u, v))
	for y in rows:
		for x in cols:
			var a := y * (cols + 1) + x
			var b := a + 1
			var c := a + cols + 1
			var d := c + 1
			idx.append_array(PackedInt32Array([a, b, d, a, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Wide enough for the folds, and for the shadow on the ground beside it.
	mesh.custom_aabb = AABB(Vector3(-3.0, -CLOTH_UP - 1.0, -4.0), Vector3(CLOTH.x + 13.0, CLOTH_UP + 2.0, 12.0))
	return mesh


# --- Events ---------------------------------------------------------------------

## The sector changed hands or lost or won its supply line.
func refresh(sector: int) -> void:
	_show_owner(_sites[sector], world.sectors[sector])


func on_captured(sector: int) -> void:
	var site := _sites[sector]
	site.bump = 1.0
	site.force = 1.0
	site.cloth_h = 0.0  # The new flag rises from the foot of the pole.
	refresh(sector)


## Troops came out of this sector.
func on_built(sector: int) -> void:
	var site := _sites[sector]
	site.bump = 1.0
	site.force = 1.0
	if site.stamps:
		site.stamp_t = 0.0
	else:
		smoke.emit(site.smoke_at, true)


## The walls tremble, harder than when troops come out if `force` is above 1.
func shake(sector: int, force: float) -> void:
	var site := _sites[sector]
	site.bump = 1.0
	site.force = force


## The gang of this headquarters throws everybody out: the whole house jumps.
func on_thrown_out(sector: int) -> void:
	var site := _sites[sector]
	site.bump = 1.0
	site.force = 3.2
	smoke.emit(site.smoke_at, true)


func flag_top(sector: int) -> Vector3:
	return _sites[sector].pole_at + Vector3(0, POLE_HEIGHT, 0)


func building_position(sector: int) -> Vector3:
	return _sites[sector].node.position


## The room a building takes up in the world.
func bounds(sector: int) -> AABB:
	var node := _sites[sector].node
	return node.transform * node.mesh.get_aabb()


## The sector whose building or flag is the first thing on a line of sight,
## or -1.
func in_sight(from: Vector3, way: Vector3) -> int:
	var first := -1
	var nearest := INF
	for site in _sites:
		var far := sight(map, site.sector, site.node.mesh.get_aabb(), from, way)
		if far < nearest:
			nearest = far
			first = site.sector
	return first


## How far away the building of a sector or its flag is on a line of sight,
## or INF. `room` is the box around the model of the building.
static func sight(p_map: SimMapData, sector: int, room: AABB, from: Vector3, way: Vector3) -> float:
	var solid := AABB(room.position + room.size * Vector3(0.5, 0.0, 0.5) * (1.0 - SOLID), room.size * SOLID)
	var f := p_map.sector_flags[sector]
	var pole := Transform3D(Basis(Vector3.UP, WIND_WAY), Vector3(f.x, p_map.height_at(f.x, f.y), f.y))
	var cloth := AABB(Vector3(-ROPE, 0.0, -ROPE), Vector3(ROPE * 2.0 + CLOTH.x, POLE_HEIGHT, ROPE * 2.0))
	return minf(_way_to(solid, placement(p_map, sector), from, way), _way_to(cloth, pole, from, way))


static func _way_to(room: AABB, stands: Transform3D, from: Vector3, way: Vector3) -> float:
	var back := stands.affine_inverse()
	var hit: Variant = room.intersects_ray(back * from, back.basis * way)
	return INF if hit == null else (back * from).distance_to(hit as Vector3)


func _show_owner(site: Site, s: SimSector) -> void:
	var c := Palette.paint(s.owner)
	if s.owner >= 0 and not s.supplied:
		c = c.lerp(Color(0.45, 0.42, 0.40), 0.55)
	site.material.set_shader_parameter(&"team_color", c)
	if site.sign_node != null:
		var animal := Animals.of(s.owner)
		if animal != site.sign_animal:
			site.sign_animal = animal
			site.sign_node.visible = animal >= 0
			if animal >= 0:
				site.sign_node.mesh = sign_mesh(animal)
		(site.sign_node.material_override as ShaderMaterial).set_shader_parameter(&"team_color", c)
	terrain.set_sector_owner(s.id, s.owner, s.supplied)


# --- Every frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	if flag_shadows != YardPicture.shadows:
		flag_shadows = YardPicture.shadows
	for site in _sites:
		var s := world.sectors[site.sector]
		var working := s.owner >= 0 and s.supplied and not site.closed

		# Flag: which cloth hangs, and how high.
		var gang := s.owner
		var want := 1.0 if s.owner >= 0 else 0.0
		var part := 0.0
		if s.cap_progress > 0.0 and s.cap_gang >= 0:
			part = clampf(s.cap_progress / s.cap_needed, 0.0, 1.0)
			if s.owner < 0:
				gang = s.cap_gang
				want = part
			else:
				want = 1.0 - part
		terrain.set_capture(site.sector, s.cap_gang if part > 0.0 else -1, part)
		if gang != site.cloth_gang:
			site.cloth_gang = gang
			site.cloth.visible = gang >= 0
			site.shade.visible = gang >= 0 and flag_shadows
			if gang >= 0:
				site.cloth_mat.set_shader_parameter(&"team_color", Palette.paint(gang))
				site.cloth_mat.set_shader_parameter(&"symbol", float(Animals.of(gang)))
		site.cloth_h = move_toward(site.cloth_h, want, delta * 1.6)
		if site.cloth.visible:
			# At the foot it is bundled up and spreads out as it rises.
			var spread := smoothstep(0.0, 0.45, site.cloth_h)
			var way := Basis(Vector3.UP, WIND_WAY)
			var top := lerpf(CLOTH_DOWN, CLOTH_UP, site.cloth_h)
			var hangs := Transform3D(way.scaled_local(Vector3(lerpf(0.45, 1.0, spread), lerpf(0.35, 1.0, spread), 1.0)), site.pole_at + way * Vector3(ROPE, top, 0))
			site.cloth.transform = hangs
			site.shade.transform = hangs
			site.gust = move_toward(site.gust, 1.0 if part <= 0.0 else 2.0, delta * 2.0)
			site.cloth_mat.set_shader_parameter(&"wind", site.gust)
			site.shade_mat.set_shader_parameter(&"wind", site.gust)

		# Building: a jolt when something happens, moving parts while it works.
		if site.bump > 0.0:
			site.bump = maxf(0.0, site.bump - delta * 3.2)
			var k := sin(site.bump * PI) * 0.07 * site.force
			site.node.scale = Vector3(1.0 + k, 1.0 - k * 0.8, 1.0 + k)
		if working and _clock >= site.next_puff:
			# A chimney smokes as long as the building works.
			site.next_puff = _clock + 0.45 + fmod(float(site.sector) * 0.61, 0.2)
			if site.fx.has("smoke"):
				smoke.emit(site.smoke_at, false)
		if site.fx.has("gleam") and working and _clock >= site.next_gleam:
			site.next_gleam = _clock + 2.6
			gleamed.emit(site.node.transform * (site.fx["gleam"] as Vector3))
		# The dish is heard when it turns back, all others in their own time.
		var turned := floori((_clock * 0.7 + float(site.sector)) / PI - 0.5)
		if working and (turned != site.swing if site.model == "b_dish" else _clock >= site.next_work):
			site.next_work = _clock + 7.0 + fmod(_clock * 1.7 + float(site.sector), 4.0)
			worked.emit(site.type, site.node.position + Vector3(0, 3.0, 0))
		site.swing = turned
		if site.spins and working:
			var way := sin(_clock * 0.7 + float(site.sector)) * 1.15
			if site.fx.has("turns"):
				way = fmod(_clock * float(site.fx["turns"]), TAU)
			site.material.set_shader_parameter(&"spin", way)
		if site.stamps:
			if working and _clock >= site.next_idle_stamp and site.stamp_t > 1.0:
				site.next_idle_stamp = _clock + 3.4 + fmod(float(site.sector) * 0.77, 1.5)
				site.stamp_t = 0.0
			var down := 0.0
			if site.stamp_t < 1.0:
				var before := site.stamp_t
				site.stamp_t += delta * 1.25
				# Down fast, a short rest, up slowly.
				var t := site.stamp_t
				down = smoothstep(0.0, 0.13, t) - smoothstep(0.34, 1.0, t)
				if before < 0.13 and t >= 0.13:
					stamped.emit(site.node.position)
					dust.emit(site.dust_at)
					smoke.emit(site.smoke_at, true)
			if down != site.stamp_shown:
				site.stamp_shown = down
				site.material.set_shader_parameter(&"stamp", down)
