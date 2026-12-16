@tool
extends VBoxContainer

const FACINGS := ["south", "west", "north", "east"]
const NAMES := ["South", "West", "North", "East"]
var _ui := EditorInterface.get_editor_scale()
var actor := LPCAnimatedSprite2D.new()
var action := OptionButton.new()
var stage: Control
var views := HBoxContainer.new()
var strip := HBoxContainer.new()
var zoom: Button
var pause: Button
var playing := true
var magnification := 3
var current := ""
var facing := "south"
var _actions: Array[String] = []
var _capturing := false
var _selected := -1

class Checker extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("25303c"))
		for y in range(0, ceili(size.y), 12):
			for x in range(12 * ((y / 12) % 2), ceili(size.x), 24):
				draw_rect(Rect2(x, y, 12, 12), Color("303c4a"))

# A snapshot of the same sorted regions used by the runtime sprite.
class Tile extends Button:
	var draws: Array[Array] = []
	var dimension := 64.0

	func capture(source: LPCAnimatedSprite2D) -> void:
		draws.clear()
		dimension = 64.0
		var base := source.sprite_frames.get_frame_texture(source.animation, source.frame) as AtlasTexture
		if not base:
			return
		var front: Array[Array] = []
		for layer in source._layers:
			if layer.visible:
				dimension = maxf(dimension, layer.region_rect.size.x)
				var list := draws if layer.show_behind_parent else front
				list.append([layer.texture, layer.region_rect, layer.self_modulate])
		draws.append([base.atlas, base.region, source.self_modulate])
		draws.append_array(front)
		queue_redraw()

	func _draw() -> void:
		var ratio := minf(size.x, size.y) / dimension
		for item in draws:
			var region: Rect2 = item[1]
			var extent := region.size * ratio
			draw_texture_rect_region(item[0], Rect2((size - extent) * 0.5, extent), region, item[2])

func _button(row: Control, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	row.add_child(button)
	return button

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	var controls := HBoxContainer.new()
	add_child(controls)
	controls.add_child(action)
	action.fit_to_longest_item = false
	action.size_flags_horizontal = SIZE_EXPAND_FILL
	action.item_selected.connect(_pick_action)
	pause = _button(controls, "Ⅱ", _toggle)
	pause.tooltip_text = "Pause or play"
	_button(controls, "−", _zoom.bind(-1))
	zoom = _button(controls, "300%", _zoom.bind(0))
	zoom.tooltip_text = "Reset zoom"
	_button(controls, "+", _zoom.bind(1))
	stage = Checker.new()
	stage.clip_contents = true
	stage.custom_minimum_size.y = 100
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(stage)
	stage.add_child(actor)
	stage.resized.connect(func() -> void: actor.position = (stage.size / 2).floor())
	_zoom(0)
	add_child(views)
	var title := Label.new()
	title.text = "Spritesheet"
	title.add_theme_color_override("font_color", Color("b9cedf"))
	add_child(title)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 82 * _ui
	add_child(scroll)
	scroll.add_child(strip)
	visibility_changed.connect(_resume)
	actor.frame_changed.connect(_highlight)

func _pick_action(index: int) -> void:
	current = action.get_item_metadata(index)
	refresh()

func _pick_direction(key: String) -> void:
	facing = key
	refresh()

func _toggle() -> void:
	playing = not playing
	_resume()

func _resume() -> void:
	pause.text = "Ⅱ" if playing else "▶"
	if playing and is_visible_in_tree() and actor.sprite_frames.has_animation(actor.animation):
		actor.play()
	else:
		actor.pause()

func _zoom(delta: int) -> void:
	magnification = 3 if delta == 0 else clampi(magnification + delta, 1, 9)
	actor.scale = Vector2.ONE * magnification
	zoom.text = "%d%%" % (magnification * 100)

func _seek(index: int) -> void:
	playing = false
	_resume()
	actor.frame = index

func _highlight() -> void:
	if _capturing:
		return
	if _selected >= 0 and _selected < strip.get_child_count():
		strip.get_child(_selected).button_pressed = false
	_selected = actor.frame
	if _selected < strip.get_child_count():
		strip.get_child(_selected).button_pressed = true

func _trim(row: HBoxContainer, count: int) -> void:
	while row.get_child_count() > count:
		var child := row.get_child(-1)
		row.remove_child(child)
		child.queue_free()

func _tile(row: HBoxContainer, index: int, label: String, callback: Callable) -> Tile:
	if index < row.get_child_count():
		var existing := row.get_child(index) as Tile
		if existing.tooltip_text == label:
			existing.capture(actor)
			return existing
		_trim(row, index)
	var tile := Tile.new()
	tile.custom_minimum_size = Vector2(48, 60) * _ui
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.toggle_mode = true
	tile.tooltip_text = label
	tile.pressed.connect(callback)
	row.add_child(tile)
	tile.capture(actor)
	return tile

func refresh() -> void:
	var actions: Array[String] = []
	for key in actor.sprite_frames.get_animation_names():
		var name_only := key.left(key.rfind("_"))
		if name_only not in actions:
			actions.append(name_only)
	if _actions != actions:
		_actions = actions
		action.clear()
		for item in actions:
			action.add_item(item.capitalize())
			action.set_item_metadata(action.item_count - 1, item)
	if actions.is_empty():
		current = ""
		_trim(views, 0)
		_trim(strip, 0)
		return
	if current not in actions:
		current = actor.current_animation if actor.current_animation in actions else actions[0]
	action.select(actions.find(current))
	var progress := actor.frame_progress
	var index := actor.frame
	var choices: Array[String] = []
	for dir: String in FACINGS:
		if actor.sprite_frames.has_animation(current + "_" + dir):
			choices.append(dir)
	if choices.is_empty():
		return
	if facing not in choices:
		facing = choices[0]
	actor.pause()
	_capturing = true
	_trim(views, choices.size())
	for dir in choices:
		actor.animation = current + "_" + dir
		actor.frame = 0
		var tile := _tile(views, choices.find(dir), NAMES[FACINGS.find(dir)], _pick_direction.bind(dir))
		tile.button_pressed = dir == facing
	actor.animation = current + "_" + facing
	var length := actor.sprite_frames.get_frame_count(actor.animation)
	_trim(strip, length)
	for i in length:
		actor.frame = i
		_tile(strip, i, "Frame %d" % (i + 1), _seek.bind(i)).custom_minimum_size.x = 60 * _ui
	actor.set_frame_and_progress(mini(index, length - 1), progress)
	_capturing = false
	_highlight()
	_resume()
