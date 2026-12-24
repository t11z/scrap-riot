extends SceneTree
## Turns the painted portraits of the opponents, of the coach and of the four
## gangs (assets/meshy/ui_NAME) into the pictures the game shows: drops the specks
## that taking the background away has left, cuts off the empty rim and brings
## all of them to one height.
##
##   godot --headless --path game --quit-after 3 --script res://tools/cut_portraits.gd [-- NAME ...]

const NAMES: Array[String] = [
	"easy", "easy_beaten", "medium", "medium_beaten", "hard", "hard_beaten", "coach", "coach_proud",
	"easy_rat", "easy_rat_beaten", "medium_opossum", "medium_opossum_beaten", "hard_crow", "hard_crow_beaten",
	"boss_raccoon", "boss_crow", "boss_rat", "boss_opossum",
]
const HEIGHT := 720
## The picture is looked through in squares of this many pixels.
const CELL := 4
## A loose piece is a speck when it nowhere gets more solid than this, or
## when it has no white border around it as a sticker has: less than this
## part of it is white.
const SOLID := 0.9
const WHITE := 0.06


func _initialize() -> void:
	var source := ProjectSettings.globalize_path("res://").path_join("../assets/meshy")
	var wanted := OS.get_cmdline_user_args()
	for name in NAMES:
		if not wanted.is_empty() and not wanted.has(name):
			continue
		var img := Image.load_from_file(source.path_join("ui_%s/image_0.png" % name))
		img.convert(Image.FORMAT_RGBA8)
		var dropped := _drop_specks(img)
		var used := img.get_used_rect()
		img = img.get_region(used)
		img.fix_alpha_edges()
		img.resize(roundi(float(HEIGHT) * float(img.get_width()) / float(img.get_height())), HEIGHT, Image.INTERPOLATE_LANCZOS)
		var target := "res://assets/ui/portrait_%s.png" % name
		img.save_png(target)
		print("%s: %d x %d, %d specks dropped" % [target, img.get_width(), img.get_height(), dropped])
	quit()


func _drop_specks(img: Image) -> int:
	var w := img.get_width() / CELL
	var h := img.get_height() / CELL
	var peak := PackedFloat32Array()
	peak.resize(w * h)
	var white := PackedFloat32Array()
	white.resize(w * h)
	for y in h:
		for x in w:
			var most := 0.0
			var light := 0
			for dy in CELL:
				for dx in CELL:
					var c := img.get_pixel(x * CELL + dx, y * CELL + dy)
					most = maxf(most, c.a)
					light += int(c.a > 0.8 and minf(minf(c.r, c.g), c.b) > 0.78)
			peak[y * w + x] = most
			white[y * w + x] = float(light) / float(CELL * CELL)
	var seen := PackedByteArray()
	seen.resize(w * h)
	var dropped := 0
	for start in w * h:
		if seen[start] != 0 or peak[start] < 0.02:
			continue
		var piece := PackedInt32Array([start])
		seen[start] = 1
		var most := 0.0
		var light := 0.0
		var at := 0
		while at < piece.size():
			var c := piece[at]
			at += 1
			most = maxf(most, peak[c])
			light += white[c]
			for n: int in [c - 1 if c % w > 0 else -1, c + 1 if c % w < w - 1 else -1, c - w, c + w]:
				if n >= 0 and n < w * h and seen[n] == 0 and peak[n] >= 0.02:
					seen[n] = 1
					piece.append(n)
		if most >= SOLID and light / float(piece.size()) >= WHITE:
			continue
		dropped += 1
		for c in piece:
			img.fill_rect(Rect2i(c % w * CELL, c / w * CELL, CELL, CELL), Color(1, 1, 1, 0))
	return dropped
