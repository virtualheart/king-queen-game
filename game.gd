extends Control
##
## King Queen — the table.
## Networking rules are unchanged: the host deals hidden papers, each player
## secretly receives one role, then the Police gets a single accusation.
## This script only adds presentation, feedback and a next-round loop.
##

const UITheme := preload("res://ui/ui_theme.gd")
const PaperCard := preload("res://ui/paper_card.gd")

const MIN_PLAYERS := 4
const MAX_PLAYERS := 6
const MATCH_TARGET := 500
const LOBBY_SCENE := "res://lobby.tscn"

const REACTIONS := ["😕", "🔍", "😱", "😂", "🤫", "👀", "🕵️"]
const REACTION_HINTS := {
	"😕": "Confused",
	"🔍": "Suspicious...",
	"😱": "Shocked!",
	"😂": "Laughing",
	"🤫": "Shhh! Secret",
	"👀": "Watching you",
	"🕵️": "On the case",
}

var round_number := 1
var my_role := ""
var my_id := 0

var player_names: Dictionary = {}
var players: Dictionary = {}
var hidden_roles: Dictionary = {}
var player_papers: Dictionary = {}

var selected_paper := -1
var available_papers: Array[int] = []

var police_target_id := -1
var police_phase := false
var player_scores: Dictionary = {}
var round_gain: Dictionary = {}
var last_thief_id := -1
var match_over := false
var match_winner_id := -1

@onready var round_label: Label = %RoundLabel
@onready var score_label: Label = %ScoreLabel
@onready var role_label: Label = %RoleLabel
@onready var role_value_label: Label = %RoleValueLabel
@onready var role_hint: Label = %RoleHint
@onready var role_emoji: Label = %RoleEmoji
@onready var players_label: RichTextLabel = %PlayersLabel
@onready var player_count_label: Label = %PlayerCountLabel
@onready var status_label: Label = %StatusLabel
@onready var hint_label: Label = %HintLabel
@onready var paper_container: Control = %PaperContainer
@onready var result_overlay: Control = %ResultOverlay
@onready var result_icon: Label = %ResultIcon
@onready var result_title: Label = %ResultTitle
@onready var result_body: RichTextLabel = %ResultBody
@onready var standings_label: RichTextLabel = %Standings
@onready var match_banner: Label = %MatchBanner
@onready var continue_button: Button = %ContinueButton
@onready var waiting_label: Label = %WaitingLabel
@onready var reaction_bar: HBoxContainer = %ReactionBar
@onready var reaction_toast: PanelContainer = %ReactionToast
@onready var reaction_emoji: Label = %ReactionEmoji
@onready var reaction_name: Label = %ReactionName
@onready var police_timer_row: VBoxContainer = %PoliceTimer
@onready var timer_value_label: Label = %TimerValue
@onready var timer_bar: ProgressBar = %TimerBar
@onready var music_button: Button = %MusicButton
@onready var home_button: Button = %HomeButton
@onready var drop_bar: HBoxContainer = %DropBar
@onready var shuffle_button: Button = %ShuffleButton
@onready var drop_button: Button = %DropButton

var _reaction_tween: Tween
var _police_time_total := 20.0
var _police_time_left := 0.0
var _timer_active := false
var _last_timer_second := -1
var _police_timeout_token := 0
var _police_done := false

var _bot_pick_token := 0
var _bot_police_token := 0

var drop_phase := false
var drop_dealer := 0
var dropped_count := 0
var paper_count_total := 0
var _drop_token := 0
var _drop_shuffled := false
var _drop_busy := false
var _server_dropping := false

## True while the local pick animation is still running.
var _reveal_playing := false


func _ready() -> void:
	theme = UITheme.build()

	my_id = multiplayer.get_unique_id()

	print("================================")
	print("GAME STARTED — peer ", my_id, " / server: ", multiplayer.is_server())
	print("================================")

	result_overlay.visible = false
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	music_button.pressed.connect(_on_music_button_pressed)
	home_button.pressed.connect(_leave_game)
	shuffle_button.pressed.connect(_on_shuffle_pressed)
	drop_button.pressed.connect(_on_drop_pressed)
	drop_bar.visible = false
	AudioDirector.music_state_changed.connect(_sync_music_button)
	_sync_music_button(AudioDirector.music_enabled)
	_wire_ui_sounds(self)
	paper_container.resized.connect(_on_paper_area_resized)
	_stop_timer_ui()

	round_label.text = str(round_number)
	score_label.text = "0"
	role_label.text = "YOUR SECRET ROLE"
	role_value_label.text = "?"
	role_value_label.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	role_hint.text = "Choose a paper from the table to reveal the role it hides."
	role_emoji.text = "🎭"
	status_label.text = "Dealing the papers..."

	AudioDirector.play_music("game")
	_build_reaction_bar()
	_setup_game()


func _process(delta: float) -> void:
	if not _timer_active:
		return

	_police_time_left = maxf(0.0, _police_time_left - delta)
	_update_timer_ui()

	var seconds := int(ceil(_police_time_left))
	if seconds != _last_timer_second:
		_last_timer_second = seconds
		if seconds > 0 and seconds <= 5:
			AudioDirector.play_sfx("tick")

	if _police_time_left <= 0.0:
		_timer_active = false


func _setup_game() -> void:
	if GameData.vs_computer and not multiplayer.is_server():
		# Offline games always run "as the server".
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		my_id = multiplayer.get_unique_id()

	players.clear()
	players[my_id] = true

	if GameData.vs_computer:
		for id in GameData.players:
			players[int(id)] = true
	else:
		for id in multiplayer.get_peers():
			players[id] = true

	if multiplayer.is_server():
		player_names.clear()
		for id in GameData.players:
			player_names[int(id)] = str(GameData.players[id])

		for id in players:
			if not player_names.has(id):
				player_names[id] = "Player %d" % int(id)

		receive_player_names.rpc(player_names)
	else:
		if not GameData.players.is_empty():
			player_names.clear()
			for id in GameData.players:
				player_names[int(id)] = str(GameData.players[id])

		if player_names.is_empty():
			request_player_names.rpc_id(1)

		status_label.text = "Waiting for the host to deal..."

	_render_players()
	_update_score()

	if players.size() < MIN_PLAYERS:
		status_label.text = "Not enough players at the table."
		hint_label.text = "This game needs %d–%d players." % [MIN_PLAYERS, MAX_PLAYERS]
		return

	if players.size() > MAX_PLAYERS:
		status_label.text = "Too many players at the table."
		return

	if multiplayer.is_server():
		_create_papers()


@rpc("authority", "call_local", "reliable")
func receive_player_names(names: Dictionary) -> void:
	# Duplicate first: with call_local the same Dictionary instance can be passed
	# back to the host, and clearing player_names would also clear the argument.
	var incoming := names.duplicate(true)
	player_names.clear()
	for id in incoming:
		player_names[int(id)] = str(incoming[id])
	_render_players()


