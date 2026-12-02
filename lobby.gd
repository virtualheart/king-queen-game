extends Control

const UITheme := preload("res://ui/ui_theme.gd")

const PORT := 13579
const MAX_PLAYERS := 6
const MIN_PLAYERS := 4
const GAME_SCENE := "res://game.tscn"

var peer := ENetMultiplayerPeer.new()

var players: Dictionary = {}
var player_ready: Dictionary = {}

var is_host := false
var is_in_room := false
var my_name := ""
var can_start_game := false

@onready var menu_panel: PanelContainer = %MenuPanel
@onready var room_panel: PanelContainer = %RoomPanel
@onready var create_room_button: Button = %CreateRoomButton
@onready var join_room_button: Button = %JoinRoomButton
@onready var ip_address: LineEdit = %IpAddress
@onready var player_name_edit: LineEdit = %PlayerName
@onready var player_list_label: Label = %PlayerListLabel
@onready var player_count_label: Label = %PlayerCountLabel
@onready var ready_button: Button = %ReadyButton
@onready var back_button: Button = %BackButton
@onready var status_label: Label = %StatusLabel
@onready var play_button: Button = %PlayButton
@onready var music_button: Button = %MusicButton
@onready var timer_row: VBoxContainer = %TimerRow
@onready var timer_slider: HSlider = %TimerSlider
@onready var timer_value_label: Label = %TimerValueLabel
@onready var find_rooms_button: Button = %FindRoomsButton
@onready var nearby_rooms: OptionButton = %NearbyRooms
@onready var share_row: VBoxContainer = %ShareRow
@onready var share_label: Label = %ShareLabel
@onready var copy_address_button: Button = %CopyAddressButton
@onready var help_overlay: Control = %HelpOverlay
@onready var help_button: Button = %HelpButton
@onready var close_help_button: Button = %CloseHelpButton
@onready var help_text: RichTextLabel = %HelpText
@onready var play_computer_button: Button = %PlayComputerButton
@onready var computer_players: OptionButton = %ComputerPlayers

var discovered_rooms: Array = []


func _ready() -> void:
	theme = UITheme.build()

	# Drop any connection left over from a finished game.
	_close_network()

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	player_name_edit.text_submitted.connect(_on_name_submitted)
	timer_slider.value_changed.connect(_on_timer_slider_value_changed)
	music_button.pressed.connect(_on_music_button_pressed)
	AudioDirector.music_state_changed.connect(_sync_music_button)

	computer_players.clear()
	computer_players.add_item("OFFLINE TABLE — 4 PLAYERS (3 bots)", 0)
	computer_players.add_item("OFFLINE TABLE — 6 PLAYERS (5 bots)", 1)
	computer_players.select(0)

	find_rooms_button.pressed.connect(_on_find_rooms_pressed)
	play_computer_button.pressed.connect(_on_play_computer_pressed)
	nearby_rooms.item_selected.connect(_on_nearby_room_selected)
	copy_address_button.pressed.connect(_on_copy_address_pressed)
	help_button.pressed.connect(_show_help)
	close_help_button.pressed.connect(_hide_help)
	NetServices.rooms_changed.connect(_on_rooms_changed)
	NetServices.upnp_finished.connect(_on_upnp_finished)
	help_text.text = _build_help_text()

	GameData.police_timer = float(timer_slider.value)
	_on_timer_slider_value_changed(timer_slider.value)
	_sync_music_button(AudioDirector.music_enabled)
	_wire_ui_sounds(self)

	AudioDirector.play_music("lobby")
	_show_main_menu()


func _show_main_menu() -> void:
	is_in_room = false
	is_host = false

	NetServices.stop_hosting()

	menu_panel.visible = true
	room_panel.visible = false
	share_row.visible = false
	help_overlay.visible = false
	nearby_rooms.visible = false
	nearby_rooms.clear()
	discovered_rooms.clear()

	status_label.text = "Host a table, find a room nearby, or join by address."
	status_label.add_theme_color_override("font_color", UITheme.MUTED)


