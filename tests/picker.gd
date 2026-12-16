extends SceneTree

const Picker := preload("res://addons/LPCAnimatedSprite/CharacterPicker.gd")

func _initialize() -> void:
	_run.call_deferred()

func _settle(picker: Picker) -> void:
	while picker.jobs.busy():
		await process_frame
	await process_frame
	assert(not picker.loader.visible)

func _geometry(picker: Picker) -> Array:
	return [picker.tree.get_global_rect(), picker._scroll.get_global_rect(),
		picker.viewer.stage.get_global_rect(), picker.get_combined_minimum_size()]

func _regressions(picker: Picker) -> void:
	assert(Picker.Download.progress_text(12500000, 50000000) == "12.5 MB / 50.0 MB")
	assert(Picker.Download.progress_text(1000000, -1) == "1.0 MB / unknown total")
	for width: int in [960, 1750, 830]:
		picker.size.x = width
		for i in 5:
			await process_frame
		var bounds := _geometry(picker)
		assert(picker._scroll.size.x > 100)
		for key: String in ["body", "hair", "shield", "ears", "head", "hair"]:
			picker._focus_slot(key)
			for i in 4:
				await process_frame
				assert(_geometry(picker) == bounds, "Panel changed when selecting " + key)
			await _settle(picker)
			assert(_geometry(picker) == bounds)
	print("PASS stable panels")
	picker._tint(Color("abcdee"))
	picker._color("hair", "ulpc/violet")
	assert(picker.loader.visible and picker.apply.disabled)
	await process_frame
	picker._choose(0)
	picker._choose(2)
	var last: String = picker.matches[2].id
	await _settle(picker)
	var hair: Dictionary = picker.preview.slots.hair[0]
	assert(hair.id == last and hair.colors.hair == "ulpc/violet")
	assert(hair.tint == Color("abcdee") and not picker.apply.disabled)
	assert(hair.sheets.walk is LPCCatalog.Draft)
	picker._choose(1)
	await _settle(picker)
	assert(picker.preview.slots.hair[0].colors.hair == "ulpc/violet")
	assert(picker.preview.slots.hair[0].tint == Color("abcdee"))
	picker._choose(2)
	await process_frame
	picker._remove()
	await _settle(picker)
	assert(not picker.preview.slots.has("hair"))
	print("PASS rapid edits, loader and color preservation")

func _icons(picker: Picker) -> void:
	var icons := Picker.Icons
	for id: String in icons.ALIASES.values() + icons.GROUPS.values() + ["generic"]:
		assert(icons.has_icon(id), "Missing icon " + id)
	for key: String in picker.catalog.items:
		assert(icons.for_slot(key) != icons.texture("generic"), "Generic icon for " + key)
	assert(icons.for_slot("hat_trim") == icons.texture("hat"))
	assert(icons.for_slot("wound_eye_left") == icons.texture("bandage"))
	assert(icons.for_slot("furry_ears_skin") == icons.texture("ears"))
	assert(icons.for_slot("unknown_part") == icons.texture("generic"))
	assert(icons.for_slot("") == icons.texture("generic"))
	assert(icons.for_group("weapon", "weapons/magic") == icons.texture("magic"))
	assert(icons.for_group("hat", "headwear/hats/magic") == icons.texture("hat"))
	for key: String in picker._tree_items:
		var item: TreeItem = picker._tree_items[key]
		assert(item.get_icon(0) == icons.for_slot(key))
		assert(item.get_icon_modulate(0) == (icons.EQUIPPED if picker.preview.slots.has(key) else icons.NORMAL))
	assert(picker._group_items["weapon/weapons/blunt"].get_icon(0) == icons.texture("blunt"))
	assert(picker._group_items["weapon/weapons/sword"].get_icon(0) == icons.texture("weapon"))
	var pixels := icons.texture("shield").get_image()
	for y in pixels.get_height():
		for x in pixels.get_width():
			var pixel := pixels.get_pixel(x, y)
			assert(pixel.a == 0 or (pixel.r == pixel.g and pixel.g == pixel.b))