@rpc("any_peer", "reliable")
func request_player_names() -> void:
	if not multiplayer.is_server():
		return

	if player_names.is_empty():
		for id in GameData.players:
			player_names[int(id)] = str(GameData.players[id])

	var sender := multiplayer.get_remote_sender_id()
	give_player_names.rpc_id(sender, player_names)


@rpc("authority", "reliable")
func give_player_names(names: Dictionary) -> void:
	if names.is_empty():
		return

	var incoming := names.duplicate(true)
	player_names.clear()
	for id in incoming:
		player_names[int(id)] = str(incoming[id])
	_render_players()


# ============================================================
# DEALING
# ============================================================

func _create_papers() -> void:
	available_papers.clear()
	hidden_roles.clear()
	player_papers.clear()
	round_gain.clear()

	selected_paper = -1
	my_role = ""
	police_phase = false
	police_target_id = -1
	last_thief_id = -1
	_police_done = false
	_bot_pick_token += 1
	_bot_police_token += 1

	var roles: Array[String] = ["King", "Queen", "Police", "Thief"]

	if players.size() >= 5:
		roles.append("Bishop")

	if players.size() >= 6:
		roles.append("Milkman")

	roles.shuffle()

	for i in range(roles.size()):
		available_papers.append(i)
		hidden_roles[i] = roles[i]

	print("Dealt ", roles.size(), " hidden papers for round ", round_number)

	_server_begin_drop_deal()


@rpc("authority", "call_local", "reliable")
func show_papers(paper_count: int) -> void:
	available_papers.clear()

	for i in range(paper_count):
		available_papers.append(i)

	_create_paper_buttons(paper_count)


# ============================================================
# DEALER ROUND (one player shuffles and drops every paper)
# ============================================================

func _server_begin_drop_deal() -> void:
	var ids: Array = players.keys()
	if ids.is_empty():
		ids = GameData.players.keys()
	ids.sort()

	var count := ids.size()
	var dealer := 0
	if count > 0:
		# The dealer rotates every round: player 1 deals round 1, player 2
		# deals round 2, and so on.
		dealer = int(ids[(round_number - 1) % count])

	start_paper_drop.rpc(available_papers.size(), dealer)


@rpc("authority", "call_local", "reliable")
func start_paper_drop(count: int, dealer: int) -> void:
	_clear_paper_container()
	available_papers.clear()

	drop_phase = true
	drop_dealer = dealer
	_drop_shuffled = false
	_drop_busy = false
	_server_dropping = false
	dropped_count = 0
	paper_count_total = count
	_drop_token += 1

	selected_paper = -1
	my_role = ""
	police_phase = false

	role_value_label.text = "?"
	role_value_label.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	role_hint.text = "One player deals all the papers for this round."
	role_emoji.text = "🎭"
	role_label.text = "YOUR SECRET ROLE"

	_begin_dealer_ui()

	if multiplayer.is_server():
		_arm_dealer_idle(_drop_token)

	if drop_dealer != my_id and GameData.vs_computer:
		_bot_dealer(drop_dealer, _drop_token)


## Shows the dealer controls only to the player who deals this round.
func _begin_dealer_ui() -> void:
	var is_dealer := drop_dealer == my_id

	drop_bar.visible = is_dealer
	shuffle_button.disabled = _drop_shuffled
	drop_button.disabled = not _drop_shuffled
	drop_button.text = "🃏  DROP ALL PAPERS  (%d)" % paper_count_total

	if not is_dealer:
		status_label.text = "%s is dealing this round." % _name_of(drop_dealer)
		hint_label.text = "All papers are thrown at once — be quick to pick yours."
		return

	if _drop_shuffled:
		status_label.text = "You deal this round — %d of %d papers dropped." % [dropped_count, paper_count_total]
		hint_label.text = "Tap DROP to throw all the papers onto the table."
	else:
		status_label.text = "You deal this round — shuffle the papers first."
		hint_label.text = "Tap SHUFFLE, then DROP to throw every paper at once (auto after 10s)."


## The dealer is a bot: shuffle visibly, then drop every paper in turn.
func _bot_dealer(dealer_id: int, token: int) -> void:
	await get_tree().create_timer(randf_range(0.8, 1.3)).timeout
	if not is_inside_tree() or token != _drop_token or not drop_phase:
		return

	shuffle_papers.rpc(dealer_id)

	await get_tree().create_timer(randf_range(0.9, 1.3)).timeout
	if not is_inside_tree() or token != _drop_token or not drop_phase:
		return

	if not multiplayer.is_server():
		return

	_server_drop_all(dealer_id)


func _on_shuffle_pressed() -> void:
	if not drop_phase or _drop_shuffled or drop_dealer != my_id:
		return

	_drop_shuffled = true
	shuffle_button.disabled = true
	drop_button.disabled = false

	if multiplayer.is_server():
		shuffle_papers.rpc(my_id)
	else:
		request_shuffle.rpc_id(1, my_id)


func _on_drop_pressed() -> void:
	if not drop_phase or not _drop_shuffled or _drop_busy:
		return
	if drop_dealer != my_id or dropped_count >= paper_count_total:
		return

	_drop_busy = true
	shuffle_button.disabled = true
	drop_button.disabled = true

	if multiplayer.is_server():
		_server_drop_all(my_id)
	else:
		request_drop.rpc_id(1, my_id)


@rpc("any_peer", "reliable")
func request_shuffle(player_id: int) -> void:
	if not multiplayer.is_server() or not drop_phase:
		return
	if player_id != drop_dealer or multiplayer.get_remote_sender_id() != player_id:
		return
	shuffle_papers.rpc(player_id)


@rpc("any_peer", "reliable")
func request_drop(player_id: int) -> void:
	if not multiplayer.is_server() or not drop_phase:
		return
	if player_id != drop_dealer or multiplayer.get_remote_sender_id() != player_id:
		return
	_server_drop_all(player_id)


@rpc("authority", "call_local", "reliable")
func shuffle_papers(player_id: int) -> void:
	_drop_shuffled = true
	status_label.text = "%s shuffles the papers..." % _name_of(player_id)
	AudioDirector.play_sfx("deal")
	_play_shuffle_stack()

	if player_id == my_id:
		shuffle_button.disabled = true
		drop_button.disabled = false
		hint_label.text = "Tap DROP to throw all the papers onto the table at once."


