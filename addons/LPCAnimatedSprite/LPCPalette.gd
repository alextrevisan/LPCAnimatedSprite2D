@tool
extends RefCounted

# "texture|colors" -> WeakRef of the recolored texture
static var _recolored := {}

var materials := {}
var defaults := {}

func register(file: String, data: Dictionary) -> void:
	var material := file.get_base_dir().get_file()
	var name := file.get_file().get_basename()
	if name.begins_with("meta_"):
		defaults[material] = str(data.get("default", "ulpc")) + "/" + str(data.get("base", ""))
		return
	var family := name.trim_prefix(material + "_")
	if not materials.has(material):
		materials[material] = {}
	for key: String in data:
		var ramp: Variant = data[key]
		if ramp is Array and not ramp.is_empty() and ramp[0] is String:
			var colors: Array[Color] = []
			for hex: String in ramp:
				colors.append(Color.from_string(hex, Color.WHITE))
			materials[material][family + "/" + key] = colors

func base_colors(definition: Dictionary) -> Dictionary:
	var result := {}
	var recolors: Variant = definition.get("recolors", {})
	if recolors is Dictionary:
		var sources: Array = [recolors] if recolors.has("material") else recolors.values()
		for source: Variant in sources:
			if source is Dictionary and source.has("base") and source.has("material"):
				result[source.material] = "ulpc/" + str(source.base)
	return result

func channels(definition: Dictionary) -> Dictionary:
	var result := {}
	var recolors: Variant = definition.get("recolors", {})
	if not recolors is Dictionary:
		return result
	var sources: Array = [recolors] if recolors.has("material") else recolors.values()
	for source: Variant in sources:
		if source is Dictionary and source.has("material"):
			result[source.material] = source.get("palettes", [])
	if definition.get("match_body_color", false) and not result.has("body"):
		result.body = []
	return result

func options(material: String, families: Array) -> Dictionary:
	var result := {}
	for key: String in materials.get(material, {}):
		if families.is_empty() or key.get_slice("/", 0) in families:
			result[key] = materials[material][key]
	return result

func color_map(choices: Dictionary, bases: Dictionary = {}) -> Dictionary:
	var mapping := {}
	for material: String in choices:
		var ramps: Dictionary = materials.get(material, {})
		var source: Array = ramps.get(bases.get(material, defaults.get(material, "")), [])
		var target: Array = ramps.get(choices[material], [])
		if source.is_empty() or source == target or target.is_empty():
			continue
		mapping.merge(ramp_map(source, target), true)
	return mapping

## Colors of `source` -> colors of `target`, for recolor(). A ramp has Colors or
## hexadecimal strings, from dark to light. `aliases` has tones that the art uses
## outside the ramp: {tone: index in source}.
static func ramp_map(source: Array, target: Array, aliases := {}) -> Dictionary:
	var mapping := {}
	if target.is_empty():
		return mapping
	for i in source.size():
		mapping[_rgba(source[i])] = _rgba(target[_matching(i, source, target)])
	for tone: Variant in aliases:
		mapping[_rgba(tone)] = _rgba(target[_matching(int(aliases[tone]), source, target)])
	return mapping

static func _matching(index: int, source: Array, target: Array) -> int:
	return roundi(float(index) * (target.size() - 1) / maxi(1, source.size() - 1))

static func _rgba(color: Variant) -> int:
	return (color if color is Color else Color.from_string(str(color), Color.WHITE)).to_rgba32()

## A copy of the texture with other colors. Equal requests share the copy, which
## leaves the memory with its last user.
static func recolored(texture: Texture2D, mapping: Dictionary) -> Texture2D:
	if mapping.is_empty():
		return texture
	var source := texture.resource_path if not texture.resource_path.is_empty() else str(texture.get_instance_id())
	var key := [source, mapping]
	var known: WeakRef = _recolored.get(key)
	var result: Texture2D = known.get_ref() if known else null
	if not result:
		for old: Array in _recolored.keys():
			if not _recolored[old].get_ref():
				_recolored.erase(old)
		result = ImageTexture.create_from_image(recolor(pixels(texture), mapping))
		_recolored[key.duplicate(true)] = weakref(result)
	return result

## Pixels of a texture that can be read and changed.
static func pixels(texture: Texture2D) -> Image:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	return image

static func portable(image: Image) -> PortableCompressedTexture2D:
	var texture := PortableCompressedTexture2D.new()
	texture.keep_compressed_buffer = true
	texture.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	return texture

# RGBA8 is little-endian when viewed as a signed PackedInt32Array.
# Search the immutable source so a destination color cannot be remapped twice.
static func _pixel(color: int) -> int:
	var red := (color >> 24) & 255
	var green := (color >> 16) & 255
	var blue := (color >> 8) & 255
	return -16777216 | (blue << 16) | (green << 8) | red

static func recolor(image: Image, mapping: Dictionary) -> Image:
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var source := image.get_data().to_int32_array()
	var output := source.duplicate()
	# Custom sheets may contain partially transparent edges. Keep their alpha.
	if image.detect_alpha() == Image.ALPHA_BLEND:
		var lookup := {}
		for key: int in mapping:
			lookup[_pixel(key)] = _pixel(mapping[key]) & 0xffffff
		for i in source.size():
			var pixel := source[i]
			var opaque := pixel | -16777216
			if pixel >> 24 and lookup.has(opaque):
				output[i] = (pixel & 0xff000000) | lookup[opaque]
		return Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, output.to_byte_array())
	for key: int in mapping:
		var original := _pixel(key)
		var replacement := _pixel(mapping[key])
		if original == replacement:
			continue
		var i := source.find(original)
		while i >= 0:
			output[i] = replacement
			i = source.find(original, i + 1)
	return Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, output.to_byte_array())
