@tool
class_name LPCCatalog extends RefCounted

const ACTIONS := ["walk", "idle", "slash", "thrust", "shoot", "spellcast", "hurt",
	"climb", "jump", "sit", "emote", "run", "combat_idle", "backslash", "halfslash"]
const CUSTOM := {
	"wheelchair": ["wheelchair", 64], "slash_reverse_oversize": ["slash_reverse_oversize", 192],
	"tool_axe": ["tool_axe", 128], "tool_hammer": ["tool_hammer", 128],
	"tool_rod": ["tool_rod", 128], "whip_oversize": ["whip_oversize", 192],
	"tool_whip": ["tool_whip", 192],
	"slash_oversize": ["slash", 192], "thrust_oversize": ["thrust", 192],
	"walk_128": ["walk", 128], "slash_128": ["slash", 128],
	"thrust_128": ["thrust", 128], "backslash_128": ["backslash", 128],
	"halfslash_128": ["halfslash", 128]
}
const FACE_DETAILS := ["nose", "ears", "eyes", "eyebrows", "beard", "eyepatch", "beards", "mustache", "moustache"]
const BODIES := ["male", "female", "muscular", "teen", "child", "pregnant"]

const Palette := preload("LPCPalette.gd")
const Zip := preload("LPCZip.gd")
var palette := Palette.new()
var archive: Zip
var _folders := {}
var _prefix := ""
const CACHE_BYTES := 64 * 1024 * 1024

# Drafts exist only while editing. Compress once when a preset leaves the picker.
class Draft extends ImageTexture:
	# Before Godot 4.8 a worker waits one frame for each texture that it creates.
	static var _any_thread: bool = Engine.get_version_info().hex >= 0x040800
	var pixels: Image
	var packed: PortableCompressedTexture2D
	var keep := true
	var pending := true

	func _init(image: Image = null, editable := true) -> void:
		pixels = image
		keep = editable
		if image and (_any_thread or OS.get_thread_caller_id() == OS.get_main_thread_id()):
			upload()

	func upload() -> void:
		if pending:
			pending = false
			set_image(pixels)
			if not keep:
				pixels = null

	func persistent() -> PortableCompressedTexture2D:
		if not packed:
			packed = Palette.portable(pixels)
		return packed

## Textures of a job result that still have to be uploaded by the main thread.
static func waiting(value: Variant, found: Array[Draft] = []) -> Array[Draft]:
	if value is Draft:
		if value.pending:
			found.append(value)
	elif value is LPCAppearance:
		waiting(value.slots, found)
	elif value is Dictionary:
		waiting(value.values(), found)
	elif value is Array:
		for item: Variant in value:
			waiting(item, found)
	return found

var _textures := {}
var _cache_bytes := 0
# Icons are tiny. Keep them apart so that large sheets do not evict them.
var _icons := {}
var _preview := false
## Games keep no editable copy of the pixels. Textures in use are shared.
var runtime := false
var actions: Array = ACTIONS
var _shared := {}
var _definitions: Array[String] = []
var items: Dictionary = {}
var root: String
var body_type: String

func scan(path: String, body: String = "male") -> void:
	items.clear()
	palette = Palette.new()
	if archive:
		archive.close()
		archive = null
	_folders.clear()
	_textures.clear()
	_icons.clear()
	_definitions.clear()
	_cache_bytes = 0
	root = path
	body_type = body
	if path.get_extension().to_lower() == "zip":
		_scan_zip(path)
		return
	if not path.begins_with("res://") or not DirAccess.dir_exists_absolute(path):
		return
	var definitions := path.path_join("sheet_definitions")
	if DirAccess.dir_exists_absolute(definitions):
		var colors := path.path_join("palette_definitions")
		if DirAccess.dir_exists_absolute(colors):
			_scan(colors, true)
		_scan(definitions, true)
	else:
		_scan(path, false)

func _scan_zip(path: String) -> void:
	archive = Zip.new()
	if archive.open(path) != OK:
		archive = null
		return
	var names := archive.entries.keys()
	_prefix = ""
	for name: String in names:
		if name.contains("sheet_definitions/") and name.ends_with(".json"):
			_prefix = name.get_slice("sheet_definitions/", 0)
			break
	for name: String in names:
		if not name.begins_with(_prefix) or ".." in name:
			continue
		var relative := name.trim_prefix(_prefix)
		if relative.begins_with("spritesheets/") and relative.ends_with(".png"):
			var folder := relative.get_base_dir()
			while not folder.is_empty() and not _folders.has(folder):
				_folders[folder] = true
				folder = folder.get_base_dir()
		elif relative.ends_with(".json"):
			if relative.begins_with("palette_definitions/"):
				_read_definition(relative, archive.read_file(name).get_string_from_utf8())
			elif relative.begins_with("sheet_definitions/"):
				_definitions.append(relative)
	_definitions.sort()
	_read_definitions()

