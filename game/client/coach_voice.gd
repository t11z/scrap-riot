class_name CoachVoice
extends Node
## Granny Sprocket, heard: what she says in the lesson is also spoken, in the
## language of the display. The text stays in her bubble.
##
## A recording is DIR/LANGUAGE/KEY.ogg, KEY being the key of the text;
## lines.json beside them tells for each what is said and how long it takes
## (tools/audio/build_voice.py makes both). In the browser the page fetches and
## plays them, as it does the music (tools/web/music.js): there they are not
## part of the game, and nobody loads them who does not take the lesson.
##
## What has no recording stays a text and nothing else.

const DIR := "res://assets/voice/"
const BUS := &"Coach"
## Her level next to that of the effects.
const LEVEL_DB := -3.0
## A tune of the display goes first, but she does not wait for ever.
const MANNERS := 3.0
## Whoever is faster than she is cuts her short, within so many seconds.
const HUSH := 0.16

## Whose tunes she lets finish first.
var sound: SoundBank = null
## Print every line that starts.
var chatty := false

## language: { key: { "text", "seconds" } }
var _lines: Dictionary = {}
var _key := ""
## What the page may fetch while she speaks.
var _next := ""
## Seconds until she begins, and those she then still speaks.
var _due := 0.0
var _left := 0.0
var _manners := 0.0
var _on_page := OS.has_feature("web")
var _player: AudioStreamPlayer = null
var _fade: Tween = null
var _db := INF


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var file := DIR + "lines.json"
	if FileAccess.file_exists(file):
		_lines = JSON.parse_string(FileAccess.get_file_as_string(file))
	if _on_page:
		return
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	_player = AudioStreamPlayer.new()
	_player.bus = BUS
	add_child(_player)


func _exit_tree() -> void:
	if _on_page:
		hush()


static func language() -> String:
	return TranslationServer.get_locale().left(2)


func has(key: String) -> bool:
	return _lines.has(language()) and _lines[language()].has(key)


## Says the text with this key, `delay` seconds from now and after the tunes
## of the display, for which she waits up to `manners` seconds. `next` is what
## probably follows.
func say(key: String, delay: float = 0.0, next: String = "", manners: float = MANNERS) -> void:
	hush()
	if not has(key):
		return
	_key = key
	_next = next
	_due = maxf(delay, 0.001)
	_manners = manners


## She breaks off.
func hush() -> void:
	if _left > 0.0:
		if _on_page:
			JavaScriptBridge.eval("window.scrapRiotMusic && window.scrapRiotMusic.hush(%.2f)" % HUSH, true)
		elif is_inside_tree():
			_fade = create_tween().set_ignore_time_scale()
			_fade.tween_property(_player, "volume_linear", 0.0, HUSH)
			_fade.tween_callback(_player.stop)
	_key = ""
	_due = 0.0
	_left = 0.0


## She can be heard right now: everything else steps back.
func is_speaking() -> bool:
	return _left > 0.0


## She says something or is about to.
func is_busy() -> bool:
	return _key != ""


func _process(delta: float) -> void:
	_set_level()
	step(delta / maxf(Engine.time_scale, 0.01), get_tree().paused)


## So many real seconds go by; the match may be standing still.
func step(real: float, paused: bool) -> void:
	if _key == "":
		return
	if paused:
		# Whoever stops the match wants to hear the line again afterwards.
		if _left > 0.0:
			var again := _key
			var then := _next
			hush()
			_key = again
			_next = then
			_due = 0.3
		return
	if _due > 0.0:
		_due -= real
		if _due > 0.0:
			return
		if sound != null and not sound.is_quiet() and _manners > 0.0:
			_manners -= real
			_due = 0.001
		else:
			_due = 0.0
			_begin()
		return
	_left -= real
	if _left <= 0.0:
		_key = ""


func _begin() -> void:
	var lang := language()
	if not has(_key):
		_key = ""
		return
	_left = float(_lines[lang][_key]["seconds"])
	if chatty:
		print("sound coach %s %s, %.1f s" % [lang, _key, _left])
	if _on_page:
		var wish := {"name": "%s/%s" % [lang, _key], "next": "%s/%s" % [lang, _next] if has(_next) else ""}
		JavaScriptBridge.eval("window.scrapRiotMusic && window.scrapRiotMusic.say(%s)" % JSON.stringify(wish), true)
		return
	var path := "%s%s/%s.ogg" % [DIR, lang, _key]
	if not ResourceLoader.exists(path):
		return
	if _fade != null:
		_fade.kill()
	_player.stop()
	_player.stream = load(path)
	_player.volume_linear = 1.0
	_player.play()


func _set_level() -> void:
	var db := GameSettings.effects_db() + LEVEL_DB
	if is_equal_approx(db, _db):
		return
	_db = db
	if _on_page:
		JavaScriptBridge.eval("window.scrapRiotMusic && window.scrapRiotMusic.voice(%.4f)" % db_to_linear(db), true)
	else:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), db)
