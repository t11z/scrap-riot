class_name SocketGuest
extends ServerGuest
## Somebody at the other end of a WebSocket.

## Nobody needs longer to shake hands, and nobody clicks this often.
const HANDSHAKE_MS := 8000
const WORDS_A_SECOND := 60
## A page that never enters a room does not hold its line for ever.
const IDLE_MS := 600000
## Seconds between two signs of life asked for. Whoever owes one when the
## next is due is gone.
const HEARTBEAT := 4.0
## Nobody owes one before the first word. On a slow computer the first picture
## of the game holds the page for many seconds, and until the page has noticed
## that the line is open the browser answers nothing in its name.
const FIRST_WORD_MS := 60000

var hall: ServerHall
var peer := WebSocketPeer.new()
var gone := false

var _open := false
## The hall knows of this one.
var _inside := false
var _since := 0
var _count_from := 0
var _count := 0


func _init(p_hall: ServerHall, stream: StreamPeerTCP, now: int) -> void:
	hall = p_hall
	_since = now
	peer.inbound_buffer_size = 1 << 14
	peer.outbound_buffer_size = 1 << 18
	peer.max_queued_packets = 256
	if peer.accept_stream(stream) != OK:
		gone = true


## `trust_proxy`: the address of the line is named by the web server in
## front, which adds it to the query. Otherwise it is the other end's.
func poll(now: int, trust_proxy: bool) -> void:
	peer.poll()
	match peer.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			if now - _since > HANDSHAKE_MS:
				_go()
		WebSocketPeer.STATE_OPEN:
			if not _open:
				_open = true
				_since = now
				peer.set_no_delay(true)
				var asked := _query(peer.get_requested_url())
				origin = hash(asked.get("from", "") if trust_proxy else peer.get_connected_host())
				if asked.get("v", "") != NetCodec.fingerprint():
					_turn_away(NetProtocol.NO_VERSION)
					return
				_inside = hall.come(self)
				if not _inside:
					_turn_away(NetProtocol.NO_SPACE)
					return
			if _inside:
				_listen(now)
			if room != null:
				_since = now
			elif now - _since > (IDLE_MS if peer.heartbeat_interval > 0.0 else FIRST_WORD_MS):
				peer.close(1000, "idle")
		WebSocketPeer.STATE_CLOSED:
			_go()


func _listen(now: int) -> void:
	if now - _count_from >= 1000:
		_count_from = now
		_count = 0
	while peer.get_available_packet_count() > 0:
		var data := peer.get_packet()
		peer.heartbeat_interval = HEARTBEAT
		_count += 1
		if _count > WORDS_A_SECOND:
			_turn_away(NetProtocol.NO_HURRY)
			hall.lose(self)
			return
		if peer.was_string_packet():
			var words := JSON.new()
			if words.parse(data.get_string_from_utf8()) == OK and words.data is Dictionary:
				hall.hear(self, words.data)
				if words.data.get("t") is String and words.data["t"] == "leave":
					peer.close(1000, "bye")
					return
		else:
			hall.take(self, data)


func tell(message: Dictionary) -> void:
	if peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		peer.send_text(JSON.stringify(message))


func push(frame: PackedByteArray) -> void:
	if peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		peer.send(frame)


## Hangs up. The reason has to go with that: a word sent just before would
## not arrive any more.
func _turn_away(why: String) -> void:
	peer.close(NetLink.REFUSED, why)


func _go() -> void:
	if not gone:
		gone = true
		if _inside:
			hall.go(self)


static func _query(url: String) -> Dictionary:
	var out := {}
	var at := url.find("?")
	if at >= 0:
		for part in url.substr(at + 1).split("&", false):
			var eq := part.find("=")
			if eq > 0:
				out[part.left(eq)] = part.substr(eq + 1).uri_decode()
	return out
