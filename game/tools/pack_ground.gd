extends SceneTree
## Packs the pictures of the ground, made by the tools under tools/ground,
## into the textures the terrain loads: game/assets/ground/NAME.res.
##
##   godot --headless --path game --quit-after 3 --script res://tools/pack_ground.gd [-- NAME ...]

const SRC := "../build/ground/"
const OUT := "res://assets/ground"
const TILES: Array[String] = ["earth", "sand", "soil", "grass", "slabs", "pieces"]
## Pictures with two numbers per spot in red and green.
const PAIRS: Array[String] = ["pieces_light"]

var _failed := false


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var wanted := OS.get_cmdline_user_args()
	for tile: String in TILES + PAIRS:
		if wanted.is_empty() or wanted.has(tile):
			_pack(tile)
	print("RESULT: %s" % ("FAILED" if _failed else "OK"))
	quit(1 if _failed else 0)


func _pack(tile: String) -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(SRC).path_join(tile + ".png")
	var img := Image.load_from_file(path)
	if img == null:
		push_error("cannot read %s, run the tools under tools/ground first" % path)
		_failed = true
		return
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	var pair := PAIRS.has(tile)
	if pair:
		img.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL)
	else:
		img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
	var tex := PortableCompressedTexture2D.new()
	# Outside the editor the packed picture is dropped after upload unless
	# asked for, and then there is nothing to save.
	tex.keep_compressed_buffer = true
	tex.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_S3TC if pair else PortableCompressedTexture2D.COMPRESSION_MODE_BPTC)
	var out := "%s/%s.res" % [OUT, tile]
	if ResourceSaver.save(tex, out, ResourceSaver.FLAG_COMPRESS) != OK:
		push_error("cannot save %s" % out)
		_failed = true
	print("%s: %d x %d, %d KB" % [out, img.get_width(), img.get_height(), FileAccess.get_file_as_bytes(out).size() / 1024])