func _packed(path: String) -> bool:
	return archive.entries.has(_prefix + path)

func _read_definitions() -> void:
	for file in _definitions:
		_read_definition(file, archive.read_file(_prefix + file).get_string_from_utf8())

## Index another body with the files that were already found by a ZIP catalog.
func scan_body(source: LPCCatalog, body: String) -> void:
	root = source.root
	body_type = body
	archive = source.archive
	palette = source.palette
	_folders = source._folders
	_prefix = source._prefix
	_definitions = source._definitions
	_read_definitions()

func _read_definition(path: String, contents: String) -> void:
	var data: Variant = JSON.parse_string(contents)
	if not data is Dictionary:
		return
	if path.contains("palette_definitions/"):
		palette.register(path, data)
	else:
		var group := path.get_slice("sheet_definitions/", 1).get_base_dir()
		_index_definition(data, path.get_file().get_basename(), group)

func _scan(path: String, definitions: bool) -> void:
	for file in DirAccess.get_files_at(path):
		var full := path.path_join(file)
		if definitions and file.ends_with(".json"):
			_read_definition(full, FileAccess.get_file_as_string(full))
		elif not definitions and file.ends_with(".png"):
			var slot := full.trim_prefix(root).trim_prefix("/").get_slice("/", 0)
			if slot == file:
				slot = "body"
			_append(slot, {"label": file.get_basename(), "path": full})
	var dir := DirAccess.open(path)
	for folder in DirAccess.get_directories_at(path):
		if not folder.begins_with(".") and not dir.is_link(folder):
			_scan(path.path_join(folder), definitions)

func _append(slot: String, entry: Dictionary) -> void:
	if not items.has(slot):
		items[slot] = []
	entry.slot = slot
	items[slot].append(entry)

func _index_definition(data: Dictionary, id: String, group: String) -> void:
	var slot := str(data.get("type_name", ""))
	if slot.is_empty():
		return
	var layers: Array[Dictionary] = []
	for key: String in data:
		if not key.begins_with("layer_") or not data[key] is Dictionary:
			continue
		var layer: Dictionary = data[key]
		var folder := str(layer.get(body_type, ""))
		if folder.is_empty() or ".." in folder or folder.is_absolute_path():
			continue
		var base := "spritesheets" if archive else root.path_join("spritesheets")
		var path := base.path_join(folder).trim_suffix("/")
		var exists := _folders.has(path) if archive else DirAccess.dir_exists_absolute(path)
		if not exists and layer.has("custom_animation"):
			exists = _packed(path + ".png") if archive else ResourceLoader.exists(path + ".png")
		if exists:
			layers.append({"path": path, "z": int(layer.get("zPos", 0)),
				"custom": str(layer.get("custom_animation", ""))})
	if layers.is_empty():
		return
	var channels := palette.channels(data)
	var bases := palette.base_colors(data)
	var variants: Array = data.get("variants", [])
	if variants.is_empty():
		variants = [""]
	for variant: Variant in variants:
		var label := str(data.get("name", id))
		if variant != "" and str(variant).to_lower() != label.to_lower():
			label += " · " + str(variant)
		_append(slot, {"label": label, "id": id, "layers": layers, "variant": str(variant), "channels": channels, "bases": bases, "group": group})

func find_entry(slot: String, piece: Dictionary) -> Dictionary:
	for item: Dictionary in items.get(slot, []):
		if item.has("id") and item.id == piece.get("id") and item.variant == piece.get("variant", ""):
			return item
		if item.has("path") and item.path == piece.get("path"):
			return item
	return {}

## An empty variant selects the first one.
func find_item(slot: String, id: String, variant: String) -> Dictionary:
	for item: Dictionary in items.get(slot, []):
		if item.get("id") == id and (variant.is_empty() or item.variant == variant):
			return item
	return {}

