extends SceneTree
## Paints rectangles of a picture in its background (the colour and
## transparency of its top left corner): removes stray bits
## that the background removal of a concept picture left behind, before the
## picture is turned into a model.
##
##   godot --headless --path game --quit-after 3 --script res://tools/img_clean.gd -- IN OUT X0,Y0,X1,Y1 [more rects]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("RESULT: FAILED (usage: IN OUT X0,Y0,X1,Y1 ...)")
		quit(1)
		return
	var img := Image.load_from_file(args[0])
	if img == null:
		print("RESULT: FAILED (cannot read ", args[0], ")")
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var back := img.get_pixel(0, 0)
	print("background ", back)
	for i in range(2, args.size()):
		var p := args[i].split(",")
		if p.size() != 4:
			continue
		var r := Rect2i(int(p[0]), int(p[1]), int(p[2]) - int(p[0]), int(p[3]) - int(p[1]))
		img.fill_rect(r, back)
	img.save_png(args[1])
	print("RESULT: OK ", args[1], " ", img.get_width(), "x", img.get_height())
	quit(0)