func _show_waiting_room() -> void:
	menu_panel.visible = false
	room_panel.visible = true
	timer_row.visible = is_host
	share_row.visible = is_host

	if is_host:
		status_label.text = "Room is open. Waiting for everyone to ready up."
		play_button.visible = true
		play_button.disabled = true
		play_button.text = "START GAME"
		_update_share_label()
	else:
		status_label.text = "Connected. Waiting for the host to start..."
		play_button.visible = false

	status_label.add_theme_color_override("font_color", UITheme.MUTED)
	_update_player_list()


func _on_create_room_button_pressed() -> void:
	my_name = _get_my_name()

	GameData.vs_computer = false

	if my_name.is_empty():
		_set_error("Please enter a username first.")
		return

	_close_network()

	peer = ENetMultiplayerPeer.new()

	var error := peer.create_server(PORT, MAX_PLAYERS)

	if error != OK:
		print("Could not create server. Error: ", error)
		_set_error("Could not open a room on port %d." % PORT)
		return

	multiplayer.multiplayer_peer = peer

	is_host = true
	is_in_room = true

	var my_id := multiplayer.get_unique_id()

	players.clear()
	players[my_id] = my_name
	player_ready[my_id] = false

	print("Room created! Host ID: ", my_id, " name: ", my_name)

	NetServices.start_hosting(my_name, PORT, players.size())
	_show_waiting_room()
	_update_player_list()


func _on_join_room_button_pressed() -> void:
	my_name = _get_my_name()

	GameData.vs_computer = false

	if my_name.is_empty():
		_set_error("Please enter a username first.")
		return

	var target_ip: String = NetServices.clean_address(ip_address.text)

	if target_ip.is_empty() and nearby_rooms.selected >= 0 and nearby_rooms.item_count > 0:
		var room_index := nearby_rooms.selected
		if room_index < discovered_rooms.size():
			target_ip = str(discovered_rooms[room_index].get("ip", ""))

	if target_ip.is_empty():
		_set_error("Enter the host address, or tap FIND ROOMS.")
		return

	_close_network()

	peer = ENetMultiplayerPeer.new()

	var error := peer.create_client(target_ip, PORT)

	if error != OK:
		print("Could not connect. Error: ", error)
		_set_error("Could not reach a room at %s." % target_ip)
		return

	multiplayer.multiplayer_peer = peer

	is_host = false
	is_in_room = true

	print("Connecting to room as: ", my_name)

	_show_waiting_room()
	status_label.text = "Connecting to %s..." % target_ip
	status_label.add_theme_color_override("font_color", UITheme.MUTED)


func _get_my_name() -> String:
	var entered_name: String = player_name_edit.text.strip_edges()
	if entered_name.is_empty():
		return ""
	return entered_name


func _on_play_computer_pressed() -> void:
	_close_network()

	var my_display := _get_my_name()
	if my_display.is_empty():
		my_display = "You"

	var bot_pool := ["Ana", "Ben", "Cleo", "Dev", "Eli", "Fay", "Gus"]
	bot_pool.shuffle()

	var total_players := 6 if computer_players.selected == 1 else 4
	var table_players := {1: my_display}
	for i in range(total_players - 1):
		table_players[i + 2] = bot_pool[i]

	GameData.vs_computer = true
	GameData.players = table_players
	GameData.police_timer = clampf(float(timer_slider.value), 15.0, 25.0)

	print("Starting offline game vs computer: ", GameData.players)

	AudioDirector.play_sfx("start")
	var error: Error = get_tree().change_scene_to_file(GAME_SCENE)
	print("Scene change result: ", error)


func _on_name_submitted(_text: String) -> void:
	if not is_in_room:
		_on_create_room_button_pressed()


func _on_player_name_text_changed(new_text: String) -> void:
	my_name = new_text.strip_edges()

	if my_name.is_empty() or not is_in_room:
		return

	if is_host:
		var my_id := multiplayer.get_unique_id()
		if players.has(my_id):
			players[my_id] = my_name
			_send_lobby_to_all()
	else:
		_send_name_to_server(my_name)


