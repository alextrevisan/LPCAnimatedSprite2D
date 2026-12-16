@tool
extends EditorExportPlugin
## Adds the library to exported games, without tools, tests and sources.

const OPTION := "lpc/include_library"
const TEMPORARY := "user://lpc_library.export.zip"
const KEEP := ["spritesheets/", "sheet_definitions/", "palette_definitions/"]
const NOTICES := ["CREDITS.csv", "LICENSE"]

func _get_name() -> String:
	return "LPCLibrary"

func _supports_platform(_platform: EditorExportPlatform) -> bool:
	return true

func _get_export_options(_platform: EditorExportPlatform) -> Array[Dictionary]:
	return [{"option": {"name": OPTION, "type": TYPE_BOOL}, "default_value": true}]

static func wanted(path: String) -> bool:
	var relative := path.substr(path.find("/") + 1) if not KEEP.any(path.begins_with) else path
	if relative.get_file() in NOTICES:
		return not relative.contains("/")
	return KEEP.any(relative.begins_with) and relative.get_extension() in ["png", "json"]

func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	# Presets saved without the option have no value in Godot 4.4.
	if get_option(OPTION) == false:
		return
	var source := str(ProjectSettings.get_setting(LPC.SETTING, LPC.DOWNLOAD))
	if not FileAccess.file_exists(source):
		push_warning("LPC: the library was not downloaded. The game can only use saved presets.")
		return
	var error := LPC.Zip.pack(source, TEMPORARY, wanted)
	if error != OK:
		push_error("LPC: could not export the library: " + error_string(error))
		return
	add_file(LPC.BUNDLE, FileAccess.get_file_as_bytes(TEMPORARY), false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMPORARY))
