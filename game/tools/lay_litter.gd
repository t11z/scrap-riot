extends SceneTree
## Strews the loose things of a yard over its ground: junk along the walls and
## all over the bank outside, stones, nuts and bolts on the open ground, grass
## and flowers where the map says weeds grow and in the joints of the paving.
##
##   godot --headless --path game --quit-after 3 --script res://tools/lay_litter.gd [-- MAP]
##
## Needs build/ground/pieces.json from tools/ground/bake_pieces.py and writes
## game/maps/MAP_litter.res, ready for the graphics card (see YardLitter).
## The same map and pictures always give the same yard.

const PIECES := "../build/ground/pieces.json"
## Edge of the squares the yard is cut into, so that only what is in view
## is drawn.
const CHUNK := 24.0
## The game's camera looks this far down.
const PITCH := CameraRig.PITCH
## Nothing that could hide the ring around a flag or the flag itself.
const FLAG_FREE := SimDefs.CAPTURE_RADIUS + 0.4
## Troops walk where walls are further away than this; only low things lie
## there.
const WALK := 1.5
const LOW := 0.24
const SMALL := 0.75
## From this width on a thing counts as big: a tyre, a fridge door, a chair.
const BIG := 1.1

var _map: SimMapData
var _ctrl: Image
var _sect: Image
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _pieces := {}
var _atlas := Vector2.ONE
## What lies where: [anchor, piece, tone, sort key].
var _laid: Array[Array] = []
## Places by squares of 1.5 m: [x, z, half width].
var _taken := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var map_name := args[0] if args.size() > 0 else "duel_yard"
	_map = load("res://maps/%s.res" % map_name)
	_ctrl = (load("res://maps/%s_ctrl.png" % map_name) as Texture2D).get_image()
	_sect = (load("res://maps/%s_sectors.png" % map_name) as Texture2D).get_image()
	for img: Image in [_ctrl, _sect]:
		if img.is_compressed():
			img.decompress()
	var path := ProjectSettings.globalize_path("res://").path_join(PIECES)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("cannot read %s, run tools/ground/bake_pieces.py first" % path)
		quit(1)
		return
	var book: Dictionary = parsed
	_atlas = Vector2(float(book["size"][0]), float(book["size"][1]))
	for p: Dictionary in book["pieces"]:
		if not _pieces.has(p["kind"]):
			_pieces[p["kind"]] = []
		(_pieces[p["kind"]] as Array).append(p)
	_rng.seed = 20
	_noise.seed = 4
	_noise.frequency = 0.045
	_noise.fractal_octaves = 3
	var from := Time.get_ticks_msec()
	_strew()
	var out := _build()
	var file := "res://maps/%s_litter.res" % map_name
	var ok := ResourceSaver.save(out, file, ResourceSaver.FLAG_COMPRESS) == OK
	var counts := {}
	for l in _laid:
		counts[l[1]["kind"]] = int(counts.get(l[1]["kind"], 0)) + 1
	print("%s: %d things in %d squares, %d KB, %d ms: %s" % [file, _laid.size(), out.meshes.size(), FileAccess.get_file_as_bytes(file).size() / 1024, Time.get_ticks_msec() - from, counts])
	print("RESULT: %s" % ("OK" if ok else "FAILED"))
	quit(0 if ok else 1)


# --- Where what may lie ----------------------------------------------------------------

func _read(img: Image, p: Vector2) -> Color:
	var at := (p / _map.size + Vector2(0.5, 0.5)) * Vector2(img.get_size()) - Vector2(0.5, 0.5)
	var x := clampi(int(floor(at.x)), 0, img.get_width() - 2)
	var y := clampi(int(floor(at.y)), 0, img.get_height() - 2)
	var fx := clampf(at.x - x, 0.0, 1.0)
	var fy := clampf(at.y - y, 0.0, 1.0)
	return img.get_pixel(x, y).lerp(img.get_pixel(x + 1, y), fx).lerp(img.get_pixel(x, y + 1).lerp(img.get_pixel(x + 1, y + 1), fx), fy)


## True where the terrain shader lays a paving slab. Same sums as there.
func _slab_at(p: Vector2) -> bool:
	var q := Vector2(p.x + p.y, p.y - p.x) * (0.70710678 / TerrainView.SLAB)
	return _slab(Vector2i(q.floor()))


