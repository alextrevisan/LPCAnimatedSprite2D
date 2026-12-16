@tool
extends RefCounted
## Rows, frames and directions of a standard 64 px LPC sheet.

const SIZE := 64
const ALL := {"north": 0, "west": 1, "south": 2, "east": 3}
## Action -> first row in a combined sheet.
const ROWS := {
	"spellcast": 0, "thrust": 4, "walk": 8, "slash": 12, "shoot": 16, "hurt": 20, "climb": 21,
	"idle": 22, "jump": 26, "sit": 30, "emote": 34, "run": 38, "combat_idle": 42,
	"backslash": 46, "halfslash": 50
}
const DIRECTIONS := {"hurt": {"south": 0}, "climb": {"north": 0}}
const COLUMNS := {
	"spellcast": [0, 1, 2, 3, 4, 5, 6],
	"thrust": [0, 1, 2, 3, 4, 5, 6, 7],
	"walk": [1, 2, 3, 4, 5, 6, 7, 8],
	"slash": [0, 1, 2, 3, 4, 5],
	"shoot": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
	"hurt": [0, 1, 2, 3, 4, 5],
	"climb": [0, 1, 2, 3, 4, 5],
	"idle": [0, 0, 1],
	"jump": [0, 1, 2, 3, 4, 1],
	"sit": [0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2],
	"emote": [0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2],
	"run": [0, 1, 2, 3, 4, 5, 6, 7],
	"combat_idle": [0, 0, 1],
	"backslash": [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12],
	"halfslash": [0, 1, 2, 3, 4, 5, 6]
}
const SPEED := 8.0

static func directions(action: String) -> Dictionary:
	return DIRECTIONS.get(action, ALL)