## A small stack of cards wiggles in the middle of the table while shuffling.
func _play_shuffle_stack() -> void:
	var area := paper_container.size
	if area.x < 80.0 or area.y < 80.0:
		return

	var center := area * 0.5
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.937, 0.906, 0.824)
	style.set_corner_radius_all(6)
	style.set_border_width_all(2)
	style.border_color = Color(0.788, 0.725, 0.561)

	for i in range(3):
		var rect := Panel.new()
		rect.add_theme_stylebox_override("panel", style)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.custom_minimum_size = Vector2(64, 84)
		rect.size = Vector2(64, 84)
		rect.pivot_offset = Vector2(32, 42)
		rect.position = center - Vector2(32, 42) + Vector2(0.0, float(i) * 5.0)
		rect.rotation = deg_to_rad(-9.0 + float(i) * 9.0)
		rect.z_index = 80
		paper_container.add_child(rect)

		var tween: Tween = rect.create_tween()
		tween.tween_interval(0.04 * float(i))
		tween.tween_property(rect, "rotation", deg_to_rad(13.0), 0.07)
		tween.tween_property(rect, "rotation", deg_to_rad(-11.0), 0.09)
		tween.tween_property(rect, "rotation", deg_to_rad(0.0), 0.09)
		tween.tween_interval(0.05)
		tween.tween_property(rect, "modulate:a", 0.0, 0.14)
		tween.tween_callback(rect.queue_free)


## The dealer pressed DROP: throw every paper onto the table at once.
func _server_drop_all(player_id: int) -> void:
	if not multiplayer.is_server() or not drop_phase:
		return
	if _server_dropping or player_id != drop_dealer:
		return
	if dropped_count >= paper_count_total:
		return

	_server_dropping = true

	papers_dropped.rpc(paper_count_total, player_id)

	# Let the papers land, then open the table for picking.
	await get_tree().create_timer(0.5).timeout
	if not is_inside_tree():
		_server_dropping = false
		return

	_server_dropping = false
	_drop_busy = false

	if drop_phase and dropped_count >= paper_count_total:
		finish_drop_deal.rpc()


@rpc("authority", "call_local", "reliable")
func papers_dropped(count: int, player_id: int) -> void:
	_clear_paper_container()

	for i in range(count):
		_spawn_dropped_card(i)

	dropped_count = count
	status_label.text = "%s throws all %d papers onto the table!" % [_name_of(player_id), count]
	AudioDirector.play_sfx("deal")


## Safety net: if the dealer does nothing, the table deals itself.
func _arm_dealer_idle(token: int) -> void:
	await get_tree().create_timer(10.0).timeout

	if not is_inside_tree() or token != _drop_token or not drop_phase:
		return
	if not multiplayer.is_server():
		return

	if not _drop_shuffled:
		status_label.text = "%s was idle — dealing automatically..." % _name_of(drop_dealer)
		shuffle_papers.rpc(drop_dealer)
		await get_tree().create_timer(0.7).timeout

		if not is_inside_tree() or token != _drop_token or not drop_phase:
			return

	_server_drop_all(drop_dealer)


@rpc("authority", "call_local", "reliable")
func finish_drop_deal() -> void:
	drop_phase = false
	drop_bar.visible = false
	_drop_token += 1
	_drop_shuffled = false
	_drop_busy = false
	_server_dropping = false

	available_papers.clear()
	for i in range(paper_count_total):
		available_papers.append(i)

	_refresh_cards()

	status_label.text = "Round %d — choose a hidden paper." % round_number
	hint_label.text = "Every paper hides a different role. First pick wins."

	if GameData.vs_computer and multiplayer.is_server():
		_schedule_bot_picks()


## Puts one paper on the table, thrown in from the central pile.
func _spawn_dropped_card(paper_id: int) -> void:
	var card := PaperCard.new()
	card.card_index = paper_id
	card.pressed.connect(_on_paper_button_pressed.bind(paper_id))
	card.set_open()
	card.disabled = true
	paper_container.add_child(card)
	_place_dropped_card(card)


func _place_dropped_card(card: Button) -> void:
	var area := paper_container.size
	if area.x < 80.0 or area.y < 80.0:
		area = Vector2(842.0, 367.0)

	var total := maxi(paper_count_total, 1)
	var card_size := _card_size_for(total)
	card.custom_minimum_size = card_size
	card.size = card_size
	card.pivot_offset = card_size * 0.5

	var rotation_rad := deg_to_rad(randf_range(-90.0, 90.0))
	var half := _rotated_half_extents(card_size, rotation_rad)
	var margin := 6.0

	var boxes: Array[Rect2] = []
	for other in _card_nodes():
		if other == card or not other.visible:
			continue
		var other_rot := deg_to_rad(float(other.get_meta("rot", rad_to_deg(other.rotation))))
		var other_half := _rotated_half_extents(other.size, other_rot)
		var other_home: Vector2 = other.get_meta("home", other.position)
		boxes.append(Rect2(other_home + other.size * 0.5 - other_half, other_half * 2.0))

	var best_center := area * 0.5
	var best_gap := -9999.0
	for attempt in range(120):
		var center := Vector2(
			randf_range(half.x + margin, maxf(half.x + margin, area.x - half.x - margin)),
			randf_range(half.y + margin, maxf(half.y + margin, area.y - half.y - margin))
		)
		var gap := 9999.0
		for box in boxes:
			var dx := absf(center.x - box.get_center().x) - (half.x + box.size.x * 0.5)
			var dy := absf(center.y - box.get_center().y) - (half.y + box.size.y * 0.5)
			gap = minf(gap, maxf(dx, dy))
		if gap > best_gap:
			best_gap = gap
			best_center = center
		if gap > 8.0:
			break

	var free := area - Vector2(margin, margin) * 2.0
	card.set_meta("rel", (best_center - Vector2(margin, margin)) / free)
	card.set_meta("rot", rad_to_deg(rotation_rad))
	var layer := 10 + int(card.card_index)
	card.set_meta("layer", layer)
	card.z_index = layer
	card.set_meta("home", best_center - card_size * 0.5)

	var target := best_center - card_size * 0.5
	card.position = area * 0.5 - card_size * 0.5 + Vector2(randf_range(-40.0, 40.0), randf_range(-30.0, 30.0))
	card.rotation = deg_to_rad(randf_range(-70.0, 70.0))
	card.scale = Vector2(0.55, 0.55)
	card.modulate.a = 0.35

	var tween: Tween = card.create_tween()
	card.set_meta("move_tween", tween)
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "position", target, 0.42)
	tween.parallel().tween_property(card, "rotation", rotation_rad, 0.42)
	tween.parallel().tween_property(card, "scale", Vector2.ONE, 0.42)
	tween.parallel().tween_property(card, "modulate:a", 1.0, 0.16)


