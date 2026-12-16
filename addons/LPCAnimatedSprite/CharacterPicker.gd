@tool
extends VBoxContainer

signal apply_requested(appearance: LPCAppearance)
signal reset_requested

const Download := preload("LPCDownload.gd")
const Preview := preload("LPCPreview.gd")
const Icons := preload("LPCIcons.gd")
const PAGE := 24
const CREDITS := "res://CREDITS-LPC.md"
const Categories := preload("LPCCategories.gd")
const BODY_NAMES := ["Male", "Female", "Muscular", "Teen", "Child", "Pregnant"]
# Sizes follow the editor scale, like the theme of the editor.
var _ui := EditorInterface.get_editor_scale()
var jobs := preload("LPCJobs.gd").new()
var loader := ProgressBar.new()
var _edits := {}
var _tree_items := {}
var _group_items := {}
var _section_items := {}
var _expanded := {}
var _cards: Array[Dictionary] = []
var _save_buttons: Array[Button] = []
var _catalog_path := ""
var catalog := LPCCatalog.new()
var viewer := Preview.new()
var preview := viewer.actor
var initialized := false
var slot := "body"
var group := ""
var section := ""
var page := 0
var matches: Array = []
var bodies := OptionButton.new()
var tree := Tree.new()
var gallery := GridContainer.new()
var search := LineEdit.new()
var location := Label.new()
var status := Label.new()
var count := Label.new()
var heading := Label.new()
var equipped := Window.new()
var equipped_toggle: Button
var equipped_rows := VBoxContainer.new()
var _equipped_buttons := {}
var _equipped_icons := {}
var _slot_icons := {}
var _icon_sources := {}
var _icon_head: Array = []
var _character_title: Label
var files := EditorFileDialog.new()
var saving := EditorFileDialog.new()
var save_all := false
var tint := ColorPickerButton.new()
var sync := CheckBox.new()
var palette := GridContainer.new()
var channel := OptionButton.new()
var apply := Button.new()
var remove := Button.new()
var file_mode := ""
var _updating := false
var _scroll := ScrollContainer.new()
var _target_name := ""
var _selected_entry := {}

