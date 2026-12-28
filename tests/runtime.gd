extends SceneTree
## What a game that brings its own sheets needs from the node: actions that end,
## speed per action, requests before the body exists, large pieces while standing,
## palette swaps and still pictures.

const KNIGHT := preload("res://example_assets/knight.tres")
const Palette := preload("res://addons/LPCAnimatedSprite/LPCPalette.gd")
const Pose := preload("res://addons/LPCAnimatedSprite/LPCPose.gd")

func _initialize() -> void:
	_run.call_deferred()

func _sheet(columns: int, rows: int, cell: int, color := Color.RED) -> ImageTexture:
	var image := Image.create_empty(columns * cell, rows * cell, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)

func _actor() -> LPCAnimatedSprite2D:
	var actor := LPCAnimatedSprite2D.new()
	actor.appearance = KNIGHT
	root.add_child(actor)
	return actor

func _large(actor: LPCAnimatedSprite2D) -> Array:
	return actor.get_drawn_layers().filter(func(layer: Dictionary) -> bool: return layer.region.size.x == 128)

func _run() -> void:
	# Defaults stay as in 4.8.0: only hurt ends, everything at 8 frames per second.
	var actor := _actor()
	assert(actor.sprite_frames.get_animation_loop("slash_south"))
	assert(actor.sprite_frames.get_animation_loop("walk_south"))
	assert(actor.sprite_frames.get_animation_speed("slash_south") == 8.0)
	actor.play_animation("walk", "east")
	actor.set_frame_and_progress(4, 0.25)
	actor.play_once = ["slash"]
	actor.action_speeds = {"slash": 4.0, "walk": 0.5}
	assert(actor.frame == 4 and actor.animation == &"walk_east" and actor.is_playing())
	assert(not actor.sprite_frames.get_animation_loop("slash_south"))
	assert(actor.sprite_frames.get_animation_loop("walk_south"))
	assert(actor.sprite_frames.get_animation_speed("walk_south") == 4.0 and actor.speed_scale == 1.0)
	assert(is_equal_approx(actor.get_action_duration("slash"), 6 / 32.0))
	assert(is_equal_approx(actor.get_action_duration("tool_axe"), 10 / 8.0))
	assert(is_equal_approx(actor.get_action_duration("whip_oversize", "west"), 9 / 8.0))
	assert(actor.get_action_duration("unknown") == 0.0)
	var other := _actor()
	assert(other.sprite_frames.get_animation_loop("slash_south"))
	var ends := [0]
	actor.animation_finished.connect(func() -> void: ends[0] += 1)
	actor.play_animation("slash", "south")
	await create_timer(0.6).timeout
	assert(ends[0] == 1 and actor.frame == 5 and not actor.is_playing())
	actor.play_animation("slash", "south")
	assert(actor.is_playing() and actor.frame == 0)
	# The options reach actions that arrive later with a piece.
	actor.play_once = ["tool_axe"]
	assert(actor.equip("weapon", [{"texture": _sheet(10, 4, 128), "z": 150, "action": "tool_axe", "size": 128}]))
	assert(not actor.sprite_frames.get_animation_loop("tool_axe_south"))
	var twin := actor.duplicate() as LPCAnimatedSprite2D
	root.add_child(twin)
	assert(twin.play_once == actor.play_once and twin.action_speeds == actor.action_speeds)
	assert(not twin.sprite_frames.get_animation_loop("tool_axe_south"))
	twin.free()
	# A body without idle stands on one frame. Without a body the table answers.
	var plain := LPCAnimatedSprite2D.new()
	assert(is_equal_approx(plain.get_action_duration("idle"), 3 / 8.0))
	plain.action_speeds = {"idle": 0.5}
	root.add_child(plain)
	assert(plain.equip("body", [{"sheets": {"walk": _sheet(9, 4, 64)}, "z": 10}]))
	assert(is_equal_approx(plain.get_action_duration("idle"), 1 / 4.0))
	assert(is_equal_approx(plain.get_action_duration("walk"), 8 / 8.0))
	plain.free()
	print("PASS actions")

	# A request made before there is a body is played when the body arrives.
	var early := LPCAnimatedSprite2D.new()
	early.play_animation("walk", "north")
	root.add_child(early)
	early.play_animation("walk", "west")
	early.appearance = KNIGHT
	assert(early.animation == &"walk_west" and early.is_playing())
	early.play_animation("missing", "south")
	early.unequip("weapon")
	assert(early.animation == &"walk_west")
	var before := LPCAnimatedSprite2D.new()
	before.appearance = KNIGHT
	before.play_animation("slash", "east")
	root.add_child(before)
	assert(before.animation == &"slash_east")
	early.free()
	before.free()
	# A copy or a saved scene keeps the request that waits for a body.
	var waiting := LPCAnimatedSprite2D.new()
	root.add_child(waiting)
	waiting.play_animation("walk", "west")
	assert(waiting.initial_animation == &"walk_west")
	var copy := waiting.duplicate() as LPCAnimatedSprite2D
	root.add_child(copy)
	copy.appearance = KNIGHT
	assert(copy.animation == &"walk_west" and copy.is_playing())
	copy.play_animation("slash", "east")
	assert(copy.initial_animation == &"slash_east")
	waiting.free()
	copy.free()
	print("PASS early request")

	# A large piece with only a walk sheet stands on the first walk pose, like the 64 px ones.
	var walk := {"texture": _sheet(9, 4, 128), "z": 150, "action": "walk", "size": 128}
	assert(other.equip("weapon", [walk]))
	for facing: String in ["north", "west", "south", "east"]:
		other.play_animation("idle", facing)
		for index in other.sprite_frames.get_frame_count(other.animation):
			other.frame = index
			var large := _large(other)
			assert(large.size() == 1 and large[0].region.position.x == 0)
			assert(large[0].region.position.y == 128 * ["north", "west", "south", "east"].find(facing))
	other.play_animation("slash", "south")
	assert(_large(other).is_empty())
	# Pieces that bring their own idle do not get a second one.
	var idle := {"texture": _sheet(2, 4, 128, Color.BLUE), "z": 150, "action": "idle", "size": 128}
	assert(other.equip("weapon", [walk, idle]))
	other.play_animation("idle", "south")
	assert(_large(other).size() == 1 and _large(other)[0].texture == idle.texture)
	assert(other.equip("weapon", [walk, {"sheets": {"idle": _sheet(2, 4, 64)}, "z": 9}]))
	other.play_animation("walk", "south")
	other.play_animation("idle", "south")
	assert(_large(other).is_empty())
	var drawn := other.get_drawn_layers()
	assert(drawn.any(func(layer: Dictionary) -> bool: return layer.texture == KNIGHT.slots.body[0].sheets.idle))
	print("PASS standing pieces")

	# Several slots at once, with the numbers of a JSON file.
	var next := KNIGHT.with_slots({"weapon": [], "cape": [{"sheets": {"walk": _sheet(9, 4, 64)}, "z": 5.0}],
		"tool": [{"texture": _sheet(9, 4, 128), "action": "walk", "size": 128.0, "z": 150.0}]})
	assert(not next.slots.has("weapon") and KNIGHT.slots.has("weapon"))
	assert(next.slots.cape[0].z is int and next.slots.tool[0].size is int)
	other.appearance = next
	assert(other.slots.has("cape"))
	assert(other.equip("cape", [{"sheets": {"walk": _sheet(9, 4, 64)}, "z": 6.0}]))
	assert(other.slots.cape[0].z is int and other.slots.cape[0].z == 6)
	assert(not other.equip("cape", [{"sheets": {"walk": _sheet(9, 4, 64)}, "z": "6"}]))
	print("PASS slots")

	# Palettes: ramps from code, tones outside the ramp and shared textures.
	var mapping := Palette.ramp_map(["ff0000", "#00ff00"], [Color.BLUE, "ffffff"], {"800000": 0})
	assert(mapping == {0xff0000ff: 0x0000ffff, 0x00ff00ff: 0xffffffff, 0x800000ff: 0x0000ffff})
	assert(Palette.ramp_map(["ff0000"], []).is_empty())
	var red := _sheet(1, 1, 64)
	var blue := Palette.recolored(red, mapping)
	assert(blue.get_image().get_pixel(0, 0) == Color.BLUE and red.get_image().get_pixel(0, 0) == Color.RED)
	assert(Palette.recolored(red, mapping) == blue and Palette.recolored(red, {}) == red)
	assert(Palette.new().recolor(red.get_image(), mapping).get_pixel(0, 0) == Color.BLUE)
	var memory: WeakRef = weakref(blue)
	blue = null
	assert(memory.get_ref() == null)
	assert(Palette.recolored(red, mapping).get_image().get_pixel(0, 0) == Color.BLUE)
	# Sheets imported with mipmaps.
	var detailed := red.get_image()
	detailed.generate_mipmaps()
	var smooth := ImageTexture.create_from_image(detailed)
	var swapped := Palette.recolored(smooth, mapping)
	assert(swapped != null and swapped.get_image().get_pixel(63, 63) == Color.BLUE)
	assert(Palette.recolor(detailed, mapping).get_pixel(0, 0) == Color.BLUE)
	var small := Pose.picture([{"texture": smooth, "action": "climb", "z": 1}], "climb", "north")
	assert(small.get_pixel(0, 0) == Color.RED and not small.has_mipmaps())
	print("PASS palettes")

	# Still pictures follow the same rules as the node.
	var layers := Pose.layers([walk, {"sheets": {"walk": _sheet(9, 4, 64)}, "z": 9}], "idle", "south", mapping)
	assert(layers.size() == 2 and layers[0].z == 9 and layers[1].image.get_size() == Vector2i(128, 128))
	assert(layers[1].image.get_pixel(0, 0) == Color.BLUE)
	var picture := Pose.picture(KNIGHT.slots.weapon, "slash", "south")
	assert(picture.get_size() == Vector2i(192, 192) and not picture.is_invisible())
	assert(Pose.picture(KNIGHT.slots.weapon, "climb", "north") == null)
	assert(Pose.layers([idle, walk], "idle", "south").size() == 1)
	# The tint of the piece is in the picture, as in the node.
	var dyed := walk.merged({"tint": Color(1, 1, 1, 0.5)})
	assert(Pose.picture([dyed], "walk").get_pixel(0, 0).a8 in [127, 128])
	dyed.tint = Color(0.5, 1, 1)
	assert(Pose.picture([dyed], "walk").get_pixel(0, 0).r8 in [127, 128])
	assert(walk.texture.get_image().get_pixel(0, 0) == Color.RED)
	# Each column has its own color, to compare the picture with the first frame of the node.
	var columns := Image.create_empty(13 * 64, 4 * 64, false, Image.FORMAT_RGBA8)
	for column: int in 13:
		columns.fill_rect(Rect2i(column * 64, 0, 64, 256), Color8(column * 10, 0, 0))
	var strip := ImageTexture.create_from_image(columns)
	var armour := [{"sheets": {"walk": strip, "slash": strip}, "z": 90}]
	var tool := [{"texture": strip, "action": "tool_rod", "z": 150}, {"texture": strip, "action": "tool_axe", "z": 151},
		{"texture": strip, "action": "slash_reverse_oversize", "z": 152}]
	assert(other.equip("armour", armour) and other.equip("tool", tool))
	for action: String in ["idle", "walk", "slash", "tool_axe", "slash_reverse_oversize", "tool_rod"]:
		other.play_animation(action, "south")
		other.frame = 0
		for parts: Array in [armour, tool]:
			var shown := other.get_drawn_layers().filter(func(layer: Dictionary) -> bool:
				return layer.texture == strip and layer.behind == false)
			for still: Dictionary in Pose.layers(parts, action):
				var column: int = still.image.get_pixel(0, 0).r8 / 10
				assert(shown.any(func(layer: Dictionary) -> bool: return layer.region.position.x == column * 64), action)
	assert(Pose.picture(armour, "idle").get_pixel(0, 0).r8 == 0)
	assert(Pose.picture(armour, "walk").get_pixel(0, 0).r8 == 10)
	assert(Pose.picture(armour, "tool_axe").get_pixel(0, 0).r8 == 50)
	assert(Pose.picture([tool[2]], "slash_reverse_oversize").get_pixel(0, 0).r8 == 0)
	print("PASS pictures")
	actor.free()
	other.free()
	print("PASS runtime")
	quit()