func _categories(picker: Picker) -> void:
	var order := Picker.Categories
	var slots := {"wings": 1, "wings_dots": 1, "hat": 1, "hat_accessory_secondary": 1, "ears": 1,
		"furry_ears_skin": 1, "facial_left": 1, "facial_left_trim": 1, "wound_arm": 1, "strange": 1}
	for pair: Array in [["wings_dots", "wings"], ["hat_accessory_secondary", "hat"], ["furry_ears_skin", "ears"],
			["facial_left_trim", "facial_left"], ["wings", ""], ["wound_arm", ""], ["strange", ""]]:
		assert(order.parent(pair[0], slots) == pair[1], pair[0])
	assert(order.parent("wings_dots", {"wings_dots": 1}) == "" and order.section("wings_dots") == "Body")
	assert(order.section("strange") == "Other")
	var sorted := order.sorted(slots.keys())
	assert(sorted.size() == slots.size() and sorted.find("wings_dots") == sorted.find("wings") + 1)
	for name: String in order.SECTIONS.keys() + [order.OTHER]:
		assert(picker.Icons.has_icon(order.ICONS[name]))
	# A section lists the pieces of all its slots.
	picker._section_items["Head"].select(0)
	await _settle(picker)
	var total := 0
	for key: String in ["head", "nose", "ears"]:
		total += picker.catalog.items[key].size()
	assert(picker.section == "Head" and picker.matches.size() == total)
	assert(picker.slot == "head" and picker.heading.text == "Head · Head Shape")
	assert(order.folder_label("wings", "body/wings", ["body/wings", "body/lizard"]) == "General")
	assert(order.folder_label("body", "body", ["body", "body/special"]) == "General")
	assert(order.folder_label("shoes", "feet", ["feet", "feet/shoes"]) == "General")
	assert(order.folder_label("shoes", "feet/shoes", ["feet", "feet/shoes"]) == "Shoes")
	assert(order.folder_label("weapon", "weapons/ranged", ["tools", "weapons/ranged", "weapons/ranged/bow"]) == "Ranged")
	picker._section_items["Hair"].collapsed = true
	picker._focus_slot("body")
	assert(picker.section == "" and picker._section_items["Hair"].collapsed)
	picker._focus_slot("hair")
	assert(not picker._section_items["Hair"].collapsed)
	picker._focus_slot("body")
	await _settle(picker)
	print("PASS categories")

