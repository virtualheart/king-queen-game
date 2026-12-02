extends Button
##
## A single hidden paper. It is a Button (so the GridContainer can lay it out
## and it gets keyboard/controller focus for free) with procedural card art
## drawn on a child Control.
##

const CardFace := preload("res://ui/card_face.gd")

const SUITS := ["\u2660", "\u2665", "\u2666", "\u2663"]

var card_index := 0
var taken := false
var chosen := false
var flipping := false
var role_text := ""

var _face: Control
var _hover_tween: Tween


func _init() -> void:
	custom_minimum_size = Vector2(150, 200)
	theme_type_variation = "CardButton"
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _ready() -> void:
	_face = CardFace.new()
	_face.suit = SUITS[card_index % SUITS.size()]
	_face.card_index = card_index
	_face.name = "Face"
	add_child(_face)

	resized.connect(_update_pivot)
	_update_pivot()

	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _on_hover_changed(hovered: bool) -> void:
	if disabled:
		return

	if _hover_tween and _hover_tween.is_valid():
		_hover_tween.kill()

	var target := Vector2(1.05, 1.05) if hovered else Vector2.ONE
	z_index = 30 if hovered else int(get_meta("layer", 0))
	_hover_tween = create_tween()
	_hover_tween.set_trans(Tween.TRANS_QUAD)
	_hover_tween.set_ease(Tween.EASE_OUT)
	_hover_tween.tween_property(self, "scale", target, 0.12)


func set_taken(value: bool) -> void:
	taken = value
	disabled = value
	chosen = false
	z_index = int(get_meta("layer", 0))
	if _face:
		_face.chosen = false
		_face.taken = value
		_face.queue_redraw()

	if value:
		_scale_to(Vector2.ONE)
		tooltip_text = "Already taken"


func set_chosen(value: bool, role := "", rest_scale := Vector2.ONE) -> void:
	chosen = value
	disabled = value
	taken = false
	flipping = false
	role_text = str(role)
	z_index = int(get_meta("layer", 0))
	if _face:
		_face.taken = false
		_face.chosen = value
		_face.flipping = false
		_face.role_text = role_text
		_face.queue_redraw()

	if value:
		_scale_to(rest_scale)
		tooltip_text = "Your paper"


func set_flipping(value: bool) -> void:
	flipping = value
	if _face:
		_face.flipping = value
		_face.queue_redraw()


func set_open() -> void:
	taken = false
	chosen = false
	flipping = false
	role_text = ""
	disabled = false
	z_index = int(get_meta("layer", 0))
	if _face:
		_face.taken = false
		_face.chosen = false
		_face.flipping = false
		_face.queue_redraw()
	tooltip_text = "Choose this paper"


func deal_in(delay: float) -> void:
	modulate.a = 0.0
	scale = Vector2(0.86, 0.86)
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, 0.18)
	tween.parallel().tween_property(self, "scale", Vector2.ONE, 0.24)


func _scale_to(target: Vector2) -> void:
	if _hover_tween and _hover_tween.is_valid():
		_hover_tween.kill()
	_hover_tween = create_tween()
	_hover_tween.set_trans(Tween.TRANS_QUAD)
	_hover_tween.set_ease(Tween.EASE_OUT)
	_hover_tween.tween_property(self, "scale", target, 0.12)
