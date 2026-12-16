@tool
extends RefCounted
## Monochrome vector icons for the categories of the part tree.

const NORMAL := Color("c3ccd6")
const EQUIPPED := Color("69dfd2")
const GRID := 16.0
const SIZE := 18.0
const FOLDER := "res://addons/LPCAnimatedSprite/icons"
## Catalog slots without an icon of their own. Suffixes such as _trim are
## dropped before the lookup, so only the base name is needed.
const ALIASES := {
	"accessory": "helmet", "ammo": "bow", "apron": "dress", "bandages": "bandage",
	"bandana": "hat", "bauldron": "shoulders", "beards": "beard", "bones": "bone",
	"buckles": "belt", "cargo": "backpack", "chainmail": "armour", "charm": "necklace",
	"clip": "hair", "clothes": "torso", "earring": "earrings", "expression": "face",
	"facial": "glasses", "facial_mask": "mask", "feet": "shoes", "furry_ears": "ears",
	"hairextl": "hair", "hairextr": "hair", "hairtie": "hair", "headcover": "hat",
	"headwear": "hat", "inner_ear": "ears", "leather_armor_belt": "belt", "neck": "necklace",
	"overalls": "dress", "ponytail": "hair", "prosthesis": "bone", "quiver": "bow",
	"sash": "belt", "sleeves": "torso", "stomach": "body", "updo": "hair",
	"vest": "jacket", "visor": "helmet", "weapon_magic": "magic", "weapons": "weapon",
	"wound": "bandage", "wrinkles": "face", "wrists": "bracers"
}
## Full folders, because names such as "magic" exist under hats and weapons.
const GROUPS := {
	"headwear/accessories/eyepatch": "eyepatch", "headwear/helmets/helmets": "helmet",
	"legs/skirts": "dress", "tools": "tools", "torso/dresses": "dress",
	"weapons/blunt": "blunt", "weapons/magic": "magic", "weapons/polearm": "polearm",
	"weapons/ranged": "bow", "weapons/ranged/bow": "bow", "weapons/sword": "weapon"
}

static var _textures := {}

static func _path(id: String) -> String:
	return FOLDER.path_join(id + ".svg")

static func has_icon(id: String) -> bool:
	return not id.is_empty() and FileAccess.file_exists(_path(id))

static func for_slot(slot: String) -> Texture2D:
	var id := slot
	while not id.is_empty():
		if ALIASES.has(id):
			return texture(ALIASES[id])
		if has_icon(id):
			return texture(id)
		id = id.substr(0, maxi(0, id.rfind("_")))
	return texture("generic")

static func for_group(slot: String, folder: String) -> Texture2D:
	return texture(GROUPS[folder]) if GROUPS.has(folder) else for_slot(slot)

## Rasterized at the editor scale, so the icons stay sharp on HiDPI screens.
static func texture(id: String) -> Texture2D:
	if not _textures.has(id):
		var image := Image.new()
		var scale := SIZE * EditorInterface.get_editor_scale() / GRID
		var error := image.load_svg_from_string(FileAccess.get_file_as_string(_path(id)), scale)
		_textures[id] = ImageTexture.create_from_image(image) if error == OK else null
	return _textures[id]
