@tool
@icon("res://addons/LPCAnimatedSprite/icon2d.png")
class_name LPCAnimatedSprite2D extends AnimatedSprite2D

const Cycles := preload("LPCCycles.gd")
const Layout := preload("LPCLayout.gd")
const Pose := preload("LPCPose.gd")
const ORDER := {
	"body": 10, "head": 100, "eyes": 105, "hair": 120, "beard": 115,
	"hat": 130, "ears": 101, "nose": 103, "eyepatch": 110,
	"torso": 50, "armour": 60, "shoulders": 65, "arms": 61,
	"bracers": 70, "gloves": 75, "belt": 71, "legs": 20, "shoes": 15,
	"cape": 5, "shield": 135, "weapon": 140, "shadow": 0
}

signal appearance_changed

@export_dir var catalog_path := "res://spritesheets"

@export var appearance: LPCAppearance:
	set(value):
		appearance = value
		if is_node_ready():
			_rebuild()
		appearance_changed.emit()

## Actions that play once and stop on the last frame. `animation_finished` tells
## the end. The others repeat. Assign a new array to change it.
@export var play_once: Array[String] = ["hurt"]:
	set(value):
		play_once = value
		_tune_all()

## Action -> speed. 1 is the LPC pace of 8 frames per second. Assign a new
## dictionary to change it. `speed_scale` stays free for the game.
@export var action_speeds: Dictionary = {}:
	set(value):
		action_speeds = value
		_tune_all()

var slots: Dictionary:
	get:
		return appearance.slots if appearance else {}

@export_storage var initial_animation: StringName:
	get:
		if not _requested.is_empty():
			return _requested
		return animation if _initialized else initial_animation

var direction := "south"
var current_animation := "idle"
class Layer extends Sprite2D:
	var region := Rect2()
	var last_column := 0
	var fixed_pose := false
	var sequential := false
	var bound_part: Dictionary
	var bound_key: StringName
	var bound_on_walk := false

var _layers: Array[Layer] = []
var _active_layers: Array[Layer] = []
var _spares: Array[Layer] = []
var _frame_sets := {}
var _standard: SpriteFrames
var _changing := false
var _force_bind := false
var _bound_animation: StringName
var _last_frame := -1
var _parts: Array[Dictionary] = []
# Parts of pieces without idle, in the order of _parts.
var _on_walk: Array[bool] = []
# Animation asked for while there was no body to play it.
var _requested: StringName
var _base: Dictionary = {}
var _extras: Array[String] = []
var _initialized := false
# Slot -> number of its latest change. Late results of older requests are dropped.
var _changes := {}
var _change := 0
var _outfit := 0

func _validate_property(property: Dictionary) -> void:
	if property.name in ["sprite_frames", "animation", "frame", "frame_progress"]:
		property.usage = PROPERTY_USAGE_NONE

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame_changed.connect(_sync)
	animation_changed.connect(_sync)
	item_rect_changed.connect(_sync_transform)
	if _requested.is_empty():
		_requested = initial_animation
	_initialized = true
	_rebuild()

static func valid_sheet(sheet: Texture2D) -> bool:
	return sheet != null and valid_size(Vector2i(sheet.get_size()))

static func valid_size(size: Vector2i) -> bool:
	return size.x >= 832 and size.y >= 1344 and size.x % 64 == 0 and size.y % 64 == 0

func set_slot(slot: String, sheet: Texture2D, depth: int = -999) -> bool:
	if slot.is_empty() or (sheet != null and not valid_sheet(sheet)):
		return false
	if sheet == null:
		return equip(slot, [])
	return equip(slot, [{"texture": sheet, "z": ORDER.get(slot, 80) if depth == -999 else depth}])

## A piece may have separate back, front and action-specific sheets.
func equip(slot: String, parts: Array) -> bool:
	if slot.is_empty():
		return false
	_stamp(slot)
	if slots.get(slot, []) == parts:
		return true
	for part: Variant in parts:
		if not part is Dictionary or not (part.get("z") is int or part.get("z") is float):
			return false
		if part.has("sheets"):
			if not part.sheets is Dictionary or part.sheets.is_empty():
				return false
			for texture: Variant in part.sheets.values():
				if not texture is Texture2D:
					return false
			continue
		if not part.get("texture") is Texture2D:
			return false
		var sheet: Texture2D = part.texture
		if part.has("action"):
			var size: int = part.get("size", 64)
			if size not in [64, 128, 192] or sheet.get_height() < size:
				return false
		elif not valid_sheet(sheet):
			return false
	var source := appearance if appearance else LPCAppearance.new()
	appearance = source.with_slot(slot, parts)
	return true

func tint_slot(slot: String, color: Color) -> bool:
	if not slots.has(slot):
		return false
	var next := appearance.with_slot(slot, slots[slot])
	for part: Dictionary in next.slots[slot]:
		part.tint = color
	appearance = next
	return true