func _slab(cell: Vector2i) -> bool:
	var paved := _read(_ctrl, _slab_mid(Vector2(cell) + Vector2(0.5, 0.5))).g
	return paved + (TerrainView.cell_noise(cell) - 0.5) * 0.5 > 0.5


## From the slabs' own grid back to the yard.
static func _slab_mid(q: Vector2) -> Vector2:
	var m := q * TerrainView.SLAB * 0.70710678
	return Vector2(m.x - m.y, m.x + m.y)


func _near_flag(p: Vector2, reach: float) -> bool:
	for f in _map.sector_flags:
		if p.distance_to(f) < FLAG_FREE + reach:
			return true
	return false


func _outside(p: Vector2) -> float:
	return _map.outside(p)


## A thing of a kind that is no wider and no taller than asked for, and at
## least as wide as `least`.
func _pick(kind: String, wide: float = 9.0, tall: float = 9.0, least: float = 0.0) -> Dictionary:
	var all: Array = _pieces[kind]
	for i in 16:
		var p: Dictionary = all[_rng.randi() % all.size()]
		if float(p["wide"]) <= wide and float(p["tall"]) <= tall and float(p["wide"]) >= least:
			return p
	return {}


## Lays a thing down unless it would lie on another one; `room` says how
## much of their widths must stay clear.
func _lay(p: Vector2, piece: Dictionary, room: float, tone: float = 1.0) -> bool:
	if piece.is_empty():
		return false
	var half := float(piece["wide"]) * 0.5
	var c := Vector2i((p / 1.5).floor())
	if room > 0.0:
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				for t: Vector3 in _taken.get(c + Vector2i(dx, dz), []):
					if p.distance_to(Vector2(t.x, t.y)) < (half + t.z) * room:
						return false
		if not _taken.has(c):
			_taken[c] = []
		(_taken[c] as Array).append(Vector3(p.x, p.y, half))
	# Flat things lie under those that stand up.
	var key := p.y - (0.6 if float(piece["tall"]) < 0.08 else 0.0)
	_laid.append([p, piece, tone, key])
	return true


## Any place in the yard or at most `reach` outside.
func _somewhere(reach: float) -> Vector2:
	var h := _map.play_half + Vector2(reach, reach)
	while true:
		var p := Vector2(_rng.randf_range(-h.x, h.x), _rng.randf_range(-h.y, h.y))
		if _map.outline.is_empty() or _outside(p) <= reach:
			return p
	return Vector2.ZERO


## The size of all that ground.
func _area(reach: float) -> float:
	if _map.outline.is_empty():
		return (_map.play_half.x + reach) * (_map.play_half.y + reach) * 4.0
	var around := 0.0
	var inside := 0.0
	for i in _map.outline.size():
		var a := _map.outline[i]
		var b := _map.outline[(i + 1) % _map.outline.size()]
		around += a.distance_to(b)
		inside += a.cross(b) * 0.5
	return absf(inside) + around * reach + PI * reach * reach


