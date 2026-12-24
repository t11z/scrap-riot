class_name ServerGuest
extends RefCounted
## Somebody the server talks to. How the words travel is up to SocketGuest;
## the tests listen in directly.

## The room this one is in, if any.
var room: ServerRoom = null
## Stands for where the line comes from, to count tries. Never written down.
var origin: int = 0


## Sends a message about rooms (see NetProtocol).
func tell(_message: Dictionary) -> void:
	pass


## Sends a frame of the match.
func push(_frame: PackedByteArray) -> void:
	pass


func refuse(why: String) -> void:
	tell({"t": "no", "why": why})