func _button(parent: Control, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _title(parent: Control, label: String) -> Label:
	var title := Label.new()
	title.text = label
	title.add_theme_font_size_override("font_size", roundi(17 * _ui))
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(title)
	return title

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row

func _panel(parent: Control, width: int, ratio: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("242d39")
	style.set_corner_radius_all(5)
	style.set_content_margin_all(9)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size.x = width
	if ratio > 0:
		panel.size_flags_horizontal = SIZE_EXPAND_FILL
		panel.size_flags_stretch_ratio = ratio
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	# Keep the minimum size of grids independent of the editor dock.
	var viewport := Control.new()
	viewport.clip_contents = true
	panel.add_child(viewport)
	viewport.add_child(box)
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return box

func _ready() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 7)
	var top := _row(self)
	_character_title = _title(top, "Universal LPC Generator")
	equipped_toggle = _button(top, "Equipped (0)", _toggle_equipped)
	equipped_toggle.toggle_mode = true
	equipped_toggle.tooltip_text = "Show or hide the selected pieces"
	_setup_equipped()
	var indicator := CenterContainer.new()
	indicator.custom_minimum_size.x = 52
	top.add_child(indicator)
	loader.custom_minimum_size = Vector2(48, 7)
	loader.show_percentage = false
	loader.indeterminate = true
	loader.tooltip_text = "Loading…"
	loader.hide()
	indicator.add_child(loader)
	var download := Download.new()
	top.add_child(download)
	download.catalog_ready.connect(_scan)
	download.notice.connect(func(message: String) -> void: status.text = message)
	_button(top, "Folder…", _browse.bind("folder")).tooltip_text = "Folder with sheet_definitions and spritesheets"
	_button(top, "Open ZIP…", _browse.bind("zip")).tooltip_text = "ZIP of the Universal LPC repository"
	_button(top, "Import…", _browse.bind("import")).tooltip_text = "Open a .tres preset or a character.json"
	_button(top, "Credits…", _save_credits).tooltip_text = "Write the authors and licenses of the library to " + CREDITS
	var columns := _row(self)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.custom_minimum_size.y = 380
	columns.add_theme_constant_override("separation", 7)
	var left := _panel(columns, 184, 0.8)
	_title(left, "All parts")
	search.placeholder_text = "Search the catalog…"
	search.clear_button_enabled = true
	search.text_changed.connect(_filter)
	left.add_child(search)
	left.add_child(bodies)
	for name_text: String in BODY_NAMES:
		bodies.add_item(name_text)
	bodies.tooltip_text = "Body type"
	bodies.item_selected.connect(_body_selected)
	tree.texture_filter = TEXTURE_FILTER_NEAREST
	tree.hide_root = true
	tree.size_flags_vertical = SIZE_EXPAND_FILL
	tree.item_selected.connect(_select_tree)
	tree.item_collapsed.connect(_remember_collapsed)
	left.add_child(tree)
	location.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	left.add_child(location)
	var center := _panel(columns, 220, 1.25)
	var category := _row(center)
	heading = _title(category, "Body")
	remove = _button(category, "Remove", _remove)
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_scroll.resized.connect(_resize_grid)
	center.add_child(_scroll)
	gallery.size_flags_horizontal = SIZE_EXPAND_FILL
	gallery.texture_filter = TEXTURE_FILTER_NEAREST
	gallery.add_theme_constant_override("h_separation", 6)
	gallery.add_theme_constant_override("v_separation", 6)
	_scroll.add_child(gallery)
	var nav := _row(center)
	_button(nav, "‹", _change_page.bind(-1))
	count.size_flags_horizontal = SIZE_EXPAND_FILL
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.clip_text = true
	nav.add_child(count)
	_button(nav, "›", _change_page.bind(1))
	center.add_child(HSeparator.new())
	var colors := _row(center)
	channel.fit_to_longest_item = false
	channel.size_flags_horizontal = SIZE_EXPAND_FILL
	channel.item_selected.connect(_show_colors)
	colors.add_child(channel)
	tint.custom_minimum_size = Vector2(44, 26) * _ui
	tint.edit_alpha = false
	tint.tooltip_text = "Tint the piece"
	colors.add_child(tint)
	tint.color_changed.connect(_tint)
	_button(colors, "↺", _restore).tooltip_text = "Restore the original colors"
	sync.text = "Sync skin tone"
	sync.button_pressed = true
	sync.toggled.connect(_sync_skin)
	center.add_child(sync)
	var swatches := ScrollContainer.new()
	swatches.custom_minimum_size.y = 74 * _ui
	swatches.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	swatches.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	swatches.add_child(palette)
	palette.size_flags_horizontal = SIZE_EXPAND_FILL
	swatches.resized.connect(func() -> void: palette.columns = maxi(1, int((swatches.size.x - 16 * _ui) / (30 * _ui))))
	center.add_child(swatches)
	var right := _panel(columns, 234, 1.18)
	_title(right, "Preview")
	viewer.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(viewer)
	var foot := _row(self)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.mouse_entered.connect(func() -> void: status.tooltip_text = status.text)
	foot.add_child(status)
	_button(foot, "Revert", reset_requested.emit)
	_save_buttons.append(_button(foot, "Save piece…", _save_piece.bind(false)))
	_save_buttons.append(_button(foot, "Save preset…", _save_piece.bind(true)))
	apply = _button(foot, "Apply", _apply_preview)
	var accent := StyleBoxFlat.new()
	accent.bg_color = Color("087d88")
	accent.set_content_margin_all(7)
	accent.set_corner_radius_all(4)
	apply.add_theme_stylebox_override("normal", accent)
	add_child(files)
	files.dir_selected.connect(_scan)
	files.file_selected.connect(_file_selected)
	add_child(saving)
	saving.access = EditorFileDialog.ACCESS_RESOURCES
	saving.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	saving.add_filter("*.tres", "LPCAppearance")
	saving.file_selected.connect(_save_file)

func _process(_delta: float) -> void:
	if not jobs.running() and not loader.visible:
		return
	jobs.poll()
	_busy_state()

func _busy_state() -> void:
	loader.visible = jobs.busy()
	var loading := jobs.has("catalog")
	var pending := loading or jobs.has("parts") or jobs.has("bake") or jobs.has("save")
	apply.disabled = pending or _target_name.is_empty()
	for button in _save_buttons:
		button.disabled = pending
	if loading:
		remove.disabled = true
		tint.disabled = true

func _exit_tree() -> void:
	jobs.close()

func open_character(node: LPCAnimatedSprite2D) -> void:
	initialized = true
	_target_name = node.name if node else ""
	_character_title.text = "LPC · " + _target_name if node else "Universal LPC Generator"
	_character_title.tooltip_text = _character_title.text
	apply.disabled = not node
	apply.text = "Apply"
	apply.tooltip_text = "Apply to " + _target_name if node else "Select an LPCAnimatedSprite2D"
	preview.appearance = node.appearance if node else null
	_refresh_equipped(false)
	var body := preview.appearance.body_type if preview.appearance else "male"
	bodies.select(maxi(0, LPCCatalog.BODIES.find(body)))
	var path := node.catalog_path if node else "res://spritesheets"
	if path == "res://spritesheets" and not DirAccess.dir_exists_absolute(path):
		if FileAccess.file_exists(Download.CACHE):
			path = Download.CACHE
		elif DirAccess.dir_exists_absolute("res://example_assets/ulpc"):
			path = "res://example_assets/ulpc"
	slot = "body"
	group = ""
	section = ""
	search.clear()
	file_mode = ""
	_scan(path)
	viewer.current = node.current_animation if node else ""
	viewer.facing = node.direction if node else "south"
	viewer.refresh()
	if not node:
		status.text = "Preset mode. Select an LPCAnimatedSprite2D to apply it to the scene."

func sync_node(node: LPCAnimatedSprite2D) -> void:
	jobs.clear()
	_edits.clear()
	preview.appearance = node.appearance
	if catalog.root != node.catalog_path or (node.appearance and catalog.body_type != node.appearance.body_type):
		open_character(node)
	else:
		_refresh()
	status.text = "Character synced with " + str(node.name)

func _browse(mode: String) -> void:
	file_mode = mode
	files.clear_filters()
	files.access = EditorFileDialog.ACCESS_FILESYSTEM if mode == "zip" else EditorFileDialog.ACCESS_RESOURCES
	files.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR if mode == "folder" else EditorFileDialog.FILE_MODE_OPEN_FILE
	if mode == "import":
		files.add_filter("*.json,*.tres", "LPC character")
	if mode == "zip":
		files.add_filter("*.zip", "Universal LPC")
	files.popup_centered_ratio(0.68)

func _file_selected(path: String) -> void:
	if file_mode == "zip":
		_scan(ProjectSettings.localize_path(path))
	elif path.ends_with(".tres"):
		var preset := load(path) as LPCAppearance
		if not preset:
			status.text = "Select an LPCAppearance resource."
			return
		bodies.select(maxi(0, LPCCatalog.BODIES.find(preset.body_type)))
		preview.appearance = preset
		_scan(_catalog_path)
		viewer.refresh()
	else:
		_import(path)

func _scan(path: String, change_body := false, character := "") -> void:
	jobs.clear()
	_edits.clear()
	_catalog_path = path
	var next := LPCCatalog.new()
	var previous := preview.slots.duplicate() if change_body else {}
	var task := next.prepare.bind(path, LPCCatalog.BODIES[bodies.selected], previous, character)
	jobs.submit("catalog", task, _catalog_loaded.bind(change_body, character))
	status.text = "Loading the catalog…"
	_busy_state()

func _catalog_loaded(result: Dictionary, change_body: bool, character: String) -> void:
	var next: LPCCatalog = result.catalog
	if next.items.is_empty() and file_mode == "zip" and not change_body and not catalog.items.is_empty():
		_catalog_path = catalog.root
		status.text = "The ZIP has no compatible definitions or sprites."
		_busy_state()
		_refresh_colors()
		return
	if not character.is_empty() and (not result.appearance or result.appearance.slots.is_empty()):
		status.text = "No layers were found in the catalog."
		_busy_state()
		_refresh_colors()
		return
	var before := preview.slots.size()
	_slot_icons.clear()
	_icon_sources.clear()
	catalog = next
	if result.has("appearance"):
		preview.appearance = result.appearance
		viewer.refresh()
	bodies.select(maxi(0, LPCCatalog.BODIES.find(catalog.body_type)))
	location.text = catalog.root.trim_suffix("/").get_file() + " · %d slots" % catalog.items.size()
	location.tooltip_text = catalog.root
	status.text = "Choose a Universal LPC folder or ZIP." if catalog.items.is_empty() else "Choose a part to edit."
	if change_body:
		status.text = "Incompatible pieces removed from the preview: %d." % (before - preview.slots.size())
	elif not character.is_empty():
		status.text = "Slots found: %d. Check the preview." % preview.slots.size()
	group = ""
	_refresh_slots()
	_filter(search.text)

func _body_selected(index: int) -> void:
	bodies.select(index)
	_scan(_catalog_path, true)

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.call_deferred("free")

func _label(key: String) -> String:
	return Categories.label(key)

func _add_item(parent: TreeItem, label: String, data: Array) -> TreeItem:
	var item := tree.create_item(parent)
	item.set_text(0, label)
	item.set_metadata(0, data)
	return item

func _remember_collapsed(item: TreeItem) -> void:
	if not _updating and item.get_metadata(0):
		_expanded[str(item.get_metadata(0))] = not item.collapsed

func _collapse(item: TreeItem, open: bool) -> void:
	if item.get_child_count():
		item.collapsed = not _expanded.get(str(item.get_metadata(0)), open)

func _refresh_slots() -> void:
	_updating = true
	_tree_items.clear()
	_group_items.clear()
	_section_items.clear()
	tree.clear()
	var root := tree.create_item()
	var available := preview.slots.merged(catalog.items)
	for key: String in Categories.sorted(available.keys()):
		var section_name := Categories.section(key)
		if not _section_items.has(section_name):
			_section_items[section_name] = _add_item(root, section_name, ["", "", section_name])
		var parent := Categories.parent(key, available)
		var item := _add_item(_tree_items[parent] if parent else _section_items[section_name], _label(key), [key, "", ""])
		_tree_items[key] = item
		var groups := {}
		for entry: Dictionary in catalog.items.get(key, []):
			var folder := str(entry.get("group", ""))
			if not folder.is_empty():
				groups[folder] = true
		if groups.size() > 1:
			for folder: String in groups:
				var child := _add_item(item, Categories.folder_label(key, folder, groups.keys()), [key, folder, ""])
				_group_items[key + "/" + folder] = child
				_set_tree_icon(child, Icons.for_group(key, folder), Icons.NORMAL)
				child.set_tooltip_text(0, folder)
	for key: String in _tree_items:
		_collapse(_tree_items[key], key == slot)
	for key: String in _section_items:
		# A small catalog fits without hiding anything.
		_collapse(_section_items[key], _tree_items.size() <= 20 or key == Categories.section(slot))
	var current: TreeItem = _section_items.get(section)
	if not current:
		current = _group_items.get(slot + "/" + group, _tree_items.get(slot))
	if current:
		current.uncollapse_tree()
		current.select(0)
	_updating = false
	_refresh_equipped()

func _setup_equipped() -> void:
	equipped.hide()
	equipped.transient = true
	equipped.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	equipped.min_size = Vector2i(Vector2(250, 180) * _ui)
	equipped.size = Vector2i(Vector2(330, 460) * _ui)
	equipped.close_requested.connect(equipped.hide)
	equipped.visibility_changed.connect(func() -> void:
		equipped_toggle.set_pressed_no_signal(equipped.visible))
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			equipped.hide())
	add_child(equipped)
	var panel := PanelContainer.new()
	equipped.add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	panel.add_child(scroll)
	equipped_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(equipped_rows)

