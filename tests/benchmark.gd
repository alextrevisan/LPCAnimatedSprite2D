extends SceneTree

const KNIGHT := preload("res://example_assets/knight.tres")
const MACE := preload("res://example_assets/mace.tres")

func _initialize() -> void:
	_run.call_deferred()

func _measure(label: String, count: int, work: Callable) -> void:
	var samples := PackedInt64Array()
	for i in count:
		var start := Time.get_ticks_usec()
		work.call(i)
		samples.append(Time.get_ticks_usec() - start)
	var first := samples[0]
	samples.sort()
	print("%s (%d) us: first=%d median=%d p95=%d" % [label, count, first, samples[count / 2], samples[int(count * 0.95)]])

func _run() -> void:
	var catalog := LPCCatalog.new()
	var args := OS.get_cmdline_user_args()
	catalog.scan("res://example_assets/ulpc" if args.is_empty() else args[0])
	var actor := LPCAnimatedSprite2D.new()
	actor.appearance = KNIGHT
	root.add_child(actor)
	actor.play_animation("walk", "south")
	var axe := LPCAppearance.new()
	for item: Dictionary in catalog.items.weapon:
		if item.label == "Axe":
			axe = axe.with_slot("weapon", catalog.resolve("weapon", item))
	assert(axe.slots.has("weapon"))
	_measure("sword/mace", 1000, func(i: int) -> void: actor.equip_from("weapon", MACE if i % 2 == 0 else KNIGHT))
	_measure("shield on/off", 1000, func(i: int) -> void:
		if i % 2 == 0:
			actor.unequip("shield")
		else:
			actor.equip_from("shield", KNIGHT))
	_measure("sword/axe", 300, func(i: int) -> void: actor.equip_from("weapon", axe if i % 2 == 0 else KNIGHT))
	_measure("advance frame", 1000, func(i: int) -> void: actor.frame = (i + 1) % 8)
	var entry: Dictionary = catalog.items.hair[0]
	var spec := {"entry": entry, "colors": {"hair": "ulpc/blue"}, "tint": Color.WHITE}
	_measure("catalog hair blue", 20, func(_i: int) -> void: catalog.build_parts({"hair": spec}))
	var colors: Array = catalog.palette.materials.hair.keys()
	_measure("catalog different colors", 16, func(i: int) -> void:
		spec.colors.hair = colors[i + 1]
		catalog.build_parts({"hair": spec}))
	_measure("catalog weapons", 12, func(i: int) -> void: catalog.resolve("weapon", catalog.items.weapon[i % 3]))
	_measure("thumbnails", 15, func(_i: int) -> void: catalog.thumbnails(catalog.items.hair, catalog.items.head[0]))
	catalog.scan(catalog.root)
	_measure("preview hair different colors", 16, func(i: int) -> void:
		spec.colors.hair = colors[i + 1]
		catalog.build_parts({"hair": spec}, true))
	_measure("preview weapons", 12, func(i: int) -> void:
		catalog.build_parts({"weapon": {"entry": catalog.items.weapon[i % 3], "colors": {}, "tint": Color.WHITE}}, true))
	quit()
