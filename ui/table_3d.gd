extends Node3D
##
## A small, low-poly 3D card table that sits behind the 2D interface.
## Kept deliberately cheap (no shadows, low segment counts) so it also runs
## on Android / GL Compatibility renderers.
##

var _time := 0.0
var _floaters: Array[Dictionary] = []
var _coins: Array[Dictionary] = []

@onready var camera: Camera3D = $Camera3D
@onready var floating_cards: Node3D = $FloatingCards
@onready var coins: Node3D = $Coins


func _ready() -> void:
	for card in floating_cards.get_children():
		if card is Node3D:
			_floaters.append({
				"node": card,
				"base_y": card.position.y,
				"base_rotation": card.rotation,
				"phase": randf() * TAU,
			})

	for coin in coins.get_children():
		if coin is Node3D:
			_coins.append({
				"node": coin,
				"phase": randf() * TAU,
			})


func _process(delta: float) -> void:
	_time += delta

	for entry in _floaters:
		var node: Node3D = entry["node"]
		var base_rotation: Vector3 = entry["base_rotation"]
		var phase: float = entry["phase"]
		var base_y: float = entry["base_y"]

		node.position.y = base_y + sin(_time * 0.7 + phase) * 0.07
		node.rotation.y = base_rotation.y + sin(_time * 0.32 + phase) * 0.12
		node.rotation.x = base_rotation.x + cos(_time * 0.45 + phase) * 0.025

	for entry in _coins:
		var node: Node3D = entry["node"]
		node.rotation.y += delta * 0.45

	if camera:
		camera.position.x = sin(_time * 0.09) * 0.22
		camera.position.y = 6.3 + sin(_time * 0.12) * 0.06
		camera.look_at(Vector3(0.0, 0.2, 0.0))
