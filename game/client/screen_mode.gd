class_name ScreenMode
extends Node
## Full screen on and off, by one key anywhere in the game or by whoever
## calls `toggle`. What the person wants is kept in GameSettings, so the
## next visit starts the same way.
##
## A browser has rules of its own. It fills the screen only in answer to a
## click or a key, so a wish from the last visit is granted at the first
## one. And Esc is its key for leaving. Browsers that may leave that key to
## the game do so (see scrapRiotScreen in web/shell.html): Esc pauses, and
## holding it leaves. In the others Esc does both, which `left` reports.

## The game fills the screen or no longer does.
signal changed
## The browser has ended the full screen by itself: somebody pressed its
## key for that.
signal left

const KEY := KEY_F

static var _full := false
## The one of this game; checks and tools run without.
static var one: ScreenMode = null

## The computer can fill the screen at all; browsers on some phones cannot.
var possible := true

var _page: JavaScriptObject = null
## Fill the screen as soon as the browser allows it.
var _waiting := false
## The game itself has asked to leave.
var _leaving := false
## Seconds until the next look at how things stand. Asking a page costs a
## little, and nobody notices a fifth of a second here.
var _look_in := 0.0


static func is_full() -> bool:
	return _full


func _init() -> void:
	one = self
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	if OS.has_feature("web"):
		_page = JavaScriptBridge.get_interface("scrapRiotScreen")
		possible = _page != null and bool(_page.possible())
	else:
		possible = DisplayServer.get_name() != "headless"
	_full = _look()
	if possible and GameSettings.fullscreen and not _full:
		if _page != null:
			_waiting = true
		else:
			_fill()


func _exit_tree() -> void:
	if one == self:
		one = null
		_full = false


## Sees keys and clicks before everything else: the browser listens to the
## wish only while it handles them.
func _input(event: InputEvent) -> void:
	if not possible:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY and not (key.ctrl_pressed or key.alt_pressed or key.meta_pressed):
			get_viewport().set_input_as_handled()
			UiKit.sound(&"click")
			toggle()
			return
		if key.keycode != KEY_ESCAPE:
			_grant()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_grant()


func _grant() -> void:
	if _waiting:
		_waiting = false
		if not _full:
			_fill()


## Fills the screen or goes back to the window, and remembers it.
func toggle() -> void:
	_waiting = false
	GameSettings.fullscreen = not _full
	GameSettings.save()
	if _full:
		_leaving = true
		if _page != null:
			_page.leave()
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		_fill()


func _fill() -> void:
	if _page != null:
		_page.fill()
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _look() -> bool:
	if _page != null:
		return bool(_page.full())
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = 0.2
	var now := _look()
	if now == _full:
		return
	_full = now
	var asked := _leaving
	_leaving = false
	changed.emit()
	if not now and not asked:
		left.emit()