func _create_paper_buttons(paper_count: int) -> void:
	_clear_paper_container()

	role_value_label.text = "?"
	role_value_label.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	role_hint.text = "Choose a paper from the table to reveal the role it hides."
	role_emoji.text = "🎭"
	role_label.text = "YOUR SECRET ROLE"

	status_label.text = "Round %d — choose a hidden paper." % round_number
	hint_label.text = "Every paper hides a different role. First pick wins."

	for i in range(paper_count):
		var card := PaperCard.new()
		card.card_index = i
		card.pressed.connect(_on_paper_button_pressed.bind(i))
		card.set_open()
		paper_container.add_child(card)

	# Shuffle and throw the papers onto the table.
	_deal_cards()


func _card_nodes() -> Array:
	var cards: Array = []
	for child in paper_container.get_children():
		if child is Button and "card_index" in child:
			cards.append(child)
	return cards


func _find_card(paper_id: int) -> Button:
	for card in _card_nodes():
		if int(card.card_index) == paper_id:
			return card
	return null


## Waits for the table layout to settle, then animates the deal.
func _deal_cards() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.05).timeout
	if not is_inside_tree():
		return
	_scatter_cards(true)


func _card_size_for(card_count: int) -> Vector2:
	var area := paper_container.size
	if area.x < 80.0 or area.y < 80.0:
		area = Vector2(842.0, 367.0)

	var cols := 4.0 if card_count <= 4 else 3.0
	var rows := 1.0 if card_count <= 4 else 2.0
	var cell := Vector2(area.x / cols, area.y / rows)
	var width := clampf(minf(cell.x * 0.78, cell.y * 0.92 / 1.32), 92.0, 154.0)
	return Vector2(width, width * 1.32)


## Half-size of the card's bounding box once it is rotated.
func _rotated_half_extents(card_size: Vector2, rotation_rad: float) -> Vector2:
	var c := absf(cos(rotation_rad))
	var s := absf(sin(rotation_rad))
	return Vector2(
		c * card_size.x * 0.5 + s * card_size.y * 0.5,
		s * card_size.x * 0.5 + c * card_size.y * 0.5
	)


## Throws the papers onto the table at fully random spots and angles.
func _scatter_cards(animate: bool) -> void:
	var cards := _card_nodes()
	if cards.is_empty():
		return

	var area := paper_container.size
	if area.x < 80.0 or area.y < 80.0:
		return

	var card_size := _card_size_for(cards.size())
	var margin := 6.0

	# Pick the spots and angles once per deal, then keep them stable.
	if not cards[0].has_meta("rel"):
		var boxes: Array[Rect2] = []

		for card in cards:
			var rot := deg_to_rad(randf_range(-90.0, 90.0))
			var half := _rotated_half_extents(card_size, rot)
			var best_center := area * 0.5
			var best_gap := -9999.0

			for attempt in range(120):
				var center := Vector2(
					randf_range(half.x + margin, maxf(half.x + margin, area.x - half.x - margin)),
					randf_range(half.y + margin, maxf(half.y + margin, area.y - half.y - margin))
				)
				var gap := 9999.0
				for box in boxes:
					var dx := absf(center.x - box.get_center().x) - (half.x + box.size.x * 0.5)
					var dy := absf(center.y - box.get_center().y) - (half.y + box.size.y * 0.5)
					gap = minf(gap, maxf(dx, dy))
				if gap > best_gap:
					best_gap = gap
					best_center = center
				if gap > 8.0:
					break

			boxes.append(Rect2(best_center - half, half * 2.0))
			card.set_meta("rot", rad_to_deg(rot))
			card.set_meta("rel", (best_center - Vector2(margin, margin)) / (area - Vector2(margin, margin) * 2.0))

	var delay := 0.0
	var layer := 1

	for card in cards:
		# Never move a paper the player already picked up.
		if card.chosen:
			continue

		var target_rotation := deg_to_rad(float(card.get_meta("rot", 0.0)))
		var half := _rotated_half_extents(card_size, target_rotation)
		var rel: Vector2 = card.get_meta("rel", Vector2(0.5, 0.5))
		var center := Vector2(margin, margin) + rel * (area - Vector2(margin, margin) * 2.0)
		center.x = clampf(center.x, half.x + margin, maxf(half.x + margin, area.x - half.x - margin))
		center.y = clampf(center.y, half.y + margin, maxf(half.y + margin, area.y - half.y - margin))
		var target := center - card_size * 0.5

		card.custom_minimum_size = card_size
		card.size = card_size
		card.pivot_offset = card_size * 0.5
		card.set_meta("layer", layer)
		card.z_index = layer
		layer += 1

		var old_tween: Variant = card.get_meta("move_tween", null)
		if old_tween is Tween and old_tween.is_valid():
			old_tween.kill()

		if animate:
			card.set_flipping(false)
			card.modulate.a = 0.0
			card.scale = Vector2(0.72, 0.72)
			card.position = area * 0.5 - card_size * 0.5 + Vector2(randf_range(-36.0, 36.0), randf_range(-26.0, 26.0))
			card.rotation = deg_to_rad(randf_range(-90.0, 90.0))

			var tween: Tween = card.create_tween()
			card.set_meta("move_tween", tween)
			tween.tween_interval(delay)
			tween.set_trans(Tween.TRANS_BACK)
			tween.set_ease(Tween.EASE_OUT)
			tween.tween_property(card, "position", target, 0.46)
			tween.parallel().tween_property(card, "rotation", target_rotation, 0.46)
			tween.parallel().tween_property(card, "scale", Vector2.ONE, 0.46)
			tween.parallel().tween_property(card, "modulate:a", 1.0, 0.2)
			delay += 0.06
		else:
			card.position = target
			card.rotation = target_rotation
			card.scale = Vector2.ONE
			card.modulate.a = 1.0

	if animate:
		AudioDirector.play_sfx("deal")


func _on_paper_area_resized() -> void:
	if police_phase:
		_layout_police_buttons()

	if _card_nodes().is_empty():
		return
	_scatter_cards(false)


## A real card turn: the paper flips over, then shows the secret role.
## A picked paper is lifted off the table like a hand pulling it up, then it
## turns over and shows the secret role.
func _reveal_selected_card(role: String) -> void:
	var card := _find_card(selected_paper)
	if card == null:
		_reveal_playing = false
		return

	_reveal_playing = true

	card.disabled = true
	card.set_meta("layer", 60)
	card.z_index = 60

	var area := paper_container.size
	var card_size := card.size
	var center := Vector2(area.x * 0.5, area.y * 0.4)
	center.x = clampf(center.x, card_size.x * 0.5 + 10.0, maxf(card_size.x * 0.5 + 10.0, area.x - card_size.x * 0.5 - 10.0))
	center.y = maxf(card_size.y * 0.5 + 10.0, center.y)

	var lift_scale := 1.12
	var lifted_position := center - card_size * 0.5

	# 1. Lift the paper up towards the player.
	var lift := card.create_tween()
	card.set_meta("move_tween", lift)
	lift.set_trans(Tween.TRANS_BACK)
	lift.set_ease(Tween.EASE_OUT)
	lift.tween_property(card, "position", lifted_position, 0.2)
	lift.parallel().tween_property(card, "rotation", 0.0, 0.2)
	lift.parallel().tween_property(card, "scale", Vector2(lift_scale, lift_scale), 0.2)
	await lift.finished

	if not is_instance_valid(card):
		_reveal_playing = false
		return

	# 2. Turn it over in the hand.
	card.set_flipping(true)
	var flip := card.create_tween()
	card.set_meta("move_tween", flip)
	flip.set_trans(Tween.TRANS_QUAD)
	flip.set_ease(Tween.EASE_IN)
	flip.tween_property(card, "scale:x", 0.02, 0.16)
	await flip.finished

	if not is_instance_valid(card):
		_reveal_playing = false
		return

	# 3. Open it face-up, held slightly closer to the player.
	card.set_chosen(true, role, Vector2(lift_scale, lift_scale))
	_reveal_playing = false