## Authors, licenses and links of a ZIP library as Markdown.
func credits(ids: Array = []) -> String:
	var lines: Array[String] = ["# LPC Credits", "",
		"Art from the Universal LPC Spritesheet Character Generator. Check the terms of each license before publishing.", ""]
	for file in _definitions:
		if not ids.is_empty() and file.get_file().get_basename() not in ids:
			continue
		var data: Variant = JSON.parse_string(archive.read_file(_prefix + file).get_string_from_utf8())
		if not data is Dictionary or not data.get("credits") is Array or data.credits.is_empty():
			continue
		lines.append("## %s (`%s`)" % [data.get("name", ""), file.get_file().get_basename()])
		lines.append("")
		for credit: Dictionary in data.credits:
			lines.append("- `%s`" % credit.get("file", ""))
			lines.append("  - Authors: " + ", ".join(credit.get("authors", [])))
			lines.append("  - Licenses: " + ", ".join(credit.get("licenses", [])))
			for url: String in credit.get("urls", []):
				lines.append("  - <%s>" % url)
		lines.append("")
	return "\n".join(lines)

func _remember(key: String, value: Variant, bytes: int) -> void:
	if bytes > CACHE_BYTES:
		return
	while _cache_bytes + bytes > CACHE_BYTES:
		var oldest: String = _textures.keys()[0]
		_cache_bytes -= int(_textures[oldest][1])
		_textures.erase(oldest)
	_textures[key] = [value, bytes]
	_cache_bytes += bytes

func _cached(key: String) -> Variant:
	var item: Array = _textures[key]
	_textures.erase(key)
	_textures[key] = item
	return item[0]

func _texture(path: String, mapping: Dictionary = {}) -> Texture2D:
	if archive:
		if not _packed(path):
			return null
	elif not ResourceLoader.exists(path, "Texture2D"):
		return null
	elif mapping.is_empty():
		return load(path) as Texture2D
	var key := path if mapping.is_empty() else path + "|" + str(mapping)
	if runtime and not _preview:
		return _runtime_texture(key, path, mapping)
	var draft: Draft
	if _textures.has(key):
		draft = _cached(key)
	else:
		var source_key := "png:" + path
		var image: Image
		if _textures.has(source_key):
			image = _cached(source_key)
		else:
			image = Image.new()
			var bytes := archive.read_file(_prefix + path) if archive else FileAccess.get_file_as_bytes(path)
			if image.load_png_from_buffer(bytes) != OK:
				return null
			image.convert(Image.FORMAT_RGBA8)
			if not mapping.is_empty():
				_remember(source_key, image, image.get_data_size())
		if not mapping.is_empty():
			image = palette.recolor(image, mapping)
		draft = Draft.new(image)
		_remember(key, draft, 3 * image.get_data_size())
	return draft if _preview else draft.persistent()

func _runtime_texture(key: String, path: String, mapping: Dictionary) -> Texture2D:
	var known: WeakRef = _shared.get(key)
	var texture: Texture2D = known.get_ref() if known else null
	if texture:
		return texture
	var image := Image.new()
	var bytes := archive.read_file(_prefix + path) if archive else FileAccess.get_file_as_bytes(path)
	if image.load_png_from_buffer(bytes) != OK:
		return null
	image.convert(Image.FORMAT_RGBA8)
	texture = Draft.new(image if mapping.is_empty() else palette.recolor(image, mapping), false)
	_shared[key] = weakref(texture)
	return texture

func bake(appearance: LPCAppearance) -> LPCAppearance:
	if not appearance:
		return null
	var result := LPCAppearance.new()
	result.body_type = appearance.body_type
	result.slots = appearance.slots.duplicate(true)
	for parts: Array in result.slots.values():
		for part: Dictionary in parts:
			if part.has("sheets"):
				for action: String in part.sheets:
					if part.sheets[action] is Draft:
						part.sheets[action] = part.sheets[action].persistent()
			elif part.get("texture") is Draft:
				part.texture = part.texture.persistent()
	return result

func build_parts(requests: Dictionary, preview := false) -> Dictionary:
	_preview = preview
	var result := {}
	for key: String in requests:
		var spec: Dictionary = requests[key]
		var parts := resolve(key, spec.entry, spec.colors)
		for part: Dictionary in parts:
			if spec.tint != Color.WHITE:
				part.tint = spec.tint
			if not spec.colors.is_empty():
				part.colors = spec.colors.duplicate()
		result[key] = parts
	_preview = false
	return result

func thumbnails(entries: Array, head: Dictionary = {}) -> Array:
	var tiles := []
	for entry: Dictionary in entries:
		tiles.append(item_icon(entry, head))
	return tiles