func equip_from(slot: String, preset: LPCAppearance) -> bool:
	return preset != null and preset.slots.has(slot) and equip(slot, preset.slots[slot])

func unequip(slot: String) -> void:
	_stamp(slot)
	if slots.has(slot):
		equip(slot, [])

## Equip a piece of the LPC library. The change is immediate when the piece is in
## memory. Otherwise it happens when the piece is ready, and the latest request
## for the slot wins. Use `await` to wait for the result.
func wear(slot: String, id: String, variant := "", colors := {}) -> bool:
	var request := {"id": id, "variant": variant, "colors": colors, "personal": _personal_colors(slot)}
	return await _dress({slot: request}, {slot: _stamp(slot)})

## Change a palette color, for example recolor("hair", "ulpc/blue").
## The skin ("body" material) changes on every piece that shows it.
func recolor(slot: String, color: String, material := "") -> bool:
	if not slots.has(slot) or not slots[slot][0].has("id"):
		return false
	if material.is_empty():
		var options: Dictionary = await LPC.colors(slot, slots[slot][0].id, appearance.body_type)
		for key: String in options:
			if options[key].has(color):
				material = key
				break
	if material.is_empty() or not slots.has(slot):
		return false
	var requests := {}
	var stamps := {}
	for key: String in slots if material == "body" else [slot]:
		var request := _request(key)
		if not request.is_empty():
			request.colors = request.colors.duplicate()
			request.colors[material] = color
			requests[key] = request
			stamps[key] = _stamp(key)
	return await _dress(requests, stamps)

## Everything needed to dress the character again. It can be saved as JSON.
## Pieces that did not come from the library are not included.
func get_outfit() -> Dictionary:
	var result := {}
	for slot: String in slots:
		var request := _request(slot)
		if not request.is_empty():
			request.tint = request.tint.to_html()
			result[slot] = request
	return {"body_type": appearance.body_type if appearance else "male", "slots": result}

## Replace the whole character with the result of get_outfit().
func wear_outfit(outfit: Dictionary) -> bool:
	var requests := {}
	for slot: String in outfit.get("slots", {}):
		var request: Dictionary = outfit.slots[slot].duplicate()
		request.tint = Color.from_string(str(request.get("tint", "")), Color.WHITE)
		requests[slot] = request
	_changes.clear()
	_change += 1
	_outfit = _change
	return await _dress(requests, {"": _change}, str(outfit.get("body_type", "male")))

func _stamp(slot: String) -> int:
	_change += 1
	_changes[slot] = _change
	return _change

func _request(slot: String) -> Dictionary:
	var part: Dictionary = slots[slot][0]
	if not part.has("id"):
		return {}
	return {"id": part.id, "variant": part.get("variant", ""), "colors": part.get("colors", {}), "tint": part.get("tint", Color.WHITE)}

func _personal_colors(slot: String) -> Dictionary:
	var result := {}
	for key: String in [slot] + slots.keys():
		if slots.has(key):
			var colors: Dictionary = slots[key][0].get("colors", {})
			for material: String in LPC.PERSONAL:
				if colors.has(material) and not result.has(material):
					result[material] = colors[material]
	return result

# A body means that the request replaces the whole character.
func _dress(requests: Dictionary, stamps: Dictionary, body := "") -> bool:
	var replace := not body.is_empty()
	if not replace:
		body = appearance.body_type if appearance else "male"
	var pieces: Dictionary = await LPC.dress(requests, body)
	var complete := pieces.size() == requests.size()
	var next := LPCAppearance.new()
	next.body_type = body
	if replace:
		if stamps[""] != _outfit:
			return false
		# Keep the slots that changed while the outfit was loading.
		for slot: String in _changes:
			pieces.erase(slot)
			if slots.has(slot):
				pieces[slot] = slots[slot]
	else:
		next.slots = slots.duplicate()
	for slot: String in pieces:
		if replace or _changes.get(slot) == stamps[slot]:
			next.slots[slot] = pieces[slot]
		else:
			complete = false
	if (replace and (complete or not pieces.is_empty())) or (not replace and next.slots != slots):
		appearance = next
	return complete

## Can be called at any time. Without a body, the latest request waits for one.
func play_animation(action: String = "idle", facing: String = "south") -> void:
	var key := action + "_" + facing
	if not sprite_frames or sprite_frames.get_animation_names().is_empty():
		_requested = key
	elif sprite_frames.has_animation(key):
		play(key)