func _on_peer_connected(id: int) -> void:
	print("Player connected! ID: ", id)

	if not multiplayer.is_server():
		return

	players[id] = "Player " + str(players.size() + 1)
	player_ready[id] = false
	print("Added player: ", players[id])

	_update_player_list()
	_send_lobby_to_all()


func _on_peer_disconnected(id: int) -> void:
	print("Player disconnected! ID: ", id)

	if not multiplayer.is_server():
		return

	if players.has(id):
		players.erase(id)
		player_ready.erase(id)

	_update_player_list()
	_send_lobby_to_all()


func _on_connected_to_server() -> void:
	print("SUCCESS: Connected to server! Sending username: ", my_name)

	status_label.text = "Connected. Waiting for the host..."
	status_label.add_theme_color_override("font_color", UITheme.SUCCESS)

	_send_name_to_server(my_name)


func _on_connection_failed() -> void:
	print("FAILED: Could not connect to server!")

	is_in_room = false
	is_host = false

	_show_main_menu()
	_set_error("No room available at that address.")


func _send_name_to_server(player_name: String) -> void:
	if multiplayer.multiplayer_peer == null:
		return

	if multiplayer.is_server():
		var my_id := multiplayer.get_unique_id()
		players[my_id] = player_name
		_send_lobby_to_all()
		return

	update_my_name.rpc_id(1, player_name)


@rpc("any_peer", "reliable")
func update_my_name(player_name: String) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()

	var clean_name: String = player_name.strip_edges()

	if clean_name.is_empty():
		clean_name = "Player " + str(players.size())

	players[sender_id] = clean_name

	print("Player ", sender_id, " username changed to: ", clean_name)

	_send_lobby_to_all()


func _send_lobby_to_all() -> void:
	if not multiplayer.is_server():
		return

	var player_data: Array = []

	for id in players:
		player_data.append({
			"id": id,
			"name": players[id],
			"ready": player_ready.get(id, false)
		})

	receive_lobby_data.rpc(player_data)


@rpc("authority", "call_local", "reliable")
func receive_lobby_data(player_data: Array) -> void:
	players.clear()
	player_ready.clear()

	for player in player_data:
		var id: int = int(player["id"])
		var player_name: String = str(player["name"])
		var is_ready: bool = bool(player.get("ready", false))

		players[id] = player_name
		player_ready[id] = is_ready

	_update_player_list()


func _update_player_list() -> void:
	if not is_instance_valid(player_list_label):
		return

	player_count_label.text = "%d / %d PLAYERS" % [players.size(), MAX_PLAYERS]

	var list_text := ""
	var player_number := 1

	for id in players:
		var player_name: String = str(players[id])
		var is_ready := bool(player_ready.get(id, false))
		var is_me := int(id) == multiplayer.get_unique_id()

		var suffix := ""
		if id == 1:
			suffix += "  \u265b"
		if is_me:
			suffix += "  (you)"

		var status := "\u2713 READY" if is_ready else "\u00b7 NOT READY"

		list_text += "%d.  %s%s\n      %s\n" % [
			player_number,
			player_name,
			suffix,
			status
		]

		player_number += 1

	if list_text.is_empty():
		list_text = "Waiting for players..."

	player_list_label.text = list_text

	var my_id := multiplayer.get_unique_id()
	ready_button.text = "CANCEL READY" if player_ready.get(my_id, false) else "READY UP"

	if is_host:
		NetServices.update_hosting_info(str(players.get(my_id, my_name)), players.size())

	if is_host:
		can_start_game = _all_players_ready()
		play_button.disabled = not can_start_game
		play_button.tooltip_text = "" if can_start_game else "Need %d players, all ready." % MIN_PLAYERS


