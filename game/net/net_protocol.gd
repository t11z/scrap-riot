class_name NetProtocol
extends RefCounted
## What the browser and the server have to agree on besides the tables of
## NetCodec. Rooms are talked about in text, one JSON object to a message
## with its kind in "t"; a running match is binary (see NetCodec).
##
## The browser says:
##   open   {name, animal, size}      a new room, please, for a riot of this size
##   join   {code, name, animal, key} into this one; the key gives a seat back
##   name   {name}               be called something else
##   animal {animal}             play another gang, one of Animals
##   seat   {seat}               move to a free seat
##   ready  {}                   the yard is built, the match may begin
##   emote  {id}                 one of EMOTES
##   leave  {}
## and whoever has the room (the one with the crown):
##   fill   {seat, level}        how well the computer plays a free seat
##   lineup {which}              who plays against whom, a word of Lineup
##   size   {which}              how much of the rules, a word of RiotSize
##   kick   {seat}   start {}
##
## The server says:
##   room   everything about the room, whenever something in it changes
##   match  {map, gang, teams, animals, size, lives, build}   a match begins:
##                               build the yard
##   go     {in}                 milliseconds until it starts
##   news   {what, seat}         somebody came, went, or the computer steps in
##   emote  {seat, id}
##   no     {why}                see the refusals below

const PORT := 8061

## Goes up whenever one of these messages changes. A page that still talks in
## the old way is told to load again (see NetCodec.fingerprint).
const TALK := 3

## A name is made of two words from lists, so nobody has to type one and
## nobody can type a bad one. Every screen shows it in its own language.
const NAME_FIRST := 24
const NAME_SECOND := 24

## Without vowels, and without letters that sound or look alike or that make
## something ugly in between.
const CODE_LETTERS := "BDGHKLMPQRTVWX"
const CODE_LENGTH := 4

const EMOTES := 8

# --- Refusals ------------------------------------------------------------------

## The page and the server are not from the same build: load the page again.
const NO_VERSION := "version"
## No room has this code.
const NO_ROOM := "gone"
## All seats are taken by people.
const NO_SEAT := "full"
## The server has as many rooms as it can carry.
const NO_SPACE := "busy"
## Too many tries: wait a little.
const NO_HURRY := "wait"
## Whoever has the room asked this one to leave.
const NO_LONGER := "kicked"
## The same person has come in again from another window.
const NO_ELSEWHERE := "moved"

# --- News ------------------------------------------------------------------------

const JOINED := "joined"
const LEFT := "left"
## Somebody's line broke, or nobody looks at that screen any more: the
## computer has stepped in. And: the person has the gang back.
const REPLACED := "replaced"
const BACK := "back"

# --- States of a room ---------------------------------------------------------------

const LOBBY := "lobby"
const LOADING := "loading"
const PLAYING := "playing"


## The names of the yards this build can play on.
static func yards() -> PackedStringArray:
	var out := PackedStringArray()
	for file in ResourceLoader.list_directory("res://maps"):
		var name := file.get_basename()
		if file.ends_with(".res") and not name.ends_with("_light") and not name.ends_with("_litter"):
			out.append(name)
	out.sort()
	return out


## A whole number out of a message, or `otherwise` when there is none within
## the limits.
static func number(message: Dictionary, field: String, least: int, most: int, otherwise: int = -1) -> int:
	var v: Variant = message.get(field)
	if (v is float or v is int) and is_finite(v) and v >= least and v <= most:
		return int(v)
	return otherwise


## The two words of a name out of a message, or any two.
static func name_in(message: Dictionary) -> PackedInt32Array:
	var v: Variant = message.get("name")
	if v is Array and (v as Array).size() == 2:
		var words := {"a": v[0], "b": v[1]}
		var first := number(words, "a", 0, NAME_FIRST - 1)
		var second := number(words, "b", 0, NAME_SECOND - 1)
		if first >= 0 and second >= 0:
			return PackedInt32Array([first, second])
	return random_name()


static func random_name() -> PackedInt32Array:
	return PackedInt32Array([randi() % NAME_FIRST, randi() % NAME_SECOND])


## What somebody typed or pasted as a code, in the way codes are written.
## Empty when it cannot be one.
static func tidy_code(text: String) -> String:
	var out := ""
	for c in text.to_upper():
		if CODE_LETTERS.contains(c):
			out += c
		elif c.strip_edges() != "" and c != "-":
			return ""
	return out if out.length() == CODE_LENGTH else ""
