extends SceneTree

const Zip := preload("res://addons/LPCAnimatedSprite/LPCZip.gd")
const PATH := "user://test_zip.zip"

func _initialize() -> void:
	var files := {
		"a/text.txt": "hello".repeat(500).to_utf8_buffer(),
		"a/ação.txt": "utf8".to_utf8_buffer(),
		"a/empty.txt": PackedByteArray(),
		"sheet.png": FileAccess.get_file_as_bytes("res://addons/LPCAnimatedSprite/icon2d.png")
	}
	var packer := ZIPPacker.new()
	packer.open(PATH)
	for path: String in files:
		packer.start_file(path)
		packer.write_file(files[path])
		packer.close_file()
	packer.close()
	var zip := Zip.new()
	assert(zip.open(PATH) == OK)
	# Recent versions of ZIPPacker also add the folder.
	zip.entries.erase("a/")
	assert(zip.entries.size() == files.size())
	for path: String in files:
		assert(zip.read_file(path) == files[path], path)
	assert(zip.read_file("missing").is_empty())
	assert(zip.open("res://project.godot") == ERR_FILE_CORRUPT)
	assert(zip.open("user://missing.zip") != OK)
	DirAccess.remove_absolute(PATH)
	print("PASS zip")
	# Optional: compare a sample of a real archive against ZIPReader.
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var reader := ZIPReader.new()
		assert(reader.open(args[0]) == OK)
		var start := Time.get_ticks_usec()
		assert(zip.open(args[0]) == OK)
		print("index: %d ms" % ((Time.get_ticks_usec() - start) / 1000))
		var names := reader.get_files()
		assert(Array(names) == zip.entries.keys())
		for i in range(0, names.size(), names.size() / 150):
			assert(reader.read_file(names[i]) == zip.read_file(names[i]), names[i])
		print("PASS archive")
	quit()
