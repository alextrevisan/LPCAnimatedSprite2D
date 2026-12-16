@tool
extends Button

signal catalog_ready(path: String)
signal notice(text: String)

const URL := "https://codeload.github.com/LiberatedPixelCup/Universal-LPC-Spritesheet-Character-Generator/zip/refs/heads/master"
const CACHE := "user://Universal-LPC.zip"
const PARTIAL := "user://Universal-LPC.zip.part"

var request := HTTPRequest.new()
var downloading := false

func _ready() -> void:
	add_child(request)
	request.download_file = PARTIAL
	request.use_threads = true
	request.request_completed.connect(_complete)
	pressed.connect(_select)
	_idle()

func _idle() -> void:
	set_process(false)
	downloading = false
	text = "Universal LPC" if FileAccess.file_exists(CACHE) else "Download LPC"
	tooltip_text = "Open the local catalog" if FileAccess.file_exists(CACHE) else "Download the full library from GitHub. It becomes available in the editor and in the game. This can take several minutes."

func _select() -> void:
	if downloading:
		request.cancel_request()
		_clear_partial()
		notice.emit("Download canceled.")
	elif FileAccess.file_exists(CACHE):
		catalog_ready.emit(CACHE)
	else:
		var error := request.request(URL)
		if error != OK:
			notice.emit(error_string(error))
			return
		downloading = true
		text = "Cancel"
		set_process(true)

static func progress_text(received: int, total: int) -> String:
	var current := "%.1f MB" % (maxi(received, 0) / 1000000.0)
	var size := "%.1f MB" % (total / 1000000.0) if total > 0 else "unknown total"
	return current + " / " + size

func _process(_delta: float) -> void:
	var progress := progress_text(request.get_downloaded_bytes(), request.get_body_size())
	if tooltip_text != progress:
		tooltip_text = progress
		notice.emit(progress)

func _clear_partial() -> void:
	if FileAccess.file_exists(PARTIAL):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PARTIAL))
	_idle()

func _complete(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if not downloading:
		return
	var valid := false
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var zip := ZIPReader.new()
		if zip.open(PARTIAL) == OK:
			var names := zip.get_files()
			valid = Array(names).any(func(path: String) -> bool: return path.contains("sheet_definitions/") and path.ends_with(".json"))
			zip.close()
	if not valid or DirAccess.rename_absolute(ProjectSettings.globalize_path(PARTIAL), ProjectSettings.globalize_path(CACHE)) != OK:
		_clear_partial()
		notice.emit("Download unavailable. Open a local ZIP of the generator.")
		return
	_idle()
	catalog_ready.emit(CACHE)
