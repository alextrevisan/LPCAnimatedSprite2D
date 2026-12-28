@tool
class_name LPCAppearance extends Resource

## Slot -> array of {texture, z, action?, size?}. Only the selected textures
## become dependencies of a saved scene or preset.
@export_storage var body_type := "male"
@export_storage var slots: Dictionary = {}

func with_slot(slot: String, parts: Array) -> LPCAppearance:
	return with_slots({slot: parts})

## Change several slots at once: {slot: parts}. An empty array removes the piece.
## Assigning the result to a node rebuilds it only once.
func with_slots(changes: Dictionary) -> LPCAppearance:
	var result := LPCAppearance.new()
	result.body_type = body_type
	result.slots = slots.duplicate()
	for slot: String in changes:
		if changes[slot].is_empty():
			result.slots.erase(slot)
			continue
		var parts: Array = changes[slot].duplicate(true)
		# Numbers read from JSON are floats.
		for part: Dictionary in parts:
			for key: String in ["z", "size"]:
				if part.get(key) is float:
					part[key] = int(part[key])
		result.slots[slot] = parts
	return result
