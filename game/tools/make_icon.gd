extends SceneTree
## Makes the icon of the game (assets/ui/icon.png) from the face that is on
## the flags (assets/meshy/c_flag_mark): ink and paper on a plate in the
## orange of the first gang. A browser shows it 16 pixels wide in a tab, so
## the face fills the plate and has nothing around it.
##
##   godot --headless --path game --quit-after 3 --script res://tools/make_icon.gd

const SOURCE := "../assets/meshy/c_flag_mark/image_0.png"
const TARGET := "res://assets/ui/icon.png"
const SIZE := 256
## How much of the plate's width the face takes, and how round the corners are.
const FACE := 0.95
const ROUND := 0.2
const PAPER := Color(1.0, 0.957, 0.863)
const INK := Color(0.17, 0.11, 0.08)
## The face is looked through at this size. The bitten ear leaves a gap of
## some pixels in its outline.
const N := 512
const GAP := 7
## Samples for a pixel, along each side.
const FINE := 6


func _initialize() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://").path_join(SOURCE))
	img.convert(Image.FORMAT_L8)
	img.resize(N, N, Image.INTERPOLATE_LANCZOS)
	var grey := img.get_data()
	var ink := PackedByteArray()
	ink.resize(N * N)
	var face := Rect2i()
	for i in N * N:
		if grey[i] < 128:
			ink[i] = 1
			var here := Rect2i(i % N, i / N, 1, 1)
			face = here if face.size == Vector2i.ZERO else face.merge(here)
	var outside := _grown(_outside(_grown(ink)))
	var plate := Palette.gang(0)
	var scale := FACE / float(face.size.x)
	var middle := Vector2(face.get_center())
	var out := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var sum := Color(0.0, 0.0, 0.0, 0.0)
			for k in FINE * FINE:
				var at := (Vector2(x, y) + (Vector2(k % FINE, k / FINE) + Vector2(0.5, 0.5)) / FINE) / SIZE - Vector2(0.5, 0.5)
				var c := Color(plate, 1.0 if _on_plate(at) else 0.0)
				var p := Vector2i((at / scale + middle).floor())
				if Rect2i(0, 0, N, N).has_point(p):
					var i := p.y * N + p.x
					if ink[i] == 1:
						c = INK
					elif outside[i] == 0:
						c = PAPER
				sum += Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
			if sum.a > 0.0:
				out.set_pixel(x, y, Color(sum.r / sum.a, sum.g / sum.a, sum.b / sum.a, sum.a / float(FINE * FINE)))
	out.save_png(TARGET)
	print("%s: %d x %d" % [TARGET, SIZE, SIZE])
	quit()


static func _on_plate(at: Vector2) -> bool:
	var from_corner := (at.abs() - Vector2.ONE * (0.5 - ROUND)).max(Vector2.ZERO)
	return from_corner.length() <= ROUND


## What can be reached from the corner without crossing a line.
static func _outside(wall: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(N * N)
	out[0] = 1
	var queue := PackedInt32Array([0])
	while not queue.is_empty():
		var i := queue[queue.size() - 1]
		queue.resize(queue.size() - 1)
		var at := Vector2i(i % N, i / N)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var to := at + step
			var j := to.y * N + to.x
			if Rect2i(0, 0, N, N).has_point(to) and out[j] == 0 and wall[j] == 0:
				out[j] = 1
				queue.append(j)
	return out


## The same marks, wider by GAP to every side.
static func _grown(marks: PackedByteArray) -> PackedByteArray:
	# A copy: a packed array that is handed over stays the caller's own.
	var out := marks.duplicate()
	for stride: int in [1, N]:
		var from := out.duplicate()
		for i in N * N:
			if from[i] == 0:
				continue
			var along := i / stride % N
			for k in range(maxi(-GAP, -along), mini(GAP, N - 1 - along) + 1):
				out[i + k * stride] = 1
	return out