func _run() -> void:
	var node := LPCAnimatedSprite2D.new()
	node.appearance = load("res://example_assets/knight.tres")
	node.catalog_path = "res://example_assets/ulpc"
	root.add_child(node)
	var picker := Picker.new()
	root.add_child(picker)
	picker.size = Vector2(960, 650)
	picker.open_character(node)
	await _settle(picker)
	await process_frame
	await process_frame
	await _regressions(picker)
	var bounds := _geometry(picker)
	_icons(picker)
	await _categories(picker)
	var total := 0
	for entries: Array in picker.catalog.items.values():
		for icon: Texture2D in picker.catalog.thumbnails(entries):
			assert(icon and icon.get_width() == icon.get_height() and icon.get_width() >= 24)
			total += 1
	assert(total == 23)
	# Icons survive when large sheets fill the texture cache.
	var weapon: Dictionary = picker.catalog.items.weapon[0]
	var cached := picker.catalog.item_icon(weapon)
	picker.catalog._remember("filler", null, LPCCatalog.CACHE_BYTES)
	assert(picker.catalog.item_icon(weapon) == cached)
	print("PASS 23 item icons and category icons")
	picker.equipped_toggle.pressed.emit()
	await process_frame
	assert(picker.equipped.visible and picker.equipped_toggle.button_pressed)
	assert(not picker.equipped.exclusive)
	assert(picker.equipped_rows.get_child_count() == picker.preview.slots.size())
	assert(picker.equipped_rows.get_child(1).position.y > picker.equipped_rows.get_child(0).position.y)
	for key: String in picker.preview.slots:
		assert(picker._equipped_icons[key].texture == picker._slot_icons[key])
	var plate: Texture2D = picker._equipped_icons.armour.texture
	picker._equipped_buttons.armour.pressed.emit()
	await _settle(picker)
	assert(picker.slot == "armour" and picker._equipped_buttons.armour.button_pressed)
	assert(_geometry(picker) == bounds)
	assert(picker.gallery.get_child_count() == 2)
	picker._choose(0)
	await _settle(picker)
	assert(picker.preview.slots.armour[0].label == "Leather")
	assert(node.slots.armour[0].label == "Plate")
	assert(picker._equipped_buttons.armour.text == "Leather")
	assert(picker._equipped_icons.armour.texture and picker._equipped_icons.armour.texture != plate)
	picker._equipped_buttons.armour.get_parent().get_child(-1).pressed.emit()
	await process_frame
	assert(not picker.preview.slots.has("armour") and node.slots.has("armour"))
	assert(picker._tree_items.armour.get_icon_modulate(0) == Picker.Icons.NORMAL)
	assert(not picker._equipped_buttons.has("armour") and _geometry(picker) == bounds)
	picker.equipped.close_requested.emit()
	assert(not picker.equipped.visible and not picker.equipped_toggle.button_pressed)
	picker.equipped_toggle.pressed.emit()
	assert(picker.equipped.visible)
	picker.hide()
	assert(not picker.equipped.visible)
	picker.show()
	print("PASS vertical equipment window")
	picker._import("res://tests/character.json")
	await _settle(picker)
	assert(picker.preview.slots.has("body") and picker.preview.slots.has("head"))
	assert(picker.preview.slots.weapon.size() == 4)
	picker.search.text = "Medium Elven"
	picker._filter(picker.search.text)
	assert(picker.matches.size() == 1)
	picker._choose(0)
	await _settle(picker)
	assert(picker.slot == "ears" and picker.preview.slots.ears[0].z == 126)
	picker._focus_slot("ears")
	assert(picker.gallery.get_child_count() == 7)
	assert(picker.palette.get_child_count() > 10)
	picker._color("body", "ulpc/bronze")
	await _settle(picker)
	for key: String in ["body", "head", "ears"]:
		assert(picker.preview.slots[key][0].colors.body == "ulpc/bronze")
	assert(picker.preview.slots.body[0].sheets.walk is LPCCatalog.Draft)
	assert(not node.slots.body[0].has("colors"))
	picker._focus_slot("head")
	assert(picker.channel.item_count == 2)
	picker._color("eye", "ulpc/green")
	await _settle(picker)
	assert(picker.preview.slots.head[0].colors.body == "ulpc/bronze")
	picker.viewer.current = "walk"
	picker.viewer._pick_direction("west")
	assert(picker.viewer.views.get_child_count() == 4)
	assert(picker.viewer.strip.get_child_count() == 8)
	picker.viewer._seek(4)
	assert(not picker.preview.is_playing() and picker.preview.frame == 4)
	picker.save_all = true
	picker._save_file("user://test_preset.tres")
	await _settle(picker)
	var preset := load("user://test_preset.tres") as LPCAppearance
	assert(preset and preset.slots.ears[0].sheets.walk.get_width() == 576)
	assert(preset.slots.body[0].sheets.walk is PortableCompressedTexture2D)
	assert(preset.slots.head[0].sheets.walk is PortableCompressedTexture2D)
	picker._body_selected(1)
	await _settle(picker)
	assert(not picker.preview.slots.has("body"))
	picker.open_character(null)
	await _settle(picker)
	assert(picker.apply.disabled)
	await process_frame
	await process_frame
	picker.free()
	node.free()
	print("PASS picker")
	quit()