func _toggle_equipped() -> void:
	if equipped.visible:
		equipped.hide()
	else:
		_draw_equipped()
		equipped.show()
		equipped.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE

func _refresh_equipped(update_icons := true) -> void:
	for key: String in _tree_items:
		if preview.slots.has(key):
			_tree_items[key].set_custom_color(0, Icons.EQUIPPED)
		else:
			_tree_items[key].clear_custom_color(0)
		_set_tree_icon(_tree_items[key], Icons.for_slot(key), Icons.EQUIPPED if preview.slots.has(key) else Icons.NORMAL)
	for key: String in _section_items:
		var used := preview.slots.keys().any(func(part: String) -> bool: return Categories.section(part) == key)
		_set_tree_icon(_section_items[key], Icons.texture(Categories.ICONS[key]), Icons.EQUIPPED if used else Icons.NORMAL)
		if used:
			_section_items[key].set_custom_color(0, Icons.EQUIPPED)
		else:
			_section_items[key].clear_custom_color(0)
	equipped_toggle.text = "Equipped (%d)" % preview.slots.size()
	equipped.title = "Equipped · " + (_target_name if _target_name else "Preset")
	if equipped.visible:
		_draw_equipped()
	if update_icons:
		_update_icons()

func _update_icons() -> void:
	if jobs.has("catalog"):
		return
	# Yield to new selections and gallery requests between small batches.
	var requests := {}
	var head: Array = preview.slots.get("head", [])
	if not is_same(_icon_head, head) and not (_icon_head.is_empty() and head.is_empty()):
		_icon_head = head
		for detail: String in LPCCatalog.FACE_DETAILS:
			_slot_icons.erase(detail)
	for key: String in preview.slots:
		var parts: Array = preview.slots[key]
		var unchanged := is_same(_icon_sources.get(key), parts)
		if _slot_icons.has(key) and unchanged:
			_show_icon(key)
		elif requests.size() < 6:
			requests[key] = parts
	if requests.is_empty():
		jobs.cancel("icons")
	else:
		jobs.submit("icons", catalog.slot_icons.bind(requests, head), _icons_ready.bind(requests))
		_busy_state()

