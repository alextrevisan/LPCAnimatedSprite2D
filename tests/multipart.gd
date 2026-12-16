extends SceneTree

const KNIGHT := preload("res://example_assets/knight.tres")
const LEATHER := preload("res://example_assets/leather.tres")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var catalog := LPCCatalog.new()
	var mapping := {0xff0000ff: 0x00ff00ff, 0x00ff00ff: 0x0000ffff}
	for alpha: int in [0, 128]:
		var pixels := PackedByteArray([255,0,0,255, 0,255,0,255, 255,0,0,alpha])
		var image := Image.create_from_data(3, 1, false, Image.FORMAT_RGBA8, pixels)
		var result := catalog.palette.recolor(image, mapping)
		assert(result.get_pixel(0, 0) == Color.GREEN and result.get_pixel(1, 0) == Color.BLUE)
		assert(result.get_pixel(2, 0).g8 == (255 if alpha else 0))
		assert(result.get_pixel(2, 0).a8 == alpha and image.get_data() == pixels)
	catalog.scan("res://example_assets/ulpc")
	assert(catalog.items.armour.size() == 2)
	var sword := catalog.resolve("weapon", catalog.items.weapon.filter(
		func(item: Dictionary) -> bool: return item.label == "Longsword")[0])
	assert(sword.size() == 4)
	var a := LPCAnimatedSprite2D.new()
	var b := LPCAnimatedSprite2D.new()
	for actor: LPCAnimatedSprite2D in [a, b]:
		actor.appearance = KNIGHT
		root.add_child(actor)
		actor.play_animation("walk", "east")
		actor.set_frame_and_progress(4, 0.375)
	var frames := a.sprite_frames
	a.unequip("weapon")
	assert(b.slots.has("weapon") and not a.slots.has("weapon"))
	assert(a.equip("armour", LEATHER.slots.armour))
	assert(a.slots.armour[0].label == "Leather" and b.slots.armour[0].label == "Plate")
	assert(a.equip("weapon", sword))
	assert(a.sprite_frames == frames and a.frame == 4 and is_equal_approx(a.frame_progress, 0.375))
	assert(a.animation == &"walk_east" and a.is_playing())
	assert(not a.equip("body", [{}]))
	for action: String in ["walk", "slash", "idle"]:
		for facing: String in ["north", "west", "south", "east"]:
			a.play_animation(action, facing)
			assert(a.animation == StringName(action + "_" + facing))
			for index in frames.get_frame_count(a.animation):
				a.frame = index
				var behind := 0
				var front := 0
				for layer in a._layers:
					if not layer.visible:
						continue
					assert(layer.texture.get_size().x >= layer.region_rect.end.x)
					assert(layer.texture.get_size().y >= layer.region_rect.end.y)
					if layer.texture.resource_path.contains("/weapon/"):
						assert(layer.region_rect.size.x == (192 if action == "slash" else 64))
						if layer.show_behind_parent:
							behind += 1
						else:
							front += 1
				assert(behind == 1 and front == 1)
	a.play_animation("slash", "west")
	a.set_frame_and_progress(2, 0.625)
	assert(a.equip_from("weapon", preload("res://example_assets/mace.tres")))
	assert(a.slots.weapon[0].label == "Mace" and b.slots.weapon[0].label == "Longsword")
	assert(a.frame == 2 and a.frame_progress == 0.625 and a.sprite_frames == frames)
	assert(a.tint_slot("hair", Color.RED) and not b.slots.hair[0].has("tint"))
	a.pause()
	a.unequip("shield")
	assert(not a.is_playing())
	var scene := PackedScene.new()
	assert(scene.pack(a) == OK)
	var copy := scene.instantiate() as LPCAnimatedSprite2D
	root.add_child(copy)
	assert(copy.slots.size() == a.slots.size() and copy._layers.size() == a._layers.size())
	assert(copy.sprite_frames.has_animation("walk_south"))
	var flat := LPCAnimatedSprite2D.new()
	root.add_child(flat)
	# A combined atlas, with and without the newer idle rows.
	for height: int in [1344, 2944]:
		var atlas := ImageTexture.create_from_image(Image.create_empty(832, height, false, Image.FORMAT_RGBA8))
		assert(flat.set_slot("body", atlas))
		assert(flat.sprite_frames.get_frame_count("idle_south") == (3 if height == 2944 else 1))
	assert(flat.sprite_frames.get_frame_count("walk_south") == 8)
	var demo := preload("res://example_assets/multipart.tscn").instantiate()
	root.add_child(demo)
	assert(demo.player.animation == &"walk_south" and demo.npc.animation == &"idle_south")
	demo.get_node("Controls").get_child(1).pressed.emit()
	assert(demo.player.slots.weapon[0].label == "Mace" and not demo.npc.slots.has("weapon"))
	var axe := catalog.items.weapon.filter(func(item: Dictionary) -> bool: return item.label == "Axe")[0] as Dictionary
	assert(a.equip("weapon", catalog.resolve("weapon", axe)))
	a.play_animation("tool_axe", "south")
	assert(a.sprite_frames.get_frame_count(a.animation) == 10)
	a.frame = 4
	var custom_layers := 0
	for layer in a._layers:
		if layer.visible and layer.region_rect.size.x == 128:
			assert(layer.region_rect.position == Vector2(384, 256))
			custom_layers += 1
	assert(custom_layers == 2)
	var axe_frames := a.sprite_frames
	assert(a.equip_from("weapon", KNIGHT))
	assert(not a.sprite_frames.has_animation("tool_axe_south"))
	assert(a.sprite_frames == frames)
	a.play_animation("walk", "west")
	a.pause()
	a.set_frame_and_progress(3, 0.25)
	assert(a.equip("weapon", catalog.resolve("weapon", axe)))
	assert(a.sprite_frames == axe_frames and b.sprite_frames != axe_frames)
	assert(a.animation == &"walk_west" and not a.is_playing())
	assert(a.frame == 3 and a.frame_progress == 0.25)
	print("PASS multipart")
	quit()
