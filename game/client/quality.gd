class_name Quality
## How finely the yard is drawn. The person at the screen can pick one of
## three levels or leave it to the game, which is how it starts: AutoScale
## then goes along LOOKS until the game runs fluidly.

const AUTO := 0
const HIGH := 1
const MEDIUM := 2
const LOW := 3
const KEYS: Array[String] = ["auto", "high", "medium", "low"]

## Ways to draw the yard, from the finest to the lightest.
##   part     the part of the window's width and height it is drawn at
##   smooth   how often its edges are sampled
##   shadows  figures and flags throw shadows in the sun; without them the
##            dark spot under each figure is deeper instead
## Measured at 1920x1080 on weak integrated graphics with 76 troops in the
## picture: see the README.
const LOOKS: Array[Dictionary] = [
	{"part": 1.0, "smooth": Viewport.MSAA_4X, "shadows": true},
	{"part": 0.8, "smooth": Viewport.MSAA_2X, "shadows": true},
	{"part": 0.65, "smooth": Viewport.MSAA_2X, "shadows": false},
	{"part": 0.5, "smooth": Viewport.MSAA_2X, "shadows": false},
]


## The look a level chosen by hand stands for.
static func look_of(level: int) -> int:
	return level - HIGH


## The level a look belongs to: the last looks are all low.
static func level_of(look: int) -> int:
	return mini(look + HIGH, LOW)


static func parse(key: String) -> int:
	return maxi(KEYS.find(key), AUTO)


## Key of the text on the button that changes it. It also says what the game
## has settled on by itself.
static func text_key() -> String:
	if GameSettings.quality != AUTO:
		return "GRAPHICS_" + KEYS[GameSettings.quality].to_upper()
	var look := AutoScale.one.level if AutoScale.one != null else 0
	return "GRAPHICS_AUTO_" + KEYS[level_of(look)].to_upper()


## Has the yard drawn this way from the next picture on.
static func use(look: int) -> void:
	var l := LOOKS[look]
	YardPicture.part = float(l["part"])
	YardPicture.smooth = l["smooth"]
	YardPicture.shadows = bool(l["shadows"])


## Tells the page around the game whether to bring the large textures at
## half their size, which it can only do when the game starts. They make up
## most of what the game takes of a graphics card's memory, and at the low
## level hardly a pixel of the full size is ever seen.
static func tell_page(level: int) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try { localStorage.setItem('scrapRiotPictures', '%s'); } catch (e) {}" % KEYS[level], true)
