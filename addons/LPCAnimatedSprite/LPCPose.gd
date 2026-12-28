@tool
extends RefCounted
## Which sheet and row a part shows in an action. The node and the still pictures
## use the same rules.

const Cycles := preload("LPCCycles.gd")
const Layout := preload("LPCLayout.gd")
const Palette := preload("LPCPalette.gd")
const FACINGS := ["north", "west", "south", "east"]

## Frames of an action in a direction. 0 for an unknown action.
static func frame_count(action: String, facing := "south") -> int:
	if Cycles.EXTRA.has(action):
		return Cycles.columns(action, facing).size()
	return Layout.COLUMNS.get(action, []).size()

## Column of the first frame of an action in the sheet of the body.
static func first_column(action: String, facing := "south") -> int:
	if Cycles.EXTRA.has(action):
		return Cycles.columns(action, facing)[0]
	return Layout.COLUMNS.get(action, [0])[0]

## Seconds that an action takes, at `speed` times the LPC pace.
static func seconds(action: String, speed := 1.0, facing := "south") -> float:
	return frame_count(action, facing) / (Layout.SPEED * speed)

## Does the piece stand on its first walk pose? True when no part brings an idle.
static func stands_on_walk(parts: Array) -> bool:
	for part: Dictionary in parts:
		if part.has("sheets"):
			if part.sheets.has("idle"):
				return false
		elif part.has("action"):
			if part.action == "idle":
				return false
		elif part.get("texture") is Texture2D and part.texture.get_height() >= 26 * Layout.SIZE:
			return false
	return true

## {texture, region, fixed, sequential}: the first cell of the row of the part.
## `fixed` holds that cell for the whole action. `sequential` counts the columns from
## 0 instead of following the body. Empty when the part is not drawn.
static func locate(part: Dictionary, action: String, facing: String, on_walk := false) -> Dictionary:
	var motion: String = Cycles.EXTRA[action][0] if Cycles.EXTRA.has(action) else action
	var row := 0 if motion in ["hurt", "climb"] else FACINGS.find(facing)
	var size: int = part.get("size", Layout.SIZE)
	var sheet: Texture2D = part.get("texture")
	var fixed := false
	if part.has("sheets"):
		sheet = part.sheets.get(motion)
		if not sheet and motion == "idle":
			sheet = part.sheets.get("walk")
			fixed = true
	elif part.has("action"):
		if part.action != action:
			fixed = on_walk and action == "idle" and part.action == "walk"
			if not fixed:
				return {}
	elif sheet:
		fixed = motion == "idle" and sheet.get_height() < 26 * Layout.SIZE
		row += Layout.ROWS.walk if fixed else int(Layout.ROWS.get(motion, 0))
	if not sheet or row < 0 or sheet.get_height() < (row + 1) * size:
		return {}
	var sequential: bool = part.has("action") and Cycles.EXTRA.has(action) and action not in ["tool_axe", "tool_hammer"]
	return {"texture": sheet, "region": Rect2(0, row * size, size, size), "fixed": fixed, "sequential": sequential}

## [{z, image}] of a piece in the first frame of an action, from back to front.
## `mapping` swaps colors as in LPCPalette.recolor(). The tint of each part is applied.
static func layers(parts: Array, action := "idle", facing := "south", mapping := {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var on_walk := stands_on_walk(parts)
	for part: Dictionary in parts:
		var cell := locate(part, action, facing, on_walk)
		if cell.is_empty():
			continue
		var region := Rect2i(cell.region)
		if not cell.fixed and not cell.sequential:
			region.position.x = first_column(action, facing) * region.size.x
		if region.end.x > cell.texture.get_width():
			continue
		var image := Palette.pixels(cell.texture).get_region(region)
		image.convert(Image.FORMAT_RGBA8)
		if not mapping.is_empty():
			image = Palette.recolor(image, mapping)
		_dye(image, part.get("tint", Color.WHITE))
		result.append({"z": int(part.z), "image": image})
	return stack(result)

# Multiply an RGBA8 image by a color, as self_modulate does.
static func _dye(image: Image, tint: Color) -> void:
	if tint == Color.WHITE:
		return
	var bytes := image.get_data()
	for channel: int in 4:
		if tint[channel] != 1.0:
			for i in range(channel, bytes.size(), 4):
				bytes[i] = clampi(roundi(bytes[i] * tint[channel]), 0, 255)
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, bytes)

## Sort by z. Equal depths keep their order, as in the node.
static func stack(list: Array[Dictionary]) -> Array[Dictionary]:
	var order := PackedInt64Array()
	for i in list.size():
		order.append((int(list[i].z) << 32) | i)
	order.sort()
	var result: Array[Dictionary] = []
	for key in order:
		result.append(list[key & 0xffffffff])
	return result

## The piece in one image, as large as its largest cell. Null when nothing is drawn.
static func picture(parts: Array, action := "idle", facing := "south", mapping := {}) -> Image:
	var list := layers(parts, action, facing, mapping)
	if list.is_empty():
		return null
	var extent := 0
	for layer: Dictionary in list:
		extent = maxi(extent, layer.image.get_width())
	var result := Image.create_empty(extent, extent, false, Image.FORMAT_RGBA8)
	for layer: Dictionary in list:
		var image: Image = layer.image
		result.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), (result.get_size() - image.get_size()) / 2)
	return result