func _icons_ready(icons: Dictionary, sources: Dictionary) -> void:
	for key: String in icons:
		_icon_sources[key] = sources[key]
		_slot_icons[key] = icons[key] if icons[key] else EditorInterface.get_base_control().get_theme_icon("Sprite2D", "EditorIcons")
	_update_icons()

func _set_tree_icon(item: TreeItem, texture: Texture2D, color: Color) -> void:
	if item.get_icon(0) != texture:
		item.set_icon(0, texture)
	item.set_icon_modulate(0, color)

func _show_icon(key: String) -> void:
	var color := Color.WHITE
	if preview.slots.has(key):
		color = preview.slots[key][0].get("tint", Color.WHITE)
	if _equipped_icons.has(key):
		var icon: TextureRect = _equipped_icons[key]
		icon.texture = _slot_icons.get(key)
		icon.self_modulate = color

func _draw_equipped() -> void:
	var keys: Array[String] = []
	keys.assign(Categories.sorted(preview.slots.keys()))
	# Keep focus and scroll position when only a variant or color changes.
	if keys != _equipped_buttons.keys() or not equipped_rows.get_child_count():
		_clear(equipped_rows)
		_equipped_buttons.clear()
		_equipped_icons.clear()
		if keys.is_empty():
			_title(equipped_rows, "Start by choosing a body")
		for key in keys:
			_add_equipped_row(key)
	for key in keys:
		var part: Dictionary = preview.slots[key][0]
		var label := str(part.get("label", key))
		var edit: Button = _equipped_buttons[key]
		_show_icon(key)
		edit.text = label
		edit.tooltip_text = _label(key) + " · " + edit.text
	_highlight_equipped()

