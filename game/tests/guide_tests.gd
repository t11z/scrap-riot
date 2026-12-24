extends RefCounted
## What stands outside the game and has to go along with it: the player guide
## (site/) says what the rules say, and a release finds the version.

const TellRules := preload("res://tools/tell_rules.gd")

var failures: Array[String] = []
var _current: String = ""


func check(cond: bool, what: String) -> void:
	if not cond:
		failures.append("%s: %s" % [_current, what])


func test_guide_knows_the_rules_as_they_are() -> void:
	# Whoever builds the image has only the game, not the guide.
	if not FileAccess.file_exists(TellRules.path()):
		return
	check(FileAccess.get_file_as_string(TellRules.path()) == TellRules.text(), "the rules have changed. Tell the guide: godot --headless --path game --quit-after 3 --script res://tools/tell_rules.gd")


func test_guide_a_release_finds_the_version() -> void:
	# Release Please knows the line by the words behind it, and Godot's editor
	# throws those away whenever it saves the settings of the project.
	var settings := FileAccess.get_file_as_string("res://project.godot")
	var line := settings.get_slice("config/version=", 1).get_slice("\n", 0)
	check(line == "\"%s\" ; x-release-please-version" % ProjectSettings.get_setting("application/config/version"), "put the words ; x-release-please-version back behind config/version in project.godot")
