extends SceneTree
## The library as a running game uses it: no editor and no imported sprites.

const SAMPLE := "res://example_assets/ulpc"
const PATH := "user://test_library.zip"
const Zip := preload("res://addons/LPCAnimatedSprite/LPCZip.gd")

func _initialize() -> void:
	_run.call_deferred()

func _add(packer: ZIPPacker, folder: String) -> void:
	for file in DirAccess.get_files_at(SAMPLE.path_join(folder)):
		if file.get_extension() in ["png", "json"]:
			packer.start_file("repo-master/" + folder.path_join(file))
			packer.write_file(FileAccess.get_file_as_bytes(SAMPLE.path_join(folder).path_join(file)))
			packer.close_file()
	for child in DirAccess.get_directories_at(SAMPLE.path_join(folder)):
		_add(packer, folder.path_join(child))

func _id(catalog: LPCCatalog, slot: String, index: int) -> String:
	return catalog.items[slot][index].id

func _part(actor: LPCAnimatedSprite2D, slot: String) -> Dictionary:
	return actor.slots[slot][0]

func _run() -> void:
	var packer := ZIPPacker.new()
	packer.open(PATH)
	for folder: String in ["sheet_definitions", "palette_definitions", "spritesheets"]:
		_add(packer, folder)
	# The library spells variants with spaces and their files with underscores.
	packer.start_file("repo-master/sheet_definitions/test_cape.json")
	packer.write_file(JSON.stringify({"name": "Cape", "type_name": "cape", "variants": ["dark red"],
		"layer_1": {"zPos": 5, "male": "cape/test/"}}).to_utf8_buffer())
	packer.close_file()
	packer.start_file("repo-master/spritesheets/cape/test/walk/dark_red.png")
	packer.write_file(Image.create_empty(576, 256, false, Image.FORMAT_RGBA8).save_png_to_buffer())
	packer.close_file()
	packer.close()
	# Exported games read a smaller copy.
	var copy := "user://test_library_small.zip"
	assert(Zip.pack(PATH, copy, func(path: String) -> bool: return path.get_extension() in ["png", "json"]) == OK)
	var full := Zip.new()
	var small := Zip.new()
	assert(full.open(PATH) == OK and small.open(copy) == OK and small.entries.size() > 90)
	for path: String in small.entries:
		assert(small.read_file(path) == full.read_file(path), path)
	var standard := ZIPReader.new()
	assert(standard.open(copy) == OK and standard.get_files().size() == small.entries.size())
	assert(standard.read_file(small.entries.keys()[0]) == small.read_file(small.entries.keys()[0]))
	standard.close()
	print("PASS pack")

	ProjectSettings.set_setting(LPC.SETTING, "user://missing_library.zip")
	var actor := LPCAnimatedSprite2D.new()
	root.add_child(actor)
	print("The next error is expected:")
	assert(not await actor.wear("body", "body"))
	ProjectSettings.set_setting(LPC.SETTING, copy)
	assert(await LPC.ready_library())
	var catalog: LPCCatalog = LPC._catalogs.male
	assert((await LPC.list("weapon")).size() == catalog.items.weapon.size())
	assert((await LPC.list("unknown")).is_empty())

	# Build a character from nothing.
	for slot: String in ["body", "head", "hair"]:
		assert(await actor.wear(slot, _id(catalog, slot, 0)))
	actor.play_animation("walk", "east")
	actor.set_frame_and_progress(4, 0.25)
	assert(await actor.wear("weapon", _id(catalog, "weapon", 0)))
	assert(actor.animation == &"walk_east" and actor.frame >= 4)
	# A piece in memory changes in the same frame, even without await.
	actor.unequip("weapon")
	actor.wear("weapon", _id(catalog, "weapon", 0))
	assert(_part(actor, "weapon").id == _id(catalog, "weapon", 0))
	assert(not await actor.wear("weapon", "does_not_exist"))
	assert(_part(actor, "weapon").id == _id(catalog, "weapon", 0))
	assert(await actor.wear("cape", "test_cape", "dark red"))
	print("PASS wear")

	# The latest request wins.
	LPC._cache.clear()
	LPC._cache_bytes = 0
	actor.wear("armour", _id(catalog, "armour", 0))
	assert(await actor.wear("armour", _id(catalog, "armour", 1)))
	assert(_part(actor, "armour").id == _id(catalog, "armour", 1))
	LPC._cache.clear()
	actor.wear("armour", _id(catalog, "armour", 0))
	actor.unequip("armour")
	for i in 60:
		await process_frame
	assert(not actor.slots.has("armour"))
	print("PASS order of changes")

	assert(await actor.recolor("hair", "ulpc/blue"))
	assert(_part(actor, "hair").colors.hair == "ulpc/blue")
	assert(await actor.wear("hair", _id(catalog, "hair", 1)))
	assert(_part(actor, "hair").colors.hair == "ulpc/blue")
	assert(await actor.recolor("body", "ulpc/bronze", "body"))
	assert(_part(actor, "head").colors.body == "ulpc/bronze")
	assert(await actor.wear("ears", _id(catalog, "ears", 0)))
	assert(_part(actor, "ears").colors.body == "ulpc/bronze")
	assert(not await actor.recolor("hair", "ulpc/not_a_color"))
	actor.tint_slot("hair", Color("abcdef"))
	assert(await actor.recolor("hair", "ulpc/violet") and _part(actor, "hair").tint == Color("abcdef"))
	print("PASS colors")

	# Save and load as JSON. Characters share textures.
	var saved := JSON.stringify(actor.get_outfit())
	var other := LPCAnimatedSprite2D.new()
	root.add_child(other)
	assert(await other.wear_outfit(JSON.parse_string(saved)))
	assert(JSON.stringify(other.get_outfit()) == saved)
	assert(_part(other, "hair").sheets.walk == _part(actor, "hair").sheets.walk)
	LPC._cache.clear()
	LPC._cache_bytes = 0
	other.wear_outfit({"slots": {"body": {"id": _id(catalog, "body", 0)}, "hair": {"id": _id(catalog, "hair", 2)}}})
	other.unequip("hair")
	for i in 60:
		await process_frame
	assert(other.slots.keys() == ["body"])
	print("PASS outfit")

	# A preset from the editor continues to change by code.
	var knight := LPCAnimatedSprite2D.new()
	knight.appearance = load("res://example_assets/knight.tres")
	root.add_child(knight)
	assert(knight.get_outfit().slots.size() == knight.slots.size())
	var before: String = _part(knight, "armour").id
	var leather: String = catalog.items.armour.filter(func(item: Dictionary) -> bool: return item.id != before)[0].id
	assert(await knight.wear("armour", leather) and _part(knight, "armour").id == leather)
	assert(await knight.recolor("hair", "ulpc/blue") and _part(knight, "hair").colors.hair == "ulpc/blue")
	assert(await knight.recolor("body", "ulpc/bronze", "body") and _part(knight, "head").colors.body == "ulpc/bronze")
	knight.free()
	print("PASS editor preset")

	# Limits, icons and credits.
	LPC.cache_mb = 1
	assert(await LPC.preload_items({"weapon": [_id(catalog, "weapon", 0), _id(catalog, "weapon", 1)]}))
	assert(LPC._cache_bytes <= 1048576)
	LPC.cache_mb = 256
	assert(not await LPC.preload_items({"weapon": ["does_not_exist"]}))
	assert(await LPC.icon("weapon", _id(catalog, "weapon", 0)))
	assert((await LPC.colors("hair", _id(catalog, "hair", 0))).hair.has("ulpc/blue"))
	var id := _id(catalog, "weapon", 0)
	assert((await LPC.credits([id])).contains(id) and (await LPC.credits()).length() > (await LPC.credits([id])).length())

	# Freeing a character while its piece loads is safe.
	LPC._cache.clear()
	other.wear("hair", _id(catalog, "hair", 0))
	other.free()
	for i in 30:
		await process_frame
	LPC.close()
	DirAccess.remove_absolute(PATH)
	full.close()
	small.close()
	DirAccess.remove_absolute(copy)
	actor.free()
	print("PASS game")
	quit()