func _add_equipped_row(key: String) -> void:
	var row := _row(equipped_rows)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(34, 36) * _ui
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = TEXTURE_FILTER_NEAREST
	row.add_child(icon)
	_equipped_icons[key] = icon
	var category := Label.new()
	category.text = _label(key)
	category.tooltip_text = category.text
	category.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	category.custom_minimum_size.x = 96 * _ui
	category.add_theme_color_override("font_color", Color("80dedf"))
	row.add_child(category)
	var edit := _button(row, "", _focus_slot.bind(key))
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.alignment = HORIZONTAL_ALIGNMENT_LEFT
	edit.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	edit.toggle_mode = true
	_equipped_buttons[key] = edit
	var clear := _button(row, "×", _clear_slot.bind(key))
	clear.custom_minimum_size.x = 30 * _ui
	clear.tooltip_text = "Remove " + category.text

func _highlight_equipped() -> void:
	for key: String in _equipped_buttons:
		_equipped_buttons[key].set_pressed_no_signal(key == slot)

func _select_tree() -> void:
	if _updating or not tree.get_selected():
		return
	var data: Array = tree.get_selected().get_metadata(0)
	section = data[2]
	group = data[1]
	if section.is_empty():
		slot = data[0]
	else:
		tree.get_selected().collapsed = false
		# Colors and Remove act on a part of the open section.
		if Categories.section(slot) != section:
			var parts := _tree_items.keys().filter(func(key: String) -> bool: return Categories.section(key) == section)
			var used := parts.filter(func(key: String) -> bool: return preview.slots.has(key))
			slot = used[0] if used else parts[0]
	_highlight_equipped()
	search.clear()
	_filter("")