func _clear_paper_container() -> void:
	for child in paper_container.get_children():
		paper_container.remove_child(child)
		child.queue_free()


func _refresh_cards() -> void:
	for child in paper_container.get_children():
		if not child is Button:
			continue
		if not "card_index" in child:
			continue

		var card_id: int = int(child.card_index)

		if card_id == selected_paper:
			# The chosen paper stays face-down until the role flip animation.
			child.disabled = true
			child.visible = true
		elif available_papers.has(card_id):
			child.set_open()
			child.visible = true
		else:
			child.set_taken(true)
			_hide_taken_card(child)


## A picked paper is removed from the table instead of staying face-up.
func _hide_taken_card(card: Control) -> void:
	if not card.visible:
		return
	card.disabled = true
	var tween := card.create_tween()
	tween.tween_property(card, "modulate:a", 0.0, 0.16)
	tween.tween_callback(func(): card.visible = false)


# ============================================================
# PAPER SELECTION
# ============================================================

func _on_paper_button_pressed(paper_id: int) -> void:
	if drop_phase:
		return
	select_paper(paper_id)


func select_paper(paper_id: int) -> void:
	if drop_phase:
		return
	if selected_paper != -1:
		return

	if not available_papers.has(paper_id):
		status_label.text = "That paper was just taken. Pick another one."
		return

	selected_paper = paper_id
	_refresh_cards()
	AudioDirector.play_sfx("deal")

	status_label.text = "Paper chosen. Waiting for the rest of the table..."
	hint_label.text = "Keep your role to yourself."

	if multiplayer.is_server():
		_server_select_paper(my_id, paper_id)
	else:
		request_paper_selection.rpc_id(1, paper_id)


@rpc("any_peer", "reliable")
func request_paper_selection(paper_id: int) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	_server_select_paper(sender_id, paper_id)


func _server_select_paper(player_id: int, paper_id: int) -> void:
	if not available_papers.has(paper_id):
		print("Paper ", paper_id, " is already taken.")
		paper_selection_failed.rpc_id(player_id)
		return

	available_papers.erase(paper_id)
	player_papers[player_id] = paper_id

	print("Player ", player_id, " selected paper ", paper_id)

	paper_taken.rpc(paper_id)

	var role: String = _get_role_for_paper(paper_id)

	if player_id == 1:
		_apply_role(role)
	elif GameData.vs_computer:
		# Bots have no network peer; their role stays in hidden_roles/player_papers.
		print("Bot ", player_id, " drew role ", role)
	else:
		give_secret_role.rpc_id(player_id, role)

	if available_papers.is_empty():
		print("All papers selected.")
		all_papers_selected.rpc()


@rpc("authority", "call_local", "reliable")
func paper_taken(paper_id: int) -> void:
	if available_papers.has(paper_id):
		available_papers.erase(paper_id)

	_refresh_cards()


@rpc("authority", "reliable")
func paper_selection_failed() -> void:
	selected_paper = -1
	_refresh_cards()
	status_label.text = "That paper is no longer available. Pick another one."


# ============================================================
# SECRET ROLES
# ============================================================

@rpc("authority", "reliable")
func give_secret_role(role: String) -> void:
	_apply_role(role)


func _receive_my_role(role: String) -> void:
	_apply_role(role)


func _apply_role(role: String) -> void:
	my_role = role

	print("================================")
	print("MY SECRET ROLE: ", my_role)
	print("================================")

	role_label.text = "YOUR SECRET ROLE"
	role_value_label.text = role
	role_value_label.add_theme_color_override("font_color", UITheme.role_color(role))
	role_hint.text = UITheme.role_description(role)
	role_emoji.text = UITheme.role_emoji(role)
	status_label.text = "Role received — keep it secret."
	hint_label.text = "The Police will get one accusation once every paper is taken."
	AudioDirector.play_sfx("reveal")
	_reveal_selected_card(role)

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	role_value_label.scale = Vector2(0.8, 0.8)
	role_value_label.pivot_offset = role_value_label.size * 0.5
	tween.tween_property(role_value_label, "scale", Vector2.ONE, 0.35)


func _get_role_for_player(player_id: int) -> String:
	if not multiplayer.is_server():
		return "Unknown"

	if not player_papers.has(player_id):
		return "Unknown"

	return _get_role_for_paper(int(player_papers[player_id]))


func _get_role_for_paper(paper_id: int) -> String:
	if not multiplayer.is_server():
		return "Unknown"

	if hidden_roles.has(paper_id):
		return str(hidden_roles[paper_id])

	return "Unknown"


func _find_thief_id() -> int:
	if not multiplayer.is_server():
		return -1

	for player_id in player_papers:
		if _get_role_for_paper(int(player_papers[player_id])) == "Thief":
			return int(player_id)

	return -1


# ============================================================
# POLICE PHASE
# ============================================================

## Waits for the local lift/flip animation so the last paper is never cut off.
func _wait_for_reveal() -> void:
	var guard := 0
	while _reveal_playing and guard < 80:
		await get_tree().create_timer(0.05).timeout
		guard += 1
	_reveal_playing = false


@rpc("authority", "call_local", "reliable")
func all_papers_selected() -> void:
	# The last paper was just picked: let it finish opening before the table
	# is replaced by the Police buttons.
	await _wait_for_reveal()

	# Hold the open paper on screen for a moment so the role can be read.
	if _timer_active == false:
		await get_tree().create_timer(0.9).timeout

	role_value_label.text = my_role if my_role != "" else "?"

	if multiplayer.is_server():
		start_police_timer.rpc(GameData.police_timer)

	if my_role == "Police":
		_start_police_phase()
	else:
		status_label.text = "The Police is scanning the table..."
		hint_label.text = "One accusation decides this round."
		role_hint.text = UITheme.role_description(my_role)

		if GameData.vs_computer and _find_police_id() != my_id:
			_schedule_bot_police()