func _strew() -> void:
	var reach := _map.size.x * 0.5 - _map.play_half.x - 1.5
	var area := _area(reach)

	# The big things first, so that the small ones find their places between
	# them: at the foot of the walls, where nobody walks, and on the bank.
	for i in int(area * 1.1):
		var p := _somewhere(reach)
		var out := _outside(p)
		var tone := _rng.randf_range(0.85, 1.10)
		if out > 0.0:
			if out < 26.0 and _rng.randf() < 0.16:
				_lay(p, _pick("junk", 9.0, 9.0, BIG), 0.80, tone * 0.95)
			continue
		var clear := _map.clearance_at(p)
		if clear < 0.35 or clear > WALK or _near_flag(p, 1.0):
			continue
		var patch := smoothstep(-0.15, 0.30, _noise.get_noise_2d(p.x * 1.6 + 90.0, p.y * 1.6))
		if _rng.randf() < 0.10 + 0.42 * patch:
			var piece := _pick("junk", clear * 2.0 + 0.5, 9.0, BIG * 0.8)
			_lay(p, piece, 0.82, tone)

	# Junk: thick along whatever stands and on the bank outside.
	for i in int(area * 2.2):
		var p := _somewhere(reach)
		var out := _outside(p)
		var tone := _rng.randf_range(0.82, 1.12)
		if out > 0.0:
			var heap := 0.55 + 0.45 * _noise.get_noise_2d(p.x, p.y) * 2.0
			if _rng.randf() < clampf(heap, 0.12, 1.0) * lerpf(0.85, 0.30, smoothstep(12.0, 30.0, out)):
				_lay(p, _pick("junk"), 0.62, tone * 0.95)
			continue
		if _near_flag(p, 0.5):
			continue
		var clear := _map.clearance_at(p)
		if clear < 0.15:
			continue
		var litter := _read(_sect, p).b
		var c := _read(_ctrl, p)
		var slab := _slab_at(p)
		var chance := pow(litter, 1.6) * (0.50 if not slab else 0.10) * (1.0 - 0.75 * c.r)
		chance += 0.010 * (1.0 - c.r) * (0.4 if slab else 1.0)
		if _rng.randf() > chance:
			continue
		var walk := clear > WALK
		var piece := _pick("junk", SMALL if walk else 9.0, LOW if walk else 9.0)
		if not piece.is_empty() and float(piece["wide"]) * 0.42 > clear + 0.25:
			continue
		_lay(p, piece, 0.80, tone)

	# Small change: nuts, bolts, caps, bones, papers.
	for i in int(area * 1.6):
		var p := _somewhere(reach)
		var out := _outside(p)
		var tone := _rng.randf_range(0.80, 1.15)
		if out > 0.0:
			if out < 16.0 and _rng.randf() < 0.35:
				_lay(p, _pick("bits"), 0.7, tone)
			continue
		var clear := _map.clearance_at(p)
		if clear < 0.1 or _near_flag(p, -2.0):
			continue
		var litter := _read(_sect, p).b
		var c := _read(_ctrl, p)
		var chance := pow(litter, 1.4) * 0.55 * (1.0 - 0.6 * c.r) + 0.022 + (0.012 if _slab_at(p) else 0.0)
		if _rng.randf() < chance:
			_lay(p, _pick("bits", 9.0, LOW if clear > WALK else 9.0), 0.8, tone)

	# Stones, most where the sand of a road meets the earth.
	for i in int(area * 1.2):
		var p := _somewhere(12.0)
		var clear := _map.clearance_at(p)
		var out := _outside(p)
		if out <= 0.0 and (clear < 0.1 or _near_flag(p, -1.0) or _slab_at(p)):
			continue
		var c := _read(_ctrl, p)
		var verge := smoothstep(0.08, 0.30, c.r) * (1.0 - smoothstep(0.50, 0.85, c.r))
		var patch := smoothstep(0.05, 0.40, _noise.get_noise_2d(p.x * 2.0 + 300.0, p.y * 2.0))
		var chance := 0.020 + 0.20 * verge + 0.12 * patch * (1.0 - c.r) + 0.08 * _read(_sect, p).b
		if out > 0.0:
			chance = 0.12
		if _rng.randf() < chance:
			var kind := "gravel" if _rng.randf() < 0.22 else "stone"
			var walk := clear > WALK and out <= 0.0
			_lay(p, _pick(kind, 9.0, LOW if walk else 9.0), 0.75, _rng.randf_range(0.80, 1.15))

	# Weeds: thick where the map says so, thin along the walls.
	for i in int(area * 2.4):
		var p := _somewhere(14.0)
		var out := _outside(p)
		var clear := _map.clearance_at(p)
		if out <= 0.0 and (clear < 0.05 or _near_flag(p, 0.0) or _slab_at(p)):
			continue
		var c := _read(_ctrl, p)
		var edge := (1.0 - smoothstep(0.2, 1.5, clear)) if out <= 0.0 else 0.25
		var chance := 0.55 * smoothstep(0.10, 0.65, c.b) + 0.10 * edge * (1.0 - c.r)
		if _rng.randf() > chance:
			continue
		var roll := _rng.randf()
		var kind := "tuft"
		if c.b > 0.25 and roll > 0.62:
			kind = "clover" if roll < 0.80 else "flower"
		elif roll > 0.94:
			kind = "leaves"
		_lay(p, _pick(kind), 0.42, _rng.randf_range(0.82, 1.15))

	# Grass in the joints of the paving, most of all around its rim.
	var span := int(ceil((_map.play_half.x + _map.play_half.y) * 0.70710678 / TerrainView.SLAB)) + 1
	for cy in range(-span, span + 1):
		for cx in range(-span, span + 1):
			var cell := Vector2i(cx, cy)
			if not _slab(cell):
				continue
			# The four edges of the slab; the two inner ones belong to it alone.
			for side: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)]:
				var rim := not _slab(cell + side)
				if not rim and (side.x > 0 or side.y > 0):
					continue
				var tries := 5 if rim else 2
				for t in tries:
					if _rng.randf() > (0.42 if rim else 0.10):
						continue
					var along := _rng.randf()
					var q := Vector2(cell) + (Vector2(maxf(side.x, 0.0), along) if side.x != 0 else Vector2(along, maxf(side.y, 0.0)))
					var p := _slab_mid(q)
					if _map.clearance_at(p) < 0.05 or _outside(p) > 0.0 or _near_flag(p, 0.0):
						continue
					var small := _pick("tuft", 0.95 if rim else 0.60)
					_lay(p, _pick("flower") if _rng.randf() < 0.10 else small, 0.35, _rng.randf_range(0.80, 1.05))