func _focus_slot(key: String) -> void:
	slot = key
	group = ""
	section = ""
	search.clear()
	_refresh_slots()
	_filter("")
	if tree.get_selected():
		tree.scroll_to_item(tree.get_selected())

func _filter(query: String) -> void:
	page = 0
	matches.clear()
	if query.is_empty() and section:
		for key: String in _tree_items:
			if Categories.section(key) == section:
				matches.append_array(catalog.items.get(key, []))
	elif query.is_empty():
		for entry: Dictionary in catalog.items.get(slot, []):
			if group.is_empty() or entry.get("group") == group:
				matches.append(entry)
	else:
		for key: String in catalog.items:
			for entry: Dictionary in catalog.items[key]:
				var terms := [key, _label(key), Categories.section(key), entry.label, entry.get("group", ""), entry.get("id", "")]
				if " ".join(terms).containsn(query):
					matches.append(entry)
	_change_page(0)
	_refresh_colors()

func _resize_grid() -> void:
	gallery.columns = clampi(int((_scroll.size.x - 16 * _ui) / (102 * _ui)), 1, 6)

func _thumbnail(card: Button, tile: Texture2D) -> void:
	var icon := TextureRect.new()
	icon.texture = tile if tile else EditorInterface.get_base_control().get_theme_icon("Sprite2D", "EditorIcons")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(icon)
	icon.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	icon.offset_top = 3 * _ui
	icon.offset_bottom = -26 * _ui

func _change_page(delta: int) -> void:
	var pages := maxi(1, ceili(float(matches.size()) / PAGE))
	page = clampi(page + delta, 0, pages - 1)
	count.text = "%d pieces  ·  %d / %d" % [matches.size(), page + 1, pages]
	_clear(gallery)
	_cards.clear()
	jobs.cancel("thumbs")
	_scroll.scroll_vertical = 0
	_resize_grid()
	for i in range(page * PAGE, mini((page + 1) * PAGE, matches.size())):
		var entry: Dictionary = matches[i]
		var key: String = entry.slot
		var card := _button(gallery, "", _choose.bind(i - page * PAGE))
		card.custom_minimum_size = Vector2(82, 106) * _ui
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.tooltip_text = _label(key) + " · " + str(entry.label)
		_cards.append(entry)
		var name_label := Label.new()
		card.add_child(name_label)
		name_label.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
		name_label.offset_top = -26 * _ui
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.text = entry.label
		name_label.add_theme_font_size_override("font_size", roundi(13 * _ui))

	_mark_cards()
	if not _cards.is_empty() and not jobs.has("catalog"):
		var head := catalog.find_entry("head", preview.slots.head[0]) if preview.slots.has("head") else {}
		jobs.submit("thumbs", catalog.thumbnails.bind(_cards.duplicate(), head), _draw_thumbnails)
	_busy_state()

func _draw_thumbnails(tiles: Array) -> void:
	for i in _cards.size():
		_thumbnail(gallery.get_child(i), tiles[i])

func _mark_cards() -> void:
	for i in _cards.size():
		var entry := _cards[i]
		var key: String = entry.slot
		var equipped: Dictionary = preview.slots[key][0] if preview.slots.has(key) else {}
		var active: bool = entry.has("id") and entry.id == equipped.get("id") and entry.variant == equipped.get("variant", "")
		if entry.has("path"):
			active = entry.path == equipped.get("path")
		var style := StyleBoxFlat.new()
		style.bg_color = Color("174551") if active else Color("323e4e")
		style.set_corner_radius_all(5)
		if active:
			style.set_border_width_all(2)
			style.border_color = Color("32d6e1")
		gallery.get_child(i).add_theme_stylebox_override("normal", style)