func prepare(path: String, body: String, previous: Dictionary, character: String) -> Dictionary:
	scan(path, body)
	var result := {"catalog": self}
	if not character.is_empty():
		_preview = true
		result.appearance = from_character(character)
		_preview = false
	elif not previous.is_empty():
		var next := LPCAppearance.new()
		next.body_type = body_type
		var requests := {}
		for key: String in previous:
			var part: Dictionary = previous[key][0]
			if not part.has("id"):
				next.slots[key] = previous[key]
				continue
			var entry := find_entry(key, part)
			if not entry.is_empty():
				requests[key] = {"entry": entry, "colors": part.get("colors", {}), "tint": part.get("tint", Color.WHITE)}
		var resolved := build_parts(requests, true)
		for key: String in resolved:
			if not resolved[key].is_empty():
				next.slots[key] = resolved[key]
		result.appearance = next
	return result

func _sheet(folder: String, action: String, variant: String, mapping: Dictionary = {}) -> Texture2D:
	var path := folder.path_join(action)
	if variant != "":
		var colored := _texture(path.path_join(variant + ".png"), mapping)
		if colored:
			return colored
	return _texture(path + ".png", mapping)

# A pending texture has no size yet. The main thread may upload it meanwhile.
static func _valid_sheet(texture: Texture2D) -> bool:
	var pixels: Image = texture.pixels if texture is Draft else null
	if pixels:
		return LPCAnimatedSprite2D.valid_size(pixels.get_size())
	return LPCAnimatedSprite2D.valid_sheet(texture)

func resolve(slot: String, entry: Dictionary, colors: Dictionary = {}, icon_only := false) -> Array:
	var mapping := palette.color_map(colors, entry.get("bases", {}))
	var parts: Array = []
	if entry.has("path"):
		var texture := _texture(entry.path)
		if _valid_sheet(texture):
			parts.append({"texture": texture, "z": LPCAnimatedSprite2D.ORDER.get(slot, 80), "path": entry.path, "label": entry.label})
		return parts
	for layer: Dictionary in entry.layers:
		var path: String = layer.path
		# File names use underscores where the definitions use spaces.
		var variant: String = entry.variant.replace(" ", "_")
		var custom: String = layer.custom
		var atlas := _texture(path.path_join(variant + ".png"), mapping) if variant != "" else null
		if custom != "":
			if not atlas:
				atlas = _texture(path + ".png", mapping)
			if CUSTOM.has(custom) and atlas:
				parts.append({"texture": atlas, "z": layer.z, "action": CUSTOM[custom][0], "size": CUSTOM[custom][1]})
			continue
		if _valid_sheet(atlas):
			parts.append({"texture": atlas, "z": layer.z})
			continue
		var sheets := {}
		for action: String in actions:
			var sheet := _sheet(path, action, variant, mapping)
			if sheet:
				sheets[action] = sheet
				if icon_only:
					break
		if not sheets.is_empty():
			parts.append({"sheets": sheets, "z": layer.z})
	for part: Dictionary in parts:
		part.label = entry.label
		part.id = entry.id
		part.variant = entry.variant
	return parts

func _icon_parts(entry: Dictionary) -> Array:
	var previous := _preview
	_preview = true
	var parts := resolve(entry.slot, entry, {}, true)
	_preview = previous
	return parts

func _face_base(head: Dictionary = {}) -> Array:
	if head.is_empty() and items.has("head"):
		head = items.head[0]
	return [] if head.is_empty() else _icon_parts(head)

# Keep a small independent texture per item, including the face used for context.
func item_icon(entry: Dictionary, head: Dictionary = {}) -> Texture2D:
	var detail: bool = entry.slot in FACE_DETAILS
	var key := str([entry.slot, entry.get("path", entry.get("id")), entry.get("variant")])
	if detail:
		key += str([head.get("path", head.get("id")), head.get("variant")])
	if _icons.has(key):
		return _icons[key]
	var parts := _icon_parts(entry)
	if detail and not parts.is_empty():
		parts.append_array(_face_base(head))
	_icons[key] = parts_icon(parts)
	return _icons[key]

func slot_icons(requests: Dictionary, head: Array) -> Dictionary:
	var result := {}
	for key: String in requests:
		var parts: Array = requests[key]
		if key in FACE_DETAILS and not parts.is_empty():
			parts = parts + (_face_base() if head.is_empty() else head)
		var icon := parts_icon(parts)
		if not icon and items.has(key):
			for entry: Dictionary in items[key].slice(0, 3):
				icon = item_icon(entry)
				if icon:
					break
		result[key] = icon
	return result

