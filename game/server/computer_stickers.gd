class_name ComputerStickers
extends RefCounted
## The stickers that the computers of a room send. Whoever plays alone reads
## what an opponent has to say (see GangAi.spoke). In a room several look on,
## each in a language of his own, and a sticker says it to all of them.
##
## A computer that only looks after the gang of a person sends none: everybody
## would take it for one of his.
##
## All times are milliseconds of the server's clock.

## What is on them (see EmoteArt).
const HAHA := 0
const GREAT := 1
const GRRR := 2
const BOOHOO := 3
const NYAH := 4
const OH_NO := 5
const HELLO := 6
const GOOD_GAME := 7

## What an opponent answers to each of them, one after the other, and what a
## partner does.
const FOE: Array[Array] = [[GRRR, NYAH], [GREAT, HAHA], [NYAH, HAHA], [HAHA, NYAH], [GRRR, HAHA], [NYAH, HAHA], [HELLO], [GOOD_GAME]]
const FRIEND: Array[Array] = [[HAHA], [GREAT], [GRRR], [GREAT], [HAHA], [OH_NO], [HELLO], [GOOD_GAME]]

## An answer takes a moment. The next one comes no sooner than after this,
## and where people are among themselves the computer cuts in less often.
const ANSWER_MS := 1200
const PAUSE_MS := 6000
const PAUSE_AMONG_PEOPLE_MS := 20000
## Not before everybody has read how many lives a headquarters has: the sticker
## of a gang in the middle of the bar would lie over it.
const HELLO_MS := 5500
const END_MS := 3000
## Several who say the same do it one after the other.
const APART_MS := 1000

## What is on its way: when, from which seat, and which one.
var _under_way: Array[Array] = []
var _silent_until := 0
var _answers := 0


func forget() -> void:
	_under_way.clear()
	_silent_until = 0


func send(seat: int, id: int, at: int) -> void:
	_under_way.append([at, seat, id])


## The ones whose time has come: seat and sticker of each.
func due(now: int) -> Array[Array]:
	var out: Array[Array] = []
	for one in _under_way.duplicate():
		if now >= one[0]:
			_under_way.erase(one)
			out.append([one[1], one[2]])
	return out


## A person has sent one, and one of these computers answers. `sides` says who
## is on whose side.
func answer(person: int, id: int, computers: PackedInt32Array, sides: PackedInt32Array, people: int, now: int) -> void:
	if computers.is_empty() or now < _silent_until:
		return
	_silent_until = now + (PAUSE_MS if people < 2 else PAUSE_AMONG_PEOPLE_MS)
	var seat := computers[_answers % computers.size()]
	var words: Array = (FRIEND if sides[seat] == sides[person] else FOE)[id]
	send(seat, words[_answers / computers.size() % words.size()], now + ANSWER_MS)
	_answers += 1


func greet(computers: PackedInt32Array, now: int) -> void:
	for i in computers.size():
		send(computers[i], HELLO, now + HELLO_MS + APART_MS * i)


## How the computers take what has happened in this step of a match.
func watch(world: SimWorld, computers: PackedInt32Array, now: int) -> void:
	for e: Array in world.events:
		match e[0]:
			SimWorld.EV_THROWN_OUT, SimWorld.EV_ELIMINATED:
				if computers.has(e[1]):
					send(e[1], OH_NO if e[0] == SimWorld.EV_THROWN_OUT else BOOHOO, now + ANSWER_MS / 2)
				if computers.has(e[2]):
					send(e[2], HAHA, now + ANSWER_MS * 2)
			SimWorld.EV_MATCH_END:
				for i in computers.size():
					send(computers[i], GOOD_GAME, now + END_MS + APART_MS * i)


## What it would say in words to somebody who plays alone.
func speak(seat: int, kind: String, level: int, now: int) -> void:
	match kind:
		"SWITCH":
			send(seat, OH_NO if level == AiLevels.EASY else NYAH, now)
		"BREAK":
			send(seat, GRRR, now)