func _spec(key: String) -> Dictionary:
	if _edits.has(key):
		return _edits[key].duplicate()
	var part: Dictionary = preview.slots[key][0] if preview.slots.has(key) else {}
	return {"entry": catalog.find_entry(key, part), "colors": part.get("colors", {}), "tint": part.get("tint", Color.WHITE)}

func _choose(index: int) -> void:
	if jobs.has("catalog") or index >= _cards.size():
		return
	var entry := _cards[index]
	var spec := _spec(entry.slot)
	var choices := {}
	for material: String in entry.get("channels", {}):
		var selected: String = spec.colors.get(material, "")
		if catalog.palette.materials.get(material, {}).has(selected):
			choices[material] = selected
	if sync.button_pressed and entry.get("channels", {}).has("body"):
		for key: String in ["body"] + preview.slots.keys():
			var colors: Dictionary = _spec(key).colors
			if colors.has("body"):
				choices.body = colors.body
				break
	if slot != entry.slot:
		group = ""
	slot = entry.slot
	_edits[slot] = {"entry": entry, "colors": choices, "tint": spec.tint}
	_queue_edits()

func _queue_edits() -> void:
	if _edits.is_empty():
		jobs.cancel("parts")
	else:
		jobs.submit("parts", catalog.build_parts.bind(_edits.duplicate(), true), _parts_loaded)
	_busy_state()

func _parts_loaded(result: Dictionary) -> void:
	_edits.clear()
	var next := LPCAppearance.new()
	next.body_type = catalog.body_type
	next.slots = preview.slots.duplicate()
	var failed := false
	for key: String in result:
		if result[key].is_empty():
			failed = true
		else:
			next.slots[key] = result[key]
	preview.appearance = next
	status.text = "There is no compatible PNG for this piece." if failed else "Preview updated."
	_refresh_equipped()
	_mark_cards()
	_refresh_colors()
	viewer.refresh()

func _refresh() -> void:
	_refresh_slots()
	_change_page(0)
	_refresh_colors()
	viewer.refresh()

func _clear_slot(key: String) -> void:
	if jobs.has("catalog"):
		return
	if _edits.erase(key):
		_queue_edits()
	preview.unequip(key)
	status.text = _label(key) + " removed."
	_refresh_equipped()
	_mark_cards()
	_refresh_colors()
	viewer.refresh()

func _remove() -> void:
	_clear_slot(slot)

func _refresh_colors() -> void:
	heading.text = _label(slot)
	if search.text:
		heading.text = "Results · " + heading.text
	elif section:
		heading.text = section + " · " + heading.text
	remove.disabled = not preview.slots.has(slot)
	remove.tooltip_text = "Remove " + _label(slot)
	tint.disabled = remove.disabled
	tint.color = Color.WHITE if tint.disabled else preview.slots[slot][0].get("tint", Color.WHITE)
	var previous := str(channel.get_selected_metadata()) if channel.selected >= 0 else ""
	channel.clear()
	_selected_entry = {} if tint.disabled else catalog.find_entry(slot, preview.slots[slot][0])
	for material: String in _selected_entry.get("channels", {}):
		channel.add_item({"body": "Skin tone", "eye": "Eyes"}.get(material, material.capitalize()))
		channel.set_item_metadata(channel.item_count - 1, material)
		if previous == material:
			channel.select(channel.item_count - 1)
	channel.disabled = channel.item_count == 0
	_show_colors(channel.selected)

