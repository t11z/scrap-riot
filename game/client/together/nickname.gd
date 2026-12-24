class_name Nickname
extends RefCounted
## What people are called while they play together: two words from lists in
## the language file, put together to one. On the line they are numbers (see
## NetProtocol), so everybody reads a name in the own language.


static func text(words: Variant) -> String:
	if words is Array or words is PackedInt32Array:
		if words.size() == 2:
			return String(TranslationServer.translate("NAME_A_%d" % int(words[0]))) + String(TranslationServer.translate("NAME_B_%d" % int(words[1])))
	return ""


## The name on a seat (see NetSession.room): a person's, the opponent's who
## plays there himself, or that of a gang which is only as good as he is.
static func of_seat(seat: Dictionary) -> String:
	if seat.get("person", false):
		return text(seat["name"])
	if not seat.get("himself", true):
		return String(TranslationServer.translate(Animals.text(int(seat["animal"]))))
	return String(TranslationServer.translate(AiLevels.text(int(seat.get("level", 0)), "NAME")))