func _on_ready_button_pressed() -> void:
	if not is_in_room:
		return

	var my_id := multiplayer.get_unique_id()

	if is_host:
		player_ready[my_id] = not bool(player_ready.get(my_id, false))
		_send_lobby_to_all()
	else:
		toggle_ready.rpc_id(1)


@rpc("any_peer", "reliable")
func toggle_ready() -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()

	if not player_ready.has(sender_id):
		player_ready[sender_id] = false

	player_ready[sender_id] = not bool(player_ready[sender_id])

	_send_lobby_to_all()


func _on_back_button_pressed() -> void:
	print(my_name, " left the room.")
	_close_network()
	_show_main_menu()
	status_label.text = "You left the room."
	status_label.add_theme_color_override("font_color", UITheme.MUTED)


@rpc("authority", "call_local", "reliable")
func room_closed() -> void:
	print("Room closed by host.")

	status_label.text = "Host closed the room."
	status_label.add_theme_color_override("font_color", UITheme.DANGER)

	if not is_host:
		is_in_room = false
		is_host = false


func _close_network() -> void:
	NetServices.stop_hosting()

	if multiplayer.multiplayer_peer != null:
		if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			var enet_peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
			enet_peer.close()

	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	players.clear()
	player_ready.clear()


func _on_server_disconnected() -> void:
	print("Host disconnected.")
	_close_network()
	is_in_room = false
	is_host = false
	_show_main_menu()
	_set_error("The host disconnected. Room closed.")


func _on_play_button_pressed() -> void:
	if not is_host:
		return

	if not _all_players_ready():
		_set_error("Everyone needs to be in the room and ready.")
		return

	print("All players ready. Starting game...")
	AudioDirector.play_sfx("start")

	start_game.rpc(players.duplicate(true), int(timer_slider.value))


@rpc("authority", "call_local", "reliable")
func start_game(roster: Dictionary, police_seconds: int = 20) -> void:
	GameData.players = roster.duplicate(true)
	GameData.police_timer = clampf(float(police_seconds), 15.0, 25.0)

	print("Saving players for game: ", GameData.players)
	print("Police timer: ", GameData.police_timer, "s")

	var error: Error = get_tree().change_scene_to_file(GAME_SCENE)
	print("Scene change result: ", error)


func _all_players_ready() -> bool:
	if players.size() < MIN_PLAYERS:
		return false

	for id in players:
		if not bool(player_ready.get(id, false)):
			return false

	return true


func _set_error(message: String) -> void:
	status_label.text = message
	status_label.add_theme_color_override("font_color", UITheme.DANGER)


func _on_timer_slider_value_changed(value: float) -> void:
	GameData.police_timer = value
	timer_value_label.text = "%ds" % int(round(value))


func _on_music_button_pressed() -> void:
	AudioDirector.toggle_music()


func _sync_music_button(enabled: bool) -> void:
	music_button.text = "🔊" if enabled else "🔇"
	music_button.tooltip_text = "Music on/off (M)"


func _wire_ui_sounds(root: Node) -> void:
	for child in root.find_children("*", "Button", true, false):
		if child is Button:
			child.pressed.connect(_play_click)


func _play_click() -> void:
	AudioDirector.play_sfx("click")


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return

	# Android back button: close popups, leave the room, then quit from menu.
	if is_instance_valid(help_overlay) and help_overlay.visible:
		_hide_help()
	elif is_in_room:
		_on_back_button_pressed()
	else:
		get_tree().quit()


# --------------------------------------------------------------- networking

func _on_find_rooms_pressed() -> void:
	discovered_rooms.clear()
	nearby_rooms.clear()
	nearby_rooms.visible = false
	find_rooms_button.disabled = true
	find_rooms_button.text = "SEARCHING..."

	status_label.text = "Searching this Wi-Fi for open rooms..."
	status_label.add_theme_color_override("font_color", UITheme.MUTED)

	NetServices.find_rooms()

	await get_tree().create_timer(1.8).timeout

	if not is_instance_valid(self):
		return

	find_rooms_button.disabled = false
	find_rooms_button.text = "FIND ROOMS"

	if discovered_rooms.is_empty():
		_set_error("No rooms found. Ask the host for their address.")
	else:
		status_label.text = "Found %d room(s). Pick one, then tap JOIN ROOM." % discovered_rooms.size()
		status_label.add_theme_color_override("font_color", UITheme.SUCCESS)


