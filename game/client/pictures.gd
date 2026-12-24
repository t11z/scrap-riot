class_name Pictures
## The large textures of the game by name: "models/b_fort_color" is
## assets/models/b_fort_color.res.
##
## On a PC they lie in the game ready for the graphics card. For the browser
## they would be most of the download, so there they are left out: the page
## fetches them as small ordinary pictures and packs them for the graphics
## card while the engine starts (tools/web/pictures.js, tools/web/build.mjs).
## The game collects them before it builds anything.

const FORMATS: Dictionary[String, Image.Format] = {
	"BC7": Image.FORMAT_BPTC_RGBA,
	"BC5": Image.FORMAT_RGTC_RG,
	"BC1": Image.FORMAT_DXT1,
}
const HOME := "res://assets/%s.res"

## Print every name asked for (a check option, see main.gd).
static var chatty := false

static var _collected: Dictionary[String, Texture2D] = {}


## The texture of this name, or null when there is none.
static func take(name: String) -> Texture2D:
	if chatty:
		print("picture: ", name)
	if _collected.has(name):
		return _collected[name]
	var path := HOME % name
	if not ResourceLoader.exists(path):
		if OS.has_feature("web"):
			push_error("the page brought no picture %s" % name)
		return null
	return load(path) as Texture2D


## Takes over what the page has ready, for about `msec` milliseconds. True
## once nothing is missing any more, which outside the browser is at once.
static func collect(msec: int) -> bool:
	if not OS.has_feature("web"):
		return true
	var until := Time.get_ticks_msec() + msec
	while true:
		# One line about the next picture: "" when none is ready, "done"
		# when there are no more.
		var about := str(JavaScriptBridge.eval("window.scrapRiotPictures ? window.scrapRiotPictures.next() : 'done'", true))
		if about == "done":
			return true
		if about == "":
			return false
		var part := about.split("|")
		var bytes: PackedByteArray = JavaScriptBridge.eval("window.scrapRiotPictures.bytes()", true)
		var img := Image.create_from_data(int(part[2]), int(part[3]), true, FORMATS[part[1]], bytes)
		_collected[part[0]] = ImageTexture.create_from_image(img)
		if Time.get_ticks_msec() >= until:
			return false
	return true
