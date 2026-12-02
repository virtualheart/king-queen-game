extends Control

var player_count: int = 0
var roles: Array[String] = []
var players: Array[String] = []
var player_roles: Dictionary = {}


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func _on_button_pressed() -> void:
	print("4 players selected")
	player_count = 4
	create_roles()
	create_players()
	assign_roles()

func _on_button_2_pressed() -> void:
	print("5 players selected")
	player_count = 5
	create_roles()
	create_players()
	assign_roles()
	

func _on_button_3_pressed() -> void:
	print("6 players selected")
	player_count = 6
	create_roles()
	create_players()
	assign_roles()

	
func create_roles() -> void:
	roles.clear()
	roles.append("King")
	roles.append("Queen")
	if player_count >= 5:
		roles.append("Bishop")
	roles.append("Police")
	if player_count >= 6:
		roles.append("Milkman")
	roles.append("Thief")
	roles.shuffle()
	print("Roles:", roles)

func create_players() -> void:
	players.clear()
	for i in range(player_count):
		players.append("Player " + str(i + 1))
	print("Players:", players)
	
func assign_roles() -> void:
	player_roles.clear()
	for i in range(player_count):
		player_roles[players[i]] = roles[i]	
	print("Player roles:", player_roles)
