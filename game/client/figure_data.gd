class_name FigureData
extends Resource
## One kind of figure, baked for the crowd renderer by tools/bake_figures.gd:
## a mesh whose second UV set names a column of the animation images (x) and
## tells gear from fur (y is 1 on gear), the images with one row per frame,
## and the list of clips in them.

@export var mesh: ArrayMesh = null
## The same figure with fewer triangles, the lightest last, for when it is
## small on screen, and how far each strays from the full shape at most, in
## the units of the mesh.
@export var lighter: Array[ArrayMesh] = []
@export var lighter_off: PackedFloat32Array = PackedFloat32Array()
## The same figure once more with hardly any triangles, for the shadow it
## throws.
@export var outline: ArrayMesh = null
## The images of its animation, packed as PNG, which makes use of how little
## changes from one frame to the next: see places() and sides().
@export var packed_places: PackedByteArray = PackedByteArray()
@export var packed_sides: PackedByteArray = PackedByteArray()
## Name of the picture with its colours (see Pictures); alpha is how much of
## a texel is paint of the gang.
@export var colours: String = ""
## Frames per second the clips were sampled at.
@export var fps: float = 15.0
## Clip name -> Vector3(first frame, frame count, 1 if it loops).
@export var clips: Dictionary = {}
## Clip name -> frames per second, for clips that have another number.
@export var rates: Dictionary = {}
## A machine or a loose thing: no animation, but its second UV set holds the
## number of the part that a corner belongs to (x, 0 for the body) and how
## open it lies to the light around (y).
@export var solid: bool = false
## The parts that turn: a place on the axle, its direction, and how much of
## each of the three values of an instance goes into the angle.
@export var part_pivots: PackedVector3Array = PackedVector3Array()
@export var part_axes: PackedVector3Array = PackedVector3Array()
@export var part_drives: PackedVector3Array = PackedVector3Array()
## Height of the figure, for marks above its head.
@export var height: float = 2.0


func clip(clip_name: StringName) -> Vector3:
	var c: Variant = clips.get(clip_name)
	if c == null:
		return Vector3(0, 1, 1)
	return c


func has_clip(clip_name: StringName) -> bool:
	return clips.has(clip_name)


## Frames per second of a clip.
func rate(clip_name: StringName) -> float:
	return rates.get(clip_name, fps)


## Seconds a clip takes to play through once.
func seconds(clip_name: StringName) -> float:
	return clip(clip_name).y / rate(clip_name)


func animated() -> bool:
	return not packed_places.is_empty()


## Where every corner is, RGB half floats, one row per frame.
func places() -> Image:
	var bytes := Image.new()
	bytes.load_png_from_buffer(packed_places)
	return Image.create_from_data(bytes.get_width() / 2, bytes.get_height(), false, Image.FORMAT_RGBAH, bytes.get_data())


## The way it faces there (RGB, half and a half around the middle) and how
## much of the light around reaches it (A), 8 bits each.
func sides() -> Image:
	var img := Image.new()
	img.load_png_from_buffer(packed_sides)
	return img


## Keeps the two images. The eight bytes of a place travel as two texels.
func pack(where: Image, facing: Image) -> void:
	packed_places = Image.create_from_data(where.get_width() * 2, where.get_height(), false, Image.FORMAT_RGBA8, where.get_data()).save_png_to_buffer()
	packed_sides = facing.save_png_to_buffer()