# ============================================================
# FIND-THE-THIEF TIMER
# ============================================================

@rpc("authority", "call_local", "reliable")
func start_police_timer(seconds: float) -> void:
	_police_time_total = clampf(seconds, 5.0, 60.0)
	_police_time_left = _police_time_total
	_last_timer_second = -1
	_timer_active = true
	police_timer_row.visible = true
	timer_bar.max_value = _police_time_total
	timer_bar.value = _police_time_left
	timer_value_label.text = "%ds" % int(ceil(_police_time_left))
	timer_value_label.modulate = Color.WHITE
	timer_bar.self_modulate = Color.WHITE

	AudioDirector.play_music("tension")

	if multiplayer.is_server():
		_police_timeout_token += 1
		_arm_police_timeout(_police_timeout_token, _police_time_total)


func _update_timer_ui() -> void:
	var seconds := int(ceil(_police_time_left))
	timer_value_label.text = "%ds" % seconds
	timer_bar.value = _police_time_left

	var ratio := _police_time_left / maxf(_police_time_total, 0.001)

	if ratio <= 0.3:
		var pulse := 0.65 + 0.35 * absf(sin(Time.get_ticks_msec() * 0.008))
		timer_value_label.modulate = Color(1.0, 0.55 + 0.25 * pulse, 0.5)
		timer_bar.self_modulate = Color(1.0, 0.45, 0.4)
	else:
		timer_value_label.modulate = Color.WHITE
		timer_bar.self_modulate = Color.WHITE


func _stop_timer_ui() -> void:
	_timer_active = false

	if is_instance_valid(police_timer_row):
		police_timer_row.visible = false

	if is_instance_valid(timer_bar):
		timer_bar.value = 0.0


