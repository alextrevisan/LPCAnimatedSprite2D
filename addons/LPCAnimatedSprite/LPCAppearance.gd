@tool
class_name LPCAppearance extends Resource

## Slot -> array of {texture, z, action?, size?}. Only the selected textures
## become dependencies of a saved scene or preset.
@export_storage var body_type := "male"
@export_storage var slots: Dictionary = {}

func with_slot(slot: String, parts: Array) -> LPCAppearance:
	var result := LPCAppearance.new()
	result.body_type = body_type
	result.slots = slots.duplicate()
	if parts.is_empty():
		result.slots.erase(slot)
	else:
		result.slots[slot] = parts.duplicate(true)
	return result
