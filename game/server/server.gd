class_name GameServer
extends Node
## The server: takes in browsers over WebSocket, keeps the rooms and runs
## their matches. No graphics, no sound, no files, no memory of anybody.
##
##   godot --headless --path game res://server/server.tscn -- --port=8061
##
##   --port=8061       where it listens
##   --bind=127.0.0.1  for whom: this computer alone, or * for everybody
##   --rooms=40        how many rooms there may be at a time
##   --people=200      how many browsers may be connected
##   --behind-proxy    a web server in front names the address a browser
##                     comes from, as `from` in the query (see
##                     docker/Caddyfile). Only to count wrong codes.
##
##   --short=SECONDS   matches begin with only so much time on the clock, for
##                     check runs
##   --fog=on|off      whether troops that a side does not see stay hidden
##                     from it (usually as the size of the riot has it)
##   --doctrines=all   which doctrines are in play, or some: 0,3 (usually
##                     those of that size)
##   --hold=1,2/0,3    the first gang holds sectors 1 and 2 from the start and
##                     has doctrines 0 and 3 in its slots; once more for the
##                     next gang. For check runs, too
##
## The exported server starts here by itself.

## Lines that have not said yet what they want, beyond the people let in.
const WAITING := 50

var hall: ServerHall = null
## Off when somebody else calls start().
var by_itself := true
var port := NetProtocol.PORT
var behind_proxy := false

var _socket := TCPServer.new()
var _guests: Array[SocketGuest] = []
var _said := ""


func _ready() -> void:
	if not by_itself:
		return
	var bind := "127.0.0.1"
	var most_rooms := 40
	var most_people := 200
	for a in OS.get_cmdline_user_args():
		var value := a.get_slice("=", 1)
		match a.get_slice("=", 0):
			"--port":
				port = int(value)
			"--bind":
				bind = value
			"--rooms":
				most_rooms = maxi(1, int(value))
			"--people":
				most_people = maxi(1, int(value))
			"--behind-proxy":
				behind_proxy = true
			"--short":
				ServerRoom.short = float(value)
			"--fog":
				ServerRoom.fog = value
			"--doctrines":
				ServerRoom.doctrines = HeadStart.doctrines(value)
			"--hold":
				ServerRoom.head_starts.append(value)
	if not start(bind, most_rooms, most_people):
		get_tree().quit(1)


func start(bind: String, most_rooms: int, most_people: int = 200) -> bool:
	hall = ServerHall.new(ServerHall.load_maps())
	hall.most_rooms = most_rooms
	hall.most_people = most_people
	if hall.maps.is_empty():
		printerr("server: no map to play on")
		return false
	var error := _socket.listen(port, bind)
	if error != OK:
		printerr("server: port %d is not to be had: %s" % [port, error_string(error)])
		return false
	print("server: listening on %s:%d, build %s, maps: %s" % [bind, port, NetCodec.fingerprint(), ", ".join(hall.maps.keys())])
	return true


func _process(_delta: float) -> void:
	if not _socket.is_listening():
		return
	var now := Time.get_ticks_msec()
	while _socket.is_connection_available():
		var stream := _socket.take_connection()
		if _guests.size() < hall.most_people + WAITING:
			_guests.append(SocketGuest.new(hall, stream, now))
		else:
			stream.disconnect_from_host()
	for guest in _guests:
		guest.poll(now, behind_proxy)
	_guests = _guests.filter(func(g: SocketGuest) -> bool: return not g.gone)
	hall.poll(now)
	# Awake only as often as there is something to do.
	Engine.max_fps = 60 if hall.playing() > 0 else (30 if not _guests.is_empty() else 10)
	var word := "server: %d rooms, %d of them playing, %d people" % [hall.rooms.size(), hall.playing(), hall.people]
	if word != _said:
		_said = word
		print(word)


func _exit_tree() -> void:
	_socket.stop()
	if hall != null:
		for map: Array in hall.maps.values():
			(map[1] as SimNav).free_rids()