## Seconds that an action takes with the speeds of this node. Without the sheets,
## as in a server, it comes from the frame tables, where idle has 3 frames. A body
## without an idle sheet has only 1. 0 for an unknown action.
func get_action_duration(action: String, facing := "south") -> float:
	var key := action + "_" + facing
	if sprite_frames and sprite_frames.has_animation(key):
		return sprite_frames.get_frame_count(key) / _action_speed(action)
	return Pose.seconds(action, action_speeds.get(action, 1.0), facing)

## What is on the screen now, from back to front, with the body:
## [{texture, region, tint, behind}].
func get_drawn_layers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var front: Array[Dictionary] = []
	var body := sprite_frames.get_frame_texture(animation, frame) as AtlasTexture if sprite_frames and sprite_frames.has_animation(animation) else null
	if not body:
		return result
	for layer in _active_layers:
		if layer.visible:
			var list := result if layer.show_behind_parent else front
			list.append({"texture": layer.texture, "region": layer.region_rect, "tint": layer.self_modulate, "behind": layer.show_behind_parent})
	result.append({"texture": body.atlas, "region": body.region, "tint": self_modulate, "behind": false})
	result.append_array(front)
	return result

func _rebuild() -> void:
	var extras: Array[String] = []
	var base := _update_layers(extras)
	var same_body: bool = not base.is_empty() and base.get("texture") == _base.get("texture") and base.get("sheets") == _base.get("sheets")
	_base = base
	_force_bind = true
	if same_body and extras == _extras:
		_sync()
		return
	var previous := animation
	var index := frame
	var progress := frame_progress
	var running := is_playing()
	_extras = extras
	var frames: SpriteFrames
	if not same_body:
		_frame_sets.clear()
		_standard = SpriteFrames.new()
		_standard.remove_animation("default")
		if not base.is_empty():
			_build_character(_standard, base)
	frames = _standard
	if not base.is_empty() and not extras.is_empty():
		var signature := ",".join(extras)
		if not _frame_sets.has(signature):
			if _frame_sets.size() >= 4:
				_frame_sets.erase(_frame_sets.keys()[0])
			var extended := _standard.duplicate() as SpriteFrames
			_build_special(extended, base)
			_frame_sets[signature] = extended
		frames = _frame_sets[signature]
	_changing = true
	sprite_frames = frames
	var requested := _requested
	var names := frames.get_animation_names()
	if names.is_empty():
		_changing = false
		_active_layers.clear()
		return
	_requested = &""
	var asked := not requested.is_empty() and frames.has_animation(requested)
	var keep := not asked and frames.has_animation(previous)
	var key: StringName = previous if keep else names[0]
	if asked:
		key = requested
	elif not keep and frames.has_animation("idle_south"):
		key = &"idle_south"
	animation = key
	if running or not keep:
		play(key)
	if keep:
		set_frame_and_progress(mini(index, frames.get_frame_count(key) - 1), progress)
	_changing = false
	_sync()

func _update_layers(extras: Array[String]) -> Dictionary:
	# Sort integer depth keys natively. Preserve insertion order for equal depths.
	var input: Array[Dictionary] = []
	var order := PackedInt64Array()
	var walks: Array[bool] = []
	var anchor := -1
	for slot: String in slots:
		var on_walk := Pose.stands_on_walk(slots[slot])
		for part: Dictionary in slots[slot]:
			if not part.has("sheets") and not part.get("texture") is Texture2D:
				continue
			if part.has("action"):
				if part.action in Cycles.EXTRA and part.action not in extras:
					extras.append(part.action)
			elif (slot == "body" or anchor < 0) and (part.has("sheets") or valid_sheet(part.texture)):
				anchor = input.size()
			order.append((int(part.z) << 32) | input.size())
			input.append(part)
			walks.append(on_walk)
	_parts.clear()
	_on_walk.clear()
	var split := 0
	var base: Dictionary = {}
	if anchor >= 0:
		base = input[anchor]
		order.sort()
		for depth in order:
			var index := depth & 0xffffffff
			if index == anchor:
				split = _parts.size()
			else:
				_parts.append(input[index])
				_on_walk.append(walks[index])
	_active_layers.clear()
	while _layers.size() > _parts.size():
		var unused: Layer = _layers.pop_back()
		unused.hide()
		unused.texture = null
		unused.bound_part = {}
		if _spares.size() < 8:
			_spares.append(unused)
		else:
			unused.free()
	for i in _parts.size():
		if i == _layers.size():
			var layer: Layer
			if not _spares.is_empty():
				layer = _spares.pop_back()
			else:
				layer = Layer.new()
				layer.region_enabled = true
				add_child(layer, false, Node.INTERNAL_MODE_BACK)
			_layers.append(layer)
		_layers[i].show_behind_parent = i < split
	if not base.is_empty() or not _base.is_empty():
		self_modulate = base.get("tint", Color.WHITE)
	return base

