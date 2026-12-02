extends Control

var player_name: String = "Player 1"
var player_role: String = ""
var role_visible: bool = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func _on_button_pressed() -> void:
	role_visible = true
	var role_label = $RoleLabel
	
	if role_visible:
		role_label.text = player_role
		
func _on_hide_button_pressed() -> void:
	role_visible = false
	$RoleLabel.text = "Your role is hidden"
	
func set_player_role(name: String, role: String) -> void:
	player_name = name
	player_role = role
	$Label.text = player_name