func _arm_police_timeout(token: int, seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

	if not is_inside_tree():
		return
	if token != _police_timeout_token:
		return

	_timer_active = false
	_police_timeout_token += 1

	var thief_id := _find_thief_id()
	var police_id := _find_police_id()
	police_timeout.rpc(police_id, thief_id)


func _find_police_id() -> int:
	if not multiplayer.is_server():
		return -1

	for player_id in player_papers:
		if _get_role_for_player(int(player_id)) == "Police":
			return int(player_id)

	return -1


@rpc("authority", "call_local", "reliable")
func police_timeout(police_id: int, thief_id: int) -> void:
	_stop_timer_ui()
	_police_done = true
	_bot_police_token += 1

	if thief_id >= 0:
		_add_score(thief_id, 100)

	last_thief_id = thief_id
	_update_score()
	_render_players()
	_show_timeout_result(police_id, thief_id)


func _show_timeout_result(police_id: int, thief_id: int) -> void:
	var police_name := _name_of(police_id)
	var thief_name := _name_of(thief_id)

	result_icon.text = "⏳"
	result_icon.add_theme_color_override("font_color", UITheme.DANGER)
	result_title.text = "TIME'S UP!"
	result_title.add_theme_color_override("font_color", UITheme.DANGER)
	result_body.text = "[center]Police [b]%s[/b] ran out of time.\nThe Thief was [b]%s[/b].\n[b]+100[/b] points to [b]%s[/b].[/center]" % [
		police_name,
		thief_name,
		thief_name
	]
	status_label.text = "The Thief escaped while the Police hesitated."

	_update_standings()
	_check_match_end()
	AudioDirector.play_sfx("lose")
	AudioDirector.play_music("game")
	_present_result_overlay()


func _present_result_overlay() -> void:
	result_overlay.visible = true
	result_overlay.modulate.a = 0.0

	var host := multiplayer.is_server()
	continue_button.visible = host
	continue_button.text = "PLAY AGAIN" if match_over else "NEXT ROUND"
	waiting_label.visible = not host

	var tween := create_tween()
	tween.tween_property(result_overlay, "modulate:a", 1.0, 0.22)

	var icon_tween := create_tween()
	icon_tween.set_trans(Tween.TRANS_BACK)
	icon_tween.set_ease(Tween.EASE_OUT)
	result_icon.scale = Vector2(0.4, 0.4)
	result_icon.pivot_offset = result_icon.size * 0.5
	icon_tween.tween_property(result_icon, "scale", Vector2.ONE, 0.45)


func _start_police_phase() -> void:
	police_phase = true

	print("Police phase started.")

	status_label.text = "You are the Police — accuse one player."
	hint_label.text = "Guess the Thief. A wrong accusation rewards someone else."
	role_label.text = "POLICE ACTION"
	role_value_label.text = "ACCUSE"
	role_value_label.add_theme_color_override("font_color", UITheme.INFO)
	role_hint.text = "Pick the player you believe is holding the Thief paper."
	role_emoji.text = UITheme.role_emoji("Police")

	_create_police_player_buttons()


func _create_police_player_buttons() -> void:
	_clear_paper_container()

	var player_ids: Array = player_names.keys()

	if player_ids.is_empty():
		player_ids = players.keys()

	player_ids.sort()

	for player_key in player_ids:
		var id: int = int(player_key)

		if id == my_id:
			continue

		var button := Button.new()
		button.text = _name_of(id)
		button.theme_type_variation = "NameButton"
		button.custom_minimum_size = Vector2(300, 62)
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(_on_police_target_selected.bind(id))
		paper_container.add_child(button)

	if paper_container.get_child_count() == 0:
		var label := Label.new()
		label.text = "No other players to accuse."
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		paper_container.add_child(label)
		return

	_layout_police_buttons.call_deferred()


## Stacks the accusation buttons in the middle of the table.
func _layout_police_buttons() -> void:
	var buttons: Array = []
	for child in paper_container.get_children():
		if child is Button:
			buttons.append(child)

	if buttons.is_empty():
		return

	var area := paper_container.size
	if area.x < 80.0 or area.y < 80.0:
		return

	var count := buttons.size()
	var gap := 12.0
	var height := clampf((area.y - gap * float(count - 1)) / float(count), 38.0, 62.0)
	var width := clampf(area.x * 0.62, 230.0, 420.0)
	var total := height * float(count) + gap * float(count - 1)
	var y := (area.y - total) * 0.5

	for button in buttons:
		button.custom_minimum_size = Vector2(230.0, 38.0)
		button.size = Vector2(width, height)
		button.position = Vector2((area.x - width) * 0.5, y)
		y += height + gap


# ============================================================
# COMPUTER OPPONENTS (offline mode)
# ============================================================

func _bot_player_ids() -> Array[int]:
	var ids: Array[int] = []
	for id in players:
		var player_id := int(id)
		if player_id != my_id:
			ids.append(player_id)
	ids.sort()
	return ids


func _schedule_bot_picks() -> void:
	_bot_pick_token += 1
	var token := _bot_pick_token

	await get_tree().create_timer(2.0).timeout

	while is_inside_tree() and token == _bot_pick_token:
		if available_papers.is_empty():
			return

		var waiting: Array[int] = []
		for bot_id in _bot_player_ids():
			if not player_papers.has(bot_id):
				waiting.append(bot_id)

		if waiting.is_empty():
			return

		var bot_id: int = waiting.pick_random()
		var paper_id: int = available_papers.pick_random()
		_server_select_paper(bot_id, paper_id)

		await get_tree().create_timer(randf_range(0.7, 1.5)).timeout


func _schedule_bot_police() -> void:
	_bot_police_token += 1
	var token := _bot_police_token

	var police_id := _find_police_id()
	if police_id < 0 or police_id == my_id:
		return

	var wait := minf(randf_range(4.0, 8.0), maxf(_police_time_left - 2.0, 1.5))

	await get_tree().create_timer(wait).timeout

	if not is_inside_tree() or token != _bot_police_token or _police_done:
		return
	if not multiplayer.is_server():
		return

	var target_id := _bot_choose_accusation(police_id)
	if target_id < 0:
		return

	print("Bot police ", police_id, " accuses ", target_id)
	status_label.text = "%s is making an accusation..." % _name_of(police_id)
	hint_label.text = "Only one guess — the table waits."

	_server_check_police_choice(police_id, target_id)


func _bot_choose_accusation(police_id: int) -> int:
	var candidates: Array[int] = []
	for id in players:
		var player_id := int(id)
		if player_id != police_id:
			candidates.append(player_id)

	if candidates.is_empty():
		return -1

	var thief_id := _find_thief_id()

	# Bots are decent but not perfect detectives.
	if thief_id >= 0 and candidates.has(thief_id) and randf() < 0.55:
		return thief_id

	var wrong: Array[int] = []
	for player_id in candidates:
		if player_id != thief_id:
			wrong.append(player_id)

	if wrong.is_empty():
		return candidates.pick_random()

	return wrong.pick_random()


func _on_police_target_selected(target_id: int) -> void:
	if not police_phase:
		return

	police_phase = false
	police_target_id = target_id
	AudioDirector.play_sfx("click")
	_timer_active = false

	status_label.text = "Accusation sent..."
	hint_label.text = "The table is holding its breath."

	for child in paper_container.get_children():
		if child is Button:
			child.disabled = true

	if multiplayer.is_server():
		_server_check_police_choice(my_id, target_id)
	else:
		request_police_choice.rpc_id(1, target_id)


@rpc("any_peer", "reliable")
func request_police_choice(target_id: int) -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	_server_check_police_choice(sender_id, target_id)


func _server_check_police_choice(police_id: int, target_id: int) -> void:
	if not multiplayer.is_server():
		return

	if not players.has(police_id) or not players.has(target_id):
		return

	var police_role := _get_role_for_player(police_id)
	if police_role != "Police":
		print("Rejected accusation: player ", police_id, " is not Police.")
		return

	if not player_papers.has(target_id):
		return

	var target_role := _get_role_for_player(target_id)
	var thief_id := _find_thief_id()
	var correct := target_role == "Thief"

	print("Police ", police_id, " accused ", target_id, " (", target_role, ") — correct: ", correct)

	# Stop the authoritative countdown before resolving the accusation.
	_timer_active = false
	_police_timeout_token += 1

	police_result.rpc(correct, police_id, target_id, thief_id)


func _name_of(player_id: int) -> String:
	if player_names.has(player_id):
		return str(player_names[player_id])
	return "Player %d" % player_id


@rpc("authority", "call_local", "reliable")
func police_result(correct: bool, police_id: int, target_id: int, thief_id: int) -> void:
	_police_done = true
	_bot_police_token += 1

	if correct:
		_add_score(police_id, 100)
	else:
		_add_score(target_id, 100)

	last_thief_id = thief_id

	_update_score()
	_render_players()
	_show_result(correct, police_id, target_id, thief_id)


func _show_result(correct: bool, police_id: int, target_id: int, thief_id: int) -> void:
	var police_name := _name_of(police_id)
	var target_name := _name_of(target_id)
	var thief_name := _name_of(thief_id)

	if correct:
		result_icon.text = "🎉"
		result_icon.add_theme_color_override("font_color", UITheme.SUCCESS)
		result_title.text = "THIEF CAUGHT!"
		result_title.add_theme_color_override("font_color", UITheme.SUCCESS)
		result_body.text = "[center]Police [b]%s[/b] accused [b]%s[/b] — the Thief.\n[b]+100[/b] points to [b]%s[/b].[/center]" % [
			police_name,
			target_name,
			police_name
		]
		status_label.text = "The Thief was caught!"
	else:
		result_icon.text = "😱"
		result_icon.add_theme_color_override("font_color", UITheme.DANGER)
		result_title.text = "THIEF ESCAPED!"
		result_title.add_theme_color_override("font_color", UITheme.DANGER)
		result_body.text = "[center]Police [b]%s[/b] accused [b]%s[/b].\nThe Thief was [b]%s[/b].\n[b]+100[/b] points to [b]%s[/b].[/center]" % [
			police_name,
			target_name,
			thief_name,
			target_name
		]
		status_label.text = "The Thief slipped away."

	_update_standings()
	_check_match_end()
	_stop_timer_ui()
	AudioDirector.play_sfx("win" if correct else "lose")
	AudioDirector.play_music("game")
	_present_result_overlay()


# ============================================================
# NEXT ROUND
# ============================================================

func _on_continue_button_pressed() -> void:
	if not multiplayer.is_server():
		return

	if match_over:
		start_new_match.rpc()
	else:
		start_next_round.rpc(round_number + 1)


@rpc("authority", "call_local", "reliable")
func start_new_match() -> void:
	player_scores.clear()
	round_gain.clear()
	match_over = false
	match_winner_id = -1
	match_banner.visible = false
	start_next_round(1)


@rpc("authority", "call_local", "reliable")
func start_next_round(new_round: int) -> void:
	round_number = new_round
	my_role = ""
	selected_paper = -1
	available_papers.clear()
	player_papers.clear()
	round_gain.clear()
	standings_label.text = ""
	match_over = false
	match_winner_id = -1
	match_banner.visible = false
	police_phase = false
	police_target_id = -1
	last_thief_id = -1
	_police_timeout_token += 1
	_police_done = false
	_bot_pick_token += 1
	_bot_police_token += 1
	_stop_timer_ui()
	AudioDirector.play_music("game")

	round_label.text = str(round_number)
	result_overlay.visible = false
	role_label.text = "YOUR SECRET ROLE"
	role_value_label.text = "?"
	role_value_label.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	role_hint.text = "Choose a paper from the table to reveal the role it hides."
	role_emoji.text = "🎭"
	hint_label.text = "New papers, new secrets."
	status_label.text = "Dealing round %d..." % round_number

	_clear_paper_container()
	_update_score()
	_render_players()

	if multiplayer.is_server():
		_create_papers()


# ============================================================
# PANEL DATA
# ============================================================

func _render_players() -> void:
	var ids: Array = player_names.keys()
	ids.sort()

	var lines := ""

	for player_key in ids:
		var id: int = int(player_key)
		var display_name := str(player_names[id])

		if id == my_id:
			display_name += "  (you)"

		var score := int(player_scores.get(id, 0))
		var name_color := UITheme.GOLD_LIGHT if id == my_id else UITheme.CREAM

		lines += "[color=#%s]%s[/color]  [color=#8ea89e]%d pts[/color]\n" % [
			name_color.to_html(false),
			display_name,
			score
		]

	if lines.is_empty():
		lines = "[color=#8ea89e]Connecting to the table...[/color]"

	players_label.text = lines
	player_count_label.text = "%d / %d PLAYERS" % [player_names.size(), MAX_PLAYERS]


func _update_score() -> void:
	score_label.text = str(int(player_scores.get(my_id, 0)))


func _add_score(player_id: int, points: int) -> void:
	if not player_scores.has(player_id):
		player_scores[player_id] = 0

	player_scores[player_id] = int(player_scores[player_id]) + points
	round_gain[player_id] = int(round_gain.get(player_id, 0)) + points


func _score_sort(a, b) -> bool:
	var score_a := int(player_scores.get(int(a), 0))
	var score_b := int(player_scores.get(int(b), 0))
	if score_a == score_b:
		return int(a) < int(b)
	return score_a > score_b


## Everyone sees the same table standings at the end of a round.
func _update_standings() -> void:
	var ids: Array = player_names.keys()
	ids.sort_custom(_score_sort)

	var lines: Array[String] = []
	lines.append("[center][color=#8ea89e][font_size=13]T A B L E   S T A N D I N G S[/font_size][/color][/center]")

	var place := 0
	var last_score := -1

	for i in ids.size():
		var id := int(ids[i])
		var score := int(player_scores.get(id, 0))

		if score != last_score:
			place = i + 1
			last_score = score

		var medal := ""
		if place == 1:
			medal = "🥇"
		elif place == 2:
			medal = "🥈"
		elif place == 3:
			medal = "🥉"
		else:
			medal = "%d." % place

		var display_name := str(player_names[id])
		if id == my_id:
			display_name += " (you)"

		var name_color := UITheme.GOLD_LIGHT if place == 1 else UITheme.CREAM
		if id == my_id and place != 1:
			name_color = UITheme.SUCCESS

		var gained := int(round_gain.get(id, 0))
		var gain_text := ""
		if gained > 0:
			gain_text = "  [color=#5fbf82]+%d[/color]" % gained

		lines.append("%s  [color=#%s]%s[/color]   [color=#8ea89e]%d pts[/color]%s" % [
			medal,
			name_color.to_html(false),
			display_name,
			score,
			gain_text
		])

	if lines.size() <= 1:
		standings_label.text = ""
		return

	standings_label.text = "\n".join(lines)


## Ends the match as soon as someone reaches the target score.
func _check_match_end() -> void:
	match_over = false
	match_winner_id = -1

	for key in player_scores:
		var id := int(key)
		var score := int(player_scores[key])
		if score < MATCH_TARGET:
			continue
		if match_winner_id < 0 or score > int(player_scores.get(match_winner_id, 0)):
			match_winner_id = id

	if match_winner_id >= 0:
		match_over = true
		match_banner.text = "🏆  %s WINS THE MATCH!" % _name_of(match_winner_id).to_upper()
		match_banner.visible = true
	else:
		match_banner.visible = false


# ============================================================
# EMOJI REACTIONS
# ============================================================

func _build_reaction_bar() -> void:
	for child in reaction_bar.get_children():
		reaction_bar.remove_child(child)
		child.queue_free()

	var caption := Label.new()
	caption.text = "REACT"
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 11)
	caption.add_theme_color_override("font_color", UITheme.MUTED)
	reaction_bar.add_child(caption)

	for emoji in REACTIONS:
		var button := Button.new()
		button.text = emoji
		button.theme_type_variation = "EmojiButton"
		button.custom_minimum_size = Vector2(42, 40)
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = str(REACTION_HINTS.get(emoji, "React"))
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_on_reaction_pressed.bind(emoji))
		reaction_bar.add_child(button)


