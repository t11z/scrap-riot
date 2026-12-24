extends SceneTree
## Turns the painted sheets of stickers people send each other
## (assets/meshy/ui_emotes*, one for every animal) into the pictures the game
## shows: takes a grey background away and puts the eight of them into cells
## of one size.
##
##   godot --headless --path game --quit-after 3 --script res://tools/cut_emotes.gd

const COLUMNS := 4
const ROWS := 2
const CELL := 320
## The background is no brighter than this and has no colour.
const GROUND := 0.62
const PLAIN := 0.07
## What the white border fades into.
const GREY := 0.505
const BORDER := Color(0.965, 0.945, 0.90)


func _initialize() -> void:
	for animal in Animals.COUNT:
		var from := "../assets/meshy/ui_emotes%s/image_0.png" % ("" if animal == Animals.RACCOON else "_" + Animals.NAMES[animal])
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://").path_join(from))
		var clear := img.detect_alpha() != Image.ALPHA_NONE
		img.convert(Image.FORMAT_RGBA8)
		if not clear:
			_clear_ground(img)
		_cut(img, EmoteArt.path(animal), clear)
	quit()


func _cut(img: Image, target: String, clear: bool) -> void:
	var out := Image.create(CELL * COLUMNS, CELL * ROWS, false, Image.FORMAT_RGBA8)
	var part := Vector2i(img.get_width() / COLUMNS, img.get_height() / ROWS)
	for i in COLUMNS * ROWS:
		var cell := img.get_region(Rect2i(Vector2i(i % COLUMNS, i / COLUMNS) * part, part))
		if clear:
			_drop_dust(cell)
		var used := cell.get_used_rect()
		assert(used.size.x <= CELL and used.size.y <= CELL)
		# All of them stand on the same line.
		var at := Vector2i(i % COLUMNS, i / COLUMNS) * CELL + Vector2i((CELL - used.size.x) / 2, CELL - 6 - used.size.y)
		out.blit_rect(cell, used, at)
		print("sticker %d: %s" % [i, used])
	out.fix_alpha_edges()
	out.save_png(target)
	print(target, " ", out.get_size())


## A picture painted without a background still has a veil here and there that
## nobody sees, and that would count for the size of the sticker.
func _drop_dust(cell: Image) -> void:
	for y in cell.get_height():
		for x in cell.get_width():
			if cell.get_pixel(x, y).a < 0.06:
				cell.set_pixel(x, y, Color(0, 0, 0, 0))


## Everything grey that can be reached from the rim is background, and so is
## a patch of exactly that grey between a paw and a cheek.
func _clear_ground(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var ground := PackedByteArray()
	ground.resize(w * h)
	var todo := PackedInt32Array()
	for x in w:
		todo.append(x)
		todo.append((h - 1) * w + x)
	for y in h:
		todo.append(y * w)
		todo.append(y * w + w - 1)
	for y in range(8, h - 8, 4):
		for x in range(8, w - 8, 4):
			var flat := true
			for d: Vector2i in [Vector2i.ZERO, Vector2i(-4, 0), Vector2i(4, 0), Vector2i(0, -4), Vector2i(0, 4)]:
				var c := img.get_pixel(x + d.x, y + d.y)
				flat = flat and absf(c.g - GREY) < 0.04 and maxf(absf(c.r - c.g), absf(c.b - c.g)) < 0.025
			if flat:
				todo.append(y * w + x)
	while not todo.is_empty():
		var at := todo[todo.size() - 1]
		todo.resize(todo.size() - 1)
		if ground[at] != 0:
			continue
		var c := img.get_pixel(at % w, at / w)
		var most := maxf(maxf(c.r, c.g), c.b)
		if most > GROUND or most - minf(minf(c.r, c.g), c.b) > PLAIN:
			continue
		ground[at] = 1
		var x := at % w
		var y := at / w
		if x > 0:
			todo.append(at - 1)
		if x < w - 1:
			todo.append(at + 1)
		if y > 0:
			todo.append(at - w)
		if y < h - 1:
			todo.append(at + w)
	for y in h:
		for x in w:
			if ground[y * w + x] != 0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var rim := false
			for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var p := Vector2i(x, y) + d
				rim = rim or (p.x >= 0 and p.y >= 0 and p.x < w and p.y < h and ground[p.y * w + p.x] != 0)
			if rim:
				# Halfway between border and background.
				var a := clampf((img.get_pixel(x, y).get_luminance() - GREY) / (BORDER.get_luminance() - GREY), 0.0, 1.0)
				img.set_pixel(x, y, Color(BORDER, a))