func _build_character(frames: SpriteFrames, base: Dictionary) -> void:
	var still: Texture2D
	var still_row := 0
	for action: String in Layout.ROWS:
		if base.has("sheets"):
			if base.sheets.has(action):
				_add_action(frames, action, base.sheets[action], 0)
		elif action != "idle" or base.texture.get_height() >= 26 * Layout.SIZE:
			_add_action(frames, action, base.texture, Layout.ROWS[action])
	# Characters without idle stand on the first walk pose.
	if not frames.has_animation("idle_south"):
		if not base.has("sheets"):
			still = base.texture
			still_row = Layout.ROWS.walk
		else:
			still = base.sheets.get("walk")
		if still:
			_add_action(frames, "idle", still, still_row, [0])

func _build_special(frames: SpriteFrames, base: Dictionary) -> void:
	for action in _extras:
		var source: String = Cycles.EXTRA[action][0]
		var sheet: Texture2D = base.sheets.get(source) if base.has("sheets") else base.texture
		if sheet:
			_add_action(frames, action, sheet, 0 if base.has("sheets") else Layout.ROWS[source])

func _add_action(frames: SpriteFrames, action: String, sheet: Texture2D, first_row: int, columns: Array = []) -> void:
	var special := Cycles.EXTRA.has(action)
	var rows := Layout.directions(action)
	for facing: String in rows:
		var cycle := columns
		if special:
			cycle = Cycles.columns(action, facing)
		elif cycle.is_empty():
			cycle = Layout.COLUMNS[action]
		var y := (first_row + int(rows[facing])) * Layout.SIZE
		if (int(cycle.max()) + 1) * Layout.SIZE > sheet.get_width() or y + Layout.SIZE > sheet.get_height():
			continue
		var key := action + "_" + facing
		frames.add_animation(key)
		_tune(frames, key, action)
		for column: int in cycle:
			var tile := AtlasTexture.new()
			tile.atlas = sheet
			tile.region = Rect2(column * Layout.SIZE, y, Layout.SIZE, Layout.SIZE)
			frames.add_frame(key, tile)

func _action_speed(action: String) -> float:
	return Layout.SPEED * float(action_speeds.get(action, 1.0))

func _tune(frames: SpriteFrames, key: String, action: String) -> void:
	frames.set_animation_loop(key, action not in play_once)
	frames.set_animation_speed(key, _action_speed(action))

func _tune_all() -> void:
	for frames: SpriteFrames in [_standard] + _frame_sets.values():
		if frames:
			for key in frames.get_animation_names():
				_tune(frames, key, key.left(key.rfind("_")))

func _sync_transform() -> void:
	for layer in _active_layers:
		layer.centered = centered
		layer.offset = offset if centered else offset + (Vector2.ONE * 64 - layer.region.size) / 2
		layer.flip_h = flip_h
		layer.flip_v = flip_v

func _sync() -> void:
	if _changing or not sprite_frames:
		return
	if _force_bind or _bound_animation != animation:
		if not sprite_frames.has_animation(animation):
			return
		_bind_layers()
	if _last_frame == frame or _active_layers.is_empty() or frame >= sprite_frames.get_frame_count(animation):
		return
	_last_frame = frame
	var tile := sprite_frames.get_frame_texture(animation, frame) as AtlasTexture
	if not tile:
		return
	var column := int(tile.region.position.x / 64)
	for layer in _active_layers:
		var x := 0 if layer.fixed_pose else (frame if layer.sequential else column)
		if x > layer.last_column:
			layer.hide()
			continue
		layer.region.position.x = x * layer.region.size.x
		layer.region_rect = layer.region
		layer.visible = true

# Resolve sheets, direction and row once per action or equipment change.
func _bind_layers() -> void:
	_force_bind = false
	_bound_animation = animation
	_last_frame = -1
	_active_layers.clear()
	var key := String(animation)
	direction = key.get_slice("_", key.count("_"))
	current_animation = key.trim_suffix("_" + direction)
	for i in _layers.size():
		var layer := _layers[i]
		var part := _parts[i]
		if layer.bound_key == _bound_animation and is_same(layer.bound_part, part) and layer.bound_on_walk == _on_walk[i]:
			if layer.texture:
				_active_layers.append(layer)
			continue
		layer.bound_part = part
		layer.bound_key = _bound_animation
		layer.bound_on_walk = _on_walk[i]
		layer.self_modulate = part.get("tint", Color.WHITE)
		var cell := Pose.locate(part, current_animation, direction, _on_walk[i])
		if cell.is_empty():
			layer.hide()
			layer.texture = null
			continue
		layer.fixed_pose = cell.fixed
		layer.sequential = cell.sequential
		layer.texture = cell.texture
		layer.region = cell.region
		layer.last_column = int(cell.texture.get_width() / cell.region.size.x) - 1
		_active_layers.append(layer)
	_sync_transform()