func _on_reaction_pressed(emoji: String) -> void:
	if not REACTIONS.has(emoji):
		return

	AudioDirector.play_sfx("reaction")

	if multiplayer.multiplayer_peer == null:
		_show_reaction(my_id, emoji)
		return

	if multiplayer.is_server():
		broadcast_reaction.rpc(emoji, my_id)
	else:
		request_reaction.rpc_id(1, emoji)


@rpc("any_peer", "reliable")
func request_reaction(emoji: String) -> void:
	if not multiplayer.is_server():
		return

	if not REACTIONS.has(emoji):
		return

	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return

	broadcast_reaction.rpc(emoji, sender)


@rpc("authority", "call_local", "reliable")
func broadcast_reaction(emoji: String, player_id: int) -> void:
	_show_reaction(player_id, emoji)


func _show_reaction(player_id: int, emoji: String) -> void:
	reaction_emoji.text = emoji
	reaction_name.text = "%s reacted" % _name_of(player_id)

	if _reaction_tween and _reaction_tween.is_valid():
		_reaction_tween.kill()

	reaction_toast.visible = true
	reaction_toast.modulate.a = 0.0

	var emoji_tween := create_tween()
	emoji_tween.set_trans(Tween.TRANS_BACK)
	emoji_tween.set_ease(Tween.EASE_OUT)
	reaction_emoji.pivot_offset = reaction_emoji.size * 0.5
	reaction_emoji.scale = Vector2(0.4, 0.4)
	emoji_tween.tween_property(reaction_emoji, "scale", Vector2.ONE, 0.35)

	_reaction_tween = create_tween()
	_reaction_tween.tween_property(reaction_toast, "modulate:a", 1.0, 0.15)
	_reaction_tween.tween_interval(1.8)
	_reaction_tween.tween_property(reaction_toast, "modulate:a", 0.0, 0.35)
	_reaction_tween.tween_callback(func() -> void: reaction_toast.visible = false)


func _on_server_disconnected() -> void:
	print("Host disconnected — returning to lobby.")
	get_tree().change_scene_to_file(LOBBY_SCENE)


func _leave_game() -> void:
	print("Leaving game — returning to lobby.")

	AudioDirector.play_music("lobby")

	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var enet_peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		enet_peer.close()

	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file(LOBBY_SCENE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_leave_game()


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