func _on_rooms_changed(rooms: Array) -> void:
	discovered_rooms = rooms.duplicate(true)

	nearby_rooms.clear()

	for room in discovered_rooms:
		var room_label := "%s  ·  %d/%d players  ·  %s" % [
			str(room.get("name", "Room")),
			int(room.get("players", 0)),
			MAX_PLAYERS,
			str(room.get("ip", ""))
		]
		nearby_rooms.add_item(room_label)

	nearby_rooms.visible = not discovered_rooms.is_empty()

	if not discovered_rooms.is_empty():
		nearby_rooms.select(0)
		ip_address.text = str(discovered_rooms[0].get("ip", ""))


func _on_nearby_room_selected(index: int) -> void:
	if index >= 0 and index < discovered_rooms.size():
		ip_address.text = str(discovered_rooms[index].get("ip", ""))


func _update_share_label() -> void:
	if not is_instance_valid(share_label):
		return

	var text := NetServices.describe_addresses()

	if NetServices.upnp_status == "Opening a door on your router...":
		text += "\nChecking if internet play is possible..."
	elif NetServices.upnp_active:
		text += "\nInternet play is ready — friends can join from anywhere."
	elif NetServices.upnp_status != "":
		text += "\nNo internet address. Use the same Wi-Fi, or Tailscale."

	share_label.text = text


func _on_upnp_finished(ok: bool, _public_ip: String) -> void:
	_update_share_label()

	if not is_in_room or not is_host:
		return

	if ok:
		status_label.text = "Internet play is ready. Friends can join from anywhere."
		status_label.add_theme_color_override("font_color", UITheme.SUCCESS)
	else:
		status_label.text = "Same Wi-Fi is ready. For internet or mobile data, use Tailscale."
		status_label.add_theme_color_override("font_color", UITheme.MUTED)


func _on_copy_address_pressed() -> void:
	var address := NetServices.address_to_share()

	if address.is_empty():
		_set_error("No address to copy yet.")
		return

	DisplayServer.clipboard_set(address)
	copy_address_button.text = "COPIED!"
	status_label.text = "Copied %s — send it to your friends." % address
	status_label.add_theme_color_override("font_color", UITheme.SUCCESS)

	await get_tree().create_timer(1.5).timeout

	if is_instance_valid(copy_address_button):
		copy_address_button.text = "COPY"


func _show_help() -> void:
	help_overlay.visible = true


func _hide_help() -> void:
	help_overlay.visible = false


func _build_help_text() -> String:
	return """[b]Same Wi-Fi (fastest)[/b]
1. One player taps [b]CREATE ROOM[/b].
2. The room shows an address such as [color=#9ae4bc]192.168.1.5:13579[/color].
3. Everyone else types that address, or taps [b]FIND ROOMS[/b] and picks the room.

[b]Different networks or mobile data[/b]
Phone carriers usually block direct hosting. Two free ways around it:

[color=#f2d78a]• Tailscale (easiest)[/color] — every player installs the free Tailscale app and signs in. The room then also shows a [color=#9ae4bc]100.x[/color] address; friends join with that. No port forwarding, works on mobile data.

[color=#f2d78a]• Home router[/color] — when the host is on Wi-Fi, the game asks the router to open the port automatically. If the room shows an [b]Internet[/b] address, friends can join from anywhere.

[b]Good to know[/b]
[color=#9ae4bc]•[/color] The host phone is the server — it must stay in the room.
[color=#9ae4bc]•[/color] 4 to 6 players, all on the same app version.
[color=#9ae4bc]•[/color] Only UDP port 13579 is used.
[color=#9ae4bc]•[/color] No account and no paid server are needed."""
