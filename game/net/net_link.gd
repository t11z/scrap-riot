class_name NetLink
extends Node
## The browser's line to the server. Opens it, sends and receives, and says
## when it breaks. What is said over it is NetSession's business.

signal opened
signal heard(message: Dictionary)
signal frame_arrived(frame: PackedByteArray)
## `why` is empty when the line just broke. When the server hung up because
## it does not want to talk, it says why (NetProtocol.NO_...), and another try
## is no use.
signal broken(why: String)

## Closing codes from here on belong to the server's reasons.
const REFUSED := 4000

## Nobody answers for so long: there is no server.
const KNOCK_SECONDS := 8.0
## The server hangs up after a goodbye. If it does not, so do we.
const GOODBYE_MS := 3000

var address := ""
## Whether the last line broke because nobody was there at all.
var unanswered := false
var _peer: WebSocketPeer = null
var _open := false
var _knocking := 0.0
## Lines that are about to close: [peer, until when it may take].
var _closing: Array = []


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Where the server is: next to the page in the browser, or as the option
## `server` says. A page from somewhere else does not take that option:
## nobody should be led to a foreign server by a link.
static func address_of(options: Dictionary) -> String:
	var wish := String(options.get("server", ""))
	if OS.has_feature("web"):
		var host := str(JavaScriptBridge.eval("window.location.hostname", true))
		var page := str(JavaScriptBridge.eval("new URL('ws', window.location.href.split(/[?#]/)[0]).href.replace(/^http/, 'ws')", true))
		if wish == "" or not host in ["localhost", "127.0.0.1", "[::1]"]:
			return page
	return wish if wish != "" else "ws://127.0.0.1:%d/ws" % NetProtocol.PORT


func open(p_address: String) -> void:
	shut()
	address = p_address
	_peer = WebSocketPeer.new()
	# Everything that comes in while the page is not drawn waits in here.
	_peer.inbound_buffer_size = 1 << 19
	_peer.max_queued_packets = 1 << 11
	_peer.outbound_buffer_size = 1 << 16
	_knocking = 0.0
	unanswered = false
	if _peer.connect_to_url("%s%sv=%s" % [address, "&" if address.contains("?") else "?", NetCodec.fingerprint()]) != OK:
		_break.call_deferred("")


func is_open() -> bool:
	return _open


## Closes the line without a word to anybody here.
func shut() -> void:
	if _peer != null:
		_peer.close()
		_closing.append([_peer, Time.get_ticks_msec() + GOODBYE_MS])
	_peer = null
	_open = false


## Closes it with a last word. The server hangs up when it has heard it: a
## word that arrives together with the end of the line is lost.
func shut_after(message: Dictionary) -> void:
	if _open:
		say(message)
		_closing.append([_peer, Time.get_ticks_msec() + GOODBYE_MS])
		_peer = null
		_open = false
	else:
		shut()


func say(message: Dictionary) -> void:
	if _open:
		_peer.send_text(JSON.stringify(message))


func send(data: PackedByteArray) -> void:
	if _open:
		_peer.send(data)


func _process(delta: float) -> void:
	for line: Array in _closing:
		var peer: WebSocketPeer = line[0]
		peer.poll()
		while peer.get_available_packet_count() > 0:
			peer.get_packet()
		if Time.get_ticks_msec() > line[1]:
			peer.close()
	_closing = _closing.filter(func(line: Array) -> bool: return line[0].get_ready_state() != WebSocketPeer.STATE_CLOSED)
	if _peer == null:
		return
	_peer.poll()
	match _peer.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			# A picture that took long says nothing about the server.
			_knocking += minf(delta, 0.25)
			if _knocking > KNOCK_SECONDS:
				unanswered = true
				_break("")
		WebSocketPeer.STATE_OPEN:
			if not _open:
				_open = true
				if not OS.has_feature("web"):
					# Browsers do so by themselves.
					_peer.set_no_delay(true)
				opened.emit()
			_listen()
		WebSocketPeer.STATE_CLOSED:
			_listen()
			if _peer != null:
				_break(_peer.get_close_reason() if _peer.get_close_code() >= REFUSED else "")


func _listen() -> void:
	# Whoever hears something may shut the line.
	var peer := _peer
	while _peer == peer and peer != null and peer.get_available_packet_count() > 0:
		var data := peer.get_packet()
		if peer.was_string_packet():
			var message: Variant = JSON.parse_string(data.get_string_from_utf8())
			if message is Dictionary:
				heard.emit(message)
		elif NetCodec.is_kind(data, NetCodec.FRAME):
			frame_arrived.emit(data)


func _break(why: String) -> void:
	if _peer == null:
		return
	shut()
	broken.emit(why)
