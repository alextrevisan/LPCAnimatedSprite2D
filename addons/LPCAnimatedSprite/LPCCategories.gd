@tool
extends RefCounted
## Order, names and nesting of the catalog slots in the part tree.

const OTHER := "Other"
const SECTIONS := {
	"Body": ["body", "wings", "tail", "shadow", "wheelchair", "prosthesis_hand", "prosthesis_leg"],
	"Head": ["head", "face", "expression", "eyes", "eyebrows", "nose", "ears", "horns", "fins", "wrinkles"],
	"Hair": ["hair", "hairextl", "hairextr", "ponytail", "updo", "beard", "beards", "mustache"],
	"Headwear": ["hat", "visor", "accessory", "bandana", "headcover", "hairtie"],
	"Accessories": ["facial_eyes", "eyepatch", "facial_mask", "facial_left", "facial_right",
		"earrings", "necklace", "charm", "neck", "ring"],
	"Clothing": ["torso", "clothes", "sleeves", "vest", "jacket", "dress", "overalls", "apron",
		"wrists", "belt", "buckles", "sash", "legs", "socks", "shoes"],
	"Armor": ["armour", "chainmail", "shoulders", "bauldron", "arms", "bracers", "gloves"],
	"Back": ["cape", "backpack", "cargo", "quiver"],
	"Weapons & Shields": ["weapon", "ammo", "shield"],
	"Injuries": ["wound_brain", "wound_eye_left", "wound_eye_right", "wound_mouth",
		"wound_arm", "wound_ribs", "bandages", "bones"]
}
const ICONS := {
	"Body": "body", "Head": "head", "Hair": "hair", "Headwear": "hat", "Accessories": "ring",
	"Clothing": "torso", "Armor": "armour", "Back": "backpack", "Weapons & Shields": "weapon",
	"Injuries": "bandage", OTHER: "generic"
}
const LABELS := {
	"accessory": "Helmet Accessories", "ammo": "Ammo", "arms": "Arm Armor", "armour": "Body Armor",
	"bandana": "Bandanas", "body": "Base Body", "head": "Head Shape", "beard": "Beards", "cape": "Capes", "charm": "Charms", "clothes": "Shirts",
	"dress": "Dresses", "expression": "Expressions", "facial_eyes": "Glasses & Eyepatches",
	"facial_left": "Left Monocle", "facial_mask": "Masks", "facial_right": "Right Monocle",
	"hair": "Hairstyles", "hairextl": "Left Extension", "hairextr": "Right Extension",
	"hairtie": "Hair Ties", "hat": "Hats & Helmets", "headcover": "Headbands", "jacket": "Jackets",
	"legs": "Pants & Skirts", "mustache": "Mustaches", "neck": "Neckwear", "necklace": "Necklaces",
	"ponytail": "Topknots", "prosthesis_hand": "Hand Prosthesis", "prosthesis_leg": "Leg Prosthesis",
	"ring": "Rings", "shield": "Shields", "tail": "Tails", "updo": "Buns", "vest": "Vests",
	"visor": "Visors", "weapon": "Weapons", "wound_eye_left": "Left Eye Wound",
	"wound_eye_right": "Right Eye Wound", "wound_arm": "Arm Wound", "wound_brain": "Brain Wound",
	"wound_mouth": "Mouth Wound", "wound_ribs": "Rib Wound", "wrists": "Cuffs",
	"earring_left": "Left Earring", "earring_right": "Right Earring", "ears_inner": "Inner Ears",
	"expression_crying": "Tears", "facial_left_trim": "Left Monocle Frame",
	"facial_right_trim": "Right Monocle Frame", "hairtie_rune": "Hair Tie Rune",
	"headcover_rune": "Headband Rune", "shoes_toe": "Shoe Toes",
	"weapon_magic_crystal": "Magic Crystal", "wings_dots": "Wing Dots", "wings_edge": "Wing Edges"
}
## Layers that complete another slot but do not share its prefix.
const PARENTS := {
	"inner_ear": "ears", "furry_ears": "ears", "furry_ears_skin": "ears",
	"earring_left": "earrings", "earring_right": "earrings"
}

static func section(slot: String) -> String:
	var key := slot
	while not key.is_empty():
		key = PARENTS.get(key, key)
		for name: String in SECTIONS:
			if key in SECTIONS[name]:
				return name
		key = key.substr(0, maxi(0, key.rfind("_")))
	return OTHER

static func _listed(slot: String) -> bool:
	return SECTIONS.values().any(func(slots: Array) -> bool: return slot in slots)

## Slot that this one completes: wings_dots -> wings. Empty for main slots.
static func parent(slot: String, available: Dictionary) -> String:
	if _listed(slot):
		return ""
	var key: String = PARENTS.get(slot, slot)
	while not key.is_empty():
		if key != slot and _listed(key):
			return key if available.has(key) else ""
		key = key.substr(0, maxi(0, key.rfind("_")))
	return ""

static func label(slot: String) -> String:
	return LABELS.get(slot, slot.capitalize())

## Name of a catalog folder. A folder that repeats its slot or holds all the
## others has no name of its own.
static func folder_label(slot: String, folder: String, folders: Array) -> String:
	var name := folder.get_file()
	var holds_all := func(parent: String) -> bool:
		return folders.all(func(other: String) -> bool: return other == parent or other.begins_with(parent + "/"))
	if holds_all.call(folder) or (name in [slot, slot + "s"] and not folders.any(holds_all)):
		return "General"
	return name.capitalize()

## Main slots in display order, each followed by the slots that complete it.
static func sorted(slots: Array) -> Array[String]:
	var result: Array[String] = []
	var available := {}
	for slot: String in slots:
		available[slot] = true
	var rest := slots.filter(func(slot: String) -> bool: return not _listed(slot))
	rest.sort()
	for name: String in SECTIONS.keys() + [OTHER]:
		for slot: String in SECTIONS.get(name, []):
			if available.has(slot):
				result.append(slot)
				for extra: String in rest:
					if parent(extra, available) == slot:
						result.append(extra)
		for extra: String in rest:
			if section(extra) == name and parent(extra, available).is_empty():
				result.append(extra)
	return result
