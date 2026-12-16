extends Node2D

const KNIGHT := preload("res://example_assets/knight.tres")
const MACE := preload("res://example_assets/mace.tres")
const LEATHER := preload("res://example_assets/leather.tres")
const DIRECTIONS := ["south", "west", "north", "east"]

@onready var player: LPCAnimatedSprite2D = $Player
@onready var npc: LPCAnimatedSprite2D = $NPC

func _ready() -> void:
	npc.equip_from("armour", LEATHER)
	npc.unequip("shield")
	npc.unequip("weapon")
	_button("Sword", player.equip_from.bind("weapon", KNIGHT))
	_button("Mace", player.equip_from.bind("weapon", MACE))
	_button("Disarm", player.unequip.bind("weapon"))
	_button("Shield", _toggle.bind("shield"))
	_button("Armor", _armour)
	_button("Turn", _turn)
	_button("Stop", _play.bind("idle"))
	_button("Walk", _play.bind("walk"))
	_button("Attack", _play.bind("slash"))

func _button(label: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.x = 112
	button.pressed.connect(callback)
	$Controls.add_child(button)

func _toggle(slot: String) -> void:
	if player.slots.has(slot):
		player.unequip(slot)
	else:
		player.equip_from(slot, KNIGHT)

func _armour() -> void:
	var leather: bool = player.slots.armour == LEATHER.slots.armour
	player.equip_from("armour", KNIGHT if leather else LEATHER)

func _turn() -> void:
	var next := (DIRECTIONS.find(player.direction) + 1) % DIRECTIONS.size()
	player.play_animation(player.current_animation, DIRECTIONS[next])

func _play(action: String) -> void:
	player.play_animation(action, player.direction)
