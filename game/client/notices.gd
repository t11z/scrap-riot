class_name Notices
extends RefCounted
## The licences of the work of others inside the game: the engine, what the
## engine is made of, and the typeface. They ask to be passed on with every
## copy, so a button on the title shows them. The first line says which version
## of the game this is, for whoever reports a mistake.

const TYPEFACE := "res://assets/fonts/OFL.txt"


## Everything as one plain text. The engine knows its own part, so it always
## fits the version that is running.
static func text() -> String:
	var out: PackedStringArray = [
		"SCRAP RIOT %s" % ProjectSettings.get_setting("application/config/version"),
		"",
		"The game is made with the Godot Engine and set in the typeface Fredoka.",
		"Their licences follow, and those of everything inside the engine.",
		"",
		"",
		"GODOT ENGINE",
		"",
		Engine.get_license_text().strip_edges(),
		"",
		"",
		"FREDOKA",
		"",
		FileAccess.get_file_as_string(TYPEFACE).strip_edges(),
		"",
		"",
		"INSIDE THE ENGINE",
	]
	for part: Dictionary in Engine.get_copyright_info():
		out.append("")
		out.append(str(part["name"]))
		for piece: Dictionary in part["parts"]:
			for owner: String in piece["copyright"]:
				out.append("    Copyright " + owner)
			out.append("    Licence: " + str(piece["license"]))
	out.append_array(["", "", "LICENCES NAMED ABOVE"])
	var licences := Engine.get_license_info()
	for name: String in licences:
		out.append_array(["", "", name, "", str(licences[name]).strip_edges()])
	return "\n".join(out) + "\n"


## Shows them: in a tab of its own in the browser, elsewhere as a text file.
static func open() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.open(URL.createObjectURL(new Blob([%s], { type: 'text/plain;charset=utf-8' })), '_blank')" % JSON.stringify(text()), true)
		return
	var file := FileAccess.open("user://licences.txt", FileAccess.WRITE)
	if file == null:
		return
	file.store_string(text())
	file.close()
	if DisplayServer.get_name() != "headless":
		OS.shell_open(ProjectSettings.globalize_path("user://licences.txt"))