static func _pixels(texture: Texture2D) -> Image:
	if texture is Draft and texture.pixels:
		return texture.pixels
	var path := texture.resource_path
	if path.ends_with(".png") and FileAccess.file_exists(path):
		var source := Image.new()
		if source.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			return source
	return texture.get_image()

static func parts_icon(parts: Array) -> Texture2D:
	var pixels := icon_image(parts)
	return Draft.new(pixels) if pixels else null

static func icon_image(parts: Array) -> Image:
	# Try the same action, direction and frame across all layers.
	var poses := {}
	for part: Dictionary in parts:
		if part.has("sheets"):
			for action: String in part.sheets:
				if not poses.has(action):
					poses[action] = []
				poses[action].append([part.z, part.sheets[action], 64, 0])
		elif part.get("texture") is Texture2D:
			var action: String = part.get("action", "walk")
			if not poses.has(action):
				poses[action] = []
			poses[action].append([part.z, part.texture, part.get("size", 64), 0 if part.has("action") else 8])
	var actions := poses.keys()
	if actions.has("walk"):
		actions.erase("walk")
		actions.push_front("walk")
	for action: String in actions:
		var layers: Array = poses[action]
		layers.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var extent := 64
		var columns := 0
		for layer: Array in layers:
			var pixels := _pixels(layer[1])
			layer[1] = pixels
			if not pixels or pixels.is_empty():
				continue
			extent = maxi(extent, layer[2])
			columns = maxi(columns, int(pixels.get_width() / int(layer[2])))
		var frame := Image.create_empty(extent, extent, false, Image.FORMAT_RGBA8)
		for facing: int in [2, 1, 3, 0]:
			for column in columns:
				for layer: Array in layers:
					var pixels: Image = layer[1]
					var side: int = layer[2]
					var region := Rect2i(column * side, (int(layer[3]) + facing) * side, side, side)
					if not pixels or not Rect2i(Vector2i.ZERO, pixels.get_size()).encloses(region):
						continue
					var tile := pixels.get_region(region)
					tile.convert(Image.FORMAT_RGBA8)
					frame.blend_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), (frame.get_size() - tile.get_size()) / 2)
				var used := frame.get_used_rect()
				if used.has_area():
					var length := maxi(used.size.x, used.size.y) + 2
					var icon := Image.create_empty(length, length, false, Image.FORMAT_RGBA8)
					icon.blit_rect(frame, used, (icon.get_size() - used.size) / 2)
					if length < 24:
						icon.resize(24, 24, Image.INTERPOLATE_NEAREST)
					return icon
	return null

func from_character(path: String) -> LPCAppearance:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("layers") is Array:
		return null
	var body := str(data.get("bodyTypeName", body_type))
	if body in BODIES and body != body_type:
		scan(root, body)
	var result := LPCAppearance.new()
	result.body_type = body_type
	var folder := "spritesheets" if archive else root.path_join("spritesheets")
	if not archive and not DirAccess.dir_exists_absolute(folder):
		folder = root
	for layer: Variant in data.layers:
		if not layer is Dictionary or not layer.has("parentName"):
			continue
		var slot := str(layer.parentName)
		if not result.slots.has(slot):
			for entry: Dictionary in items.get(slot, []):
				var name := str(layer.get("name", "")).replace("_", " ").to_lower()
				if entry.has("id") and str(entry.label).get_slice(" · ", 0).to_lower() == name and entry.variant in ["", layer.get("variant")]:
					var parts := resolve(slot, entry)
					if not parts.is_empty():
						result.slots[slot] = parts
						break
		if result.slots.has(slot) and result.slots[slot][0].has("id"):
			continue
		var file := str(layer.get("fileName", ""))
		if ".." in file or file.is_absolute_path():
			continue
		var texture := _texture(folder.path_join(file))
		var custom := str(layer.get("custom_animation", ""))
		if texture and (CUSTOM.has(custom) or (custom == "" and _valid_sheet(texture))):
			var part := {"texture": texture, "z": int(layer.get("zPos", 0)), "label": layer.get("name", slot)}
			if CUSTOM.has(custom):
				part.action = CUSTOM[custom][0]
				part.size = CUSTOM[custom][1]
			if not result.slots.has(slot):
				result.slots[slot] = []
			result.slots[slot].append(part)
	return result