# --- Putting it together ------------------------------------------------------------------

func _build() -> YardLitter:
	_laid.sort_custom(func(a: Array, b: Array) -> bool: return float(a[3]) < float(b[3]))
	var squares := {}
	for l in _laid:
		var c := Vector2i(((l[0] as Vector2) / CHUNK).floor())
		if not squares.has(c):
			squares[c] = []
		(squares[c] as Array).append(l)
	var out := YardLitter.new()
	var keys := squares.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for c: Vector2i in keys:
		out.meshes.append(_square(squares[c]))
	return out


func _square(laid: Array) -> ArrayMesh:
	var n := laid.size()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(n * 4)
	uvs.resize(n * 4)
	colours.resize(n * 4)
	indices.resize(n * 6)
	var toward := Vector3(0.0, sin(PITCH), cos(PITCH))
	for i in n:
		var at: Vector2 = laid[i][0]
		var piece: Dictionary = laid[i][1]
		var tone: float = laid[i][2]
		var lo := at + Vector2(float(piece["x"]), float(piece["z"]))
		var size := Vector2(float(piece["w"]), float(piece["d"]))
		var corner: Array[Vector3] = []
		for k in 4:
			var p := lo + size * Vector2(float(k & 1), float(k >> 1))
			corner.append(Vector3(p.x, _map.height_at(p.x, p.y), p.y))
		# Raised just enough that no bump of the ground shows through.
		var rise := 0.0
		for sz in 5:
			for sx in 5:
				var f := Vector2(sx, sz) / 4.0
				var p := lo + size * f
				var own := lerpf(lerpf(corner[0].y, corner[1].y, f.x), lerpf(corner[2].y, corner[3].y, f.x), f.y)
				rise = maxf(rise, _map.height_at(p.x, p.y) - own)
		var off := toward * (rise / toward.y + 0.05)
		var uv := Rect2(float(piece["uv"][0]), float(piece["uv"][1]), float(piece["uv"][2]), float(piece["uv"][3]))
		var grows: bool = piece["kind"] in ["tuft", "flower"]
		var near := _read(_ctrl, at).a if _outside(at) <= 0.0 else 1.0
		for k in 4:
			var v := i * 4 + k
			verts[v] = corner[k] + off
			uvs[v] = (uv.position + uv.size * Vector2(float(k & 1), float(k >> 1))) / _atlas
			# Red: how open it lies. Green: how much it sways, only at the
			# top. Blue: its own brightness, half as bright to twice.
			colours[v] = Color(near, 1.0 if grows and k < 2 else 0.0, clampf(tone * 0.5, 0.0, 1.0), 1.0)
		for k in 6:
			indices[i * 6 + k] = i * 4 + [0, 1, 3, 0, 3, 2][k]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