func _show_colors(index: int) -> void:
	_clear(palette)
	if index < 0:
		return
	var material: String = channel.get_item_metadata(index)
	var options := catalog.palette.options(material, _selected_entry.channels[material])
	var selected: String = preview.slots[slot][0].get("colors", {}).get(material, catalog.palette.defaults.get(material, ""))
	for key: String in options:
		var colors: Array = options[key]
		var swatch := _button(palette, "", _color.bind(material, key))
		swatch.tooltip_text = key.replace("/", " · ").capitalize()
		swatch.custom_minimum_size = Vector2(25, 26) * _ui
		swatch.size_flags_horizontal = SIZE_EXPAND_FILL
		var style := StyleBoxFlat.new()
		style.bg_color = colors[floori(colors.size() * 0.6)]
		style.set_corner_radius_all(3)
		style.set_border_width_all(2 if selected == key else 1)
		style.border_color = Color("35fbef") if selected == key else Color("141d2a")
		swatch.add_theme_stylebox_override("normal", style)
		var hover := style.duplicate() as StyleBoxFlat
		hover.border_color = Color.WHITE
		swatch.add_theme_stylebox_override("hover", hover)

func _color(material: String, key: String) -> void:
	if jobs.has("catalog"):
		return
	var targets := preview.slots.keys()
	for pending: String in _edits:
		if pending not in targets:
			targets.append(pending)
	for target: String in targets:
		if target != slot and not (material == "body" and sync.button_pressed):
			continue
		var spec := _spec(target)
		if not spec.entry.get("channels", {}).has(material):
			continue
		spec.colors = spec.colors.duplicate()
		spec.colors[material] = key
		_edits[target] = spec
	_queue_edits()

func _sync_skin(enabled: bool) -> void:
	if enabled and preview.slots.has("body"):
		var key := str(_spec("body").colors.get("body", catalog.palette.defaults.get("body", "")))
		if not key.is_empty():
			_color("body", key)

func _tint(color: Color) -> void:
	if jobs.has("catalog"):
		return
	if _edits.has(slot):
		var spec := _spec(slot)
		spec.tint = color
		_edits[slot] = spec
		_queue_edits()
	elif preview.tint_slot(slot, color):
		if _icon_sources.get(slot) != null:
			_icon_sources[slot] = preview.slots[slot]
		_show_icon(slot)
		viewer.refresh()

func _restore() -> void:
	if jobs.has("catalog"):
		return
	var spec := _spec(slot)
	if spec.entry.is_empty():
		_tint(Color.WHITE)
		tint.color = Color.WHITE
		return
	spec.colors = {}
	spec.tint = Color.WHITE
	_edits[slot] = spec
	if sync.button_pressed and spec.entry.get("channels", {}).has("body"):
		_color("body", catalog.palette.defaults.get("body", ""))
	else:
		_queue_edits()

func _import(path: String) -> void:
	_scan(_catalog_path, false, path)

func _save_credits() -> void:
	if not catalog.archive:
		status.text = "Open the LPC library (ZIP) to generate the credits."
		return
	jobs.submit("credits", catalog.credits, _credits_ready)
	_busy_state()

func _credits_ready(text: String) -> void:
	var file := FileAccess.open(CREDITS, FileAccess.WRITE)
	if file:
		file.store_string(text)
		status.text = "Credits written to " + CREDITS
	else:
		status.text = error_string(FileAccess.get_open_error())

func _save_piece(all_slots: bool) -> void:
	save_all = all_slots
	if preview.slots.is_empty() or (not save_all and not preview.slots.has(slot)):
		status.text = "Choose a piece before saving."
		return
	saving.current_file = "character.tres" if save_all else slot + ".tres"
	saving.popup_centered_ratio(0.65)

func _apply_preview() -> void:
	if apply.disabled:
		return
	jobs.submit("bake", catalog.bake.bind(preview.appearance), _apply_ready.bind(preview.appearance))
	_busy_state()

func _apply_ready(packed: LPCAppearance, original: LPCAppearance) -> void:
	if preview.appearance == original and _edits.is_empty():
		apply_requested.emit(packed)
	else:
		status.text = "The preview changed. Apply the new selection."

func _save_file(path: String) -> void:
	var piece := preview.appearance.duplicate() as LPCAppearance if save_all else LPCAppearance.new().with_slot(slot, preview.slots[slot])
	piece.body_type = catalog.body_type
	jobs.submit("save", catalog.bake.bind(piece), _save_ready.bind(path))
	_busy_state()

func _save_ready(piece: LPCAppearance, path: String) -> void:
	var error := ResourceSaver.save(piece, path)
	status.text = "Resource saved to " + path if error == OK else error_string(error)

