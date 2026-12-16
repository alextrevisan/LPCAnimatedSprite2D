@tool
extends RefCounted

# Source rows and frame indices from ULPC sources/custom-animations.ts.
const EXTRA := {
	"slash_reverse_oversize": ["slash", [5, 4, 3, 2, 1, 0]],
	"tool_axe": ["slash", [5, 5, 4, 4, 3, 1, 0, 0, 0, 0]],
	"tool_hammer": ["slash", [5, 5, 4, 4, 1, 0, 0, 0, 0]],
	"tool_rod": ["thrust", [0, 1, 2, 3, 4, 5, 4, 4, 4, 5, 4, 2, 3]],
	"wheelchair": ["sit", [2, 2]],
	"tool_whip": ["slash", [0, 1, 4, 5, 3, 2, 2, 1]],
	"whip_oversize": ["slash", [0, 1, 4, 5, 3, 2, 2, 1]]
}

static func columns(action: String, direction: String) -> Array:
	if action in ["tool_whip", "whip_oversize"]:
		match direction:
			"west": return [0, 1, 5, 4, 3, 3, 3, 2, 1]
			"south": return [0, 1, 5, 4, 3, 3, 2] if action == "whip_oversize" else [0, 1, 5, 4, 3, 3, 2, 1]
			"east": return [0, 1, 5, 4, 3, 3, 3, 2]
	return EXTRA[action][1]
