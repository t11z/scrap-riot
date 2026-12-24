class_name GameSettings
extends RefCounted
## What the person at this screen has chosen: language, how loud the effects
## and the music are and how finely the yard is drawn, which opponents were
## beaten here, and what the game has found this computer to manage (see
## AutoScale). Kept in a small file so that it survives a restart. Nothing
## personal is stored.

const PATH := "user://settings.cfg"
const LANGUAGES: Array[String] = ["en", "de"]
## How loud the steps of a volume are, in dB.
const VOLUMES: Array[float] = [-20.0, -13.0, -8.0, -4.0, 0.0]
const SILENT_DB := -80.0

static var language: String = "en"
## Everything one hears but the music: whether one does, and which of VOLUMES
## it has, counted from 1.
static var effects_on: bool = true
static var effects: int = 5
static var music_on: bool = true
static var music: int = 3
## The game should fill the screen (see ScreenMode).
static var fullscreen: bool = false
## The short how-to has been shown once.
static var help_seen: bool = false
## So has what the big riot has more than the little one.
static var big_seen: bool = false
## The tutorial has been played or skipped.
static var lesson_done: bool = false
## The opponents of AiLevels who were beaten at this computer, by their keys.
static var beaten: PackedStringArray = PackedStringArray()
## How much of the rules was played with last at this computer, one of
## RiotSize. Whoever is new begins with the little riot.
static var riot: int = RiotSize.SMALL
## Who played against whom last at this computer, one of Lineup.
static var lineup: int = Lineup.DUEL
## The gang this person plays when alone, one of Animals.
static var animal: int = Animals.RACCOON
## How finely the yard is drawn, a level of Quality.
static var quality: int = Quality.AUTO
## What the game has settled on when that is left to it: one of
## Quality.LOOKS (see AutoScale).
static var view_level: int = 0
## What this person is called when playing with others: two numbers of words
## (see Nickname). Nobody can type a name.
static var nickname: PackedInt32Array = PackedInt32Array()
## Matches to play before AutoScale tries a larger level again.
static var view_rest: int = 0
## Check runs leave the file alone.
static var read_only: bool = false
## As if the game had never been played at this computer.
static var newcomer: bool = false


static func load_all(forced_language: String = "") -> void:
	var cfg := ConfigFile.new()
	var lang := OS.get_locale_language()
	if not newcomer and cfg.load(PATH) == OK:
		lang = String(cfg.get_value("ui", "language", lang))
		effects_on = bool(cfg.get_value("sound", "effects_on", cfg.get_value("ui", "sound", true)))
		effects = clampi(int(cfg.get_value("sound", "effects", effects)), 1, VOLUMES.size())
		music_on = bool(cfg.get_value("sound", "music_on", cfg.get_value("ui", "sound", true)))
		music = clampi(int(cfg.get_value("sound", "music", music)), 1, VOLUMES.size())
		fullscreen = bool(cfg.get_value("ui", "fullscreen", false))
		help_seen = bool(cfg.get_value("ui", "help_seen", false))
		# Once there was nothing but the big one.
		big_seen = bool(cfg.get_value("ui", "big_seen", help_seen))
		lesson_done = bool(cfg.get_value("ui", "lesson_done", false))
		beaten = PackedStringArray(cfg.get_value("match", "beaten", PackedStringArray()))
		riot = riot_in(cfg)
		lineup = Lineup.parse(str(cfg.get_value("match", "lineup", "")))
		animal = Animals.parse(str(cfg.get_value("match", "gang", "")), Animals.RACCOON)
		quality = Quality.parse(String(cfg.get_value("view", "quality", "")))
		view_level = int(cfg.get_value("view", "level", 0))
		view_rest = int(cfg.get_value("view", "rest", 0))
		nickname = PackedInt32Array(cfg.get_value("together", "nickname", PackedInt32Array()))
	if forced_language != "":
		lang = forced_language
	language = lang if LANGUAGES.has(lang) else "en"
	apply()


## What was played last. Before there was a choice it was the big one, so
## whoever has won with it stays there.
static func riot_in(cfg: ConfigFile) -> int:
	var wins := PackedStringArray(cfg.get_value("match", "beaten", PackedStringArray()))
	return RiotSize.parse(String(cfg.get_value("match", "size", "")), RiotSize.SMALL if wins.is_empty() else RiotSize.BIG)


static func apply() -> void:
	TranslationServer.set_locale(language)


static func save() -> void:
	if read_only:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "language", language)
	cfg.set_value("ui", "fullscreen", fullscreen)
	cfg.set_value("ui", "help_seen", help_seen)
	cfg.set_value("ui", "big_seen", big_seen)
	cfg.set_value("ui", "lesson_done", lesson_done)
	cfg.set_value("sound", "effects_on", effects_on)
	cfg.set_value("sound", "effects", effects)
	cfg.set_value("sound", "music_on", music_on)
	cfg.set_value("sound", "music", music)
	cfg.set_value("match", "beaten", beaten)
	cfg.set_value("match", "size", RiotSize.KEYS[riot])
	cfg.set_value("match", "lineup", Lineup.KEYS[lineup])
	cfg.set_value("match", "gang", Animals.NAMES[animal])
	cfg.set_value("view", "quality", Quality.KEYS[quality])
	cfg.set_value("view", "level", view_level)
	cfg.set_value("view", "rest", view_rest)
	cfg.set_value("together", "nickname", nickname)
	cfg.save(PATH)
	Quality.tell_page(quality)


## Whoever knows the ropes needs no page of rules before his first match.
static func finish_lesson() -> void:
	lesson_done = true
	help_seen = true
	save()


static func choose_riot(size: int) -> void:
	riot = size
	save()


static func choose_lineup(which: int) -> void:
	lineup = which
	save()


static func choose_animal(which: int) -> void:
	animal = which
	save()


static func has_beaten(level: int) -> bool:
	return beaten.has(AiLevels.KEYS[level])


static func remember_beaten(level: int) -> void:
	if not has_beaten(level):
		beaten.append(AiLevels.KEYS[level])
		save()


static func next_language() -> void:
	language = LANGUAGES[(LANGUAGES.find(language) + 1) % LANGUAGES.size()]
	apply()
	save()


static func next_quality() -> void:
	quality = (quality + 1) % Quality.KEYS.size()
	if AutoScale.one != null:
		AutoScale.one.begin()
	save()


static func effects_db() -> float:
	return VOLUMES[effects - 1] if effects_on else SILENT_DB


## While it is on.
static func music_db() -> float:
	return VOLUMES[music - 1]


static func toggle_effects() -> void:
	effects_on = not effects_on
	save()


static func toggle_music() -> void:
	music_on = not music_on
	save()


## Chooses one of VOLUMES, counted from 1. Who does so wants to hear it.
static func set_effects(step: int) -> void:
	effects = clampi(step, 1, VOLUMES.size())
	effects_on = true
	save()


static func set_music(step: int) -> void:
	music = clampi(step, 1, VOLUMES.size())
	music_on = true
	save()
