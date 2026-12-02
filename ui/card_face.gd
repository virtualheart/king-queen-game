extends Control
##
## Procedural artwork for a single hidden paper card.
## Drawn on top of the Button body defined by the CardButton theme variation.
##

const GOLD := Color("#c9a45c")
const INK := Color("#223029")
const RED := Color("#b43a3a")

var suit := "\u2660"
var taken := false
var chosen := false
var flipping := false
var role_text := ""
var card_index := 0

var _face_font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	_face_font = ThemeDB.fallback_font


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 8.0 or h < 8.0:
		return

	var inner := Rect2(12.0, 12.0, w - 24.0, h - 24.0)
	draw_rect(inner, GOLD, false, 1.5, true)

	_draw_lattice(inner)

	if chosen and not flipping:
		_draw_chosen(w, h)
	elif taken:
		_draw_taken(w, h)
	else:
		_draw_face(w, h, inner)


func _draw_lattice(inner: Rect2) -> void:
	var step := 22.0
	var radius := 3.5
	var y := inner.position.y + 16.0
	while y < inner.end.y - 10.0:
		var x := inner.position.x + 16.0
		while x < inner.end.x - 10.0:
			var points := PackedVector2Array([
				Vector2(x, y - radius),
				Vector2(x + radius, y),
				Vector2(x, y + radius),
				Vector2(x - radius, y),
			])
			draw_colored_polygon(points, Color(GOLD, 0.16))
			x += step
		y += step


func _draw_face(w: float, h: float, inner: Rect2) -> void:
	var center := Vector2(w * 0.5, h * 0.5)

	# Center medallion.
	draw_circle(center, 44.0, Color("#efe6d0"), true, -1.0, true)
	draw_arc(center, 44.0, 0.0, TAU, 56, GOLD, 2.0, true)
	draw_arc(center, 38.0, 0.0, TAU, 56, Color(GOLD, 0.35), 1.0, true)

	if _face_font:
		var font_size := 50
		var text := "?"
		var text_size := _face_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(
			_face_font,
			center + Vector2(-text_size.x * 0.5, font_size * 0.36),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			INK
		)

		# Suit in the top-left and (visually) bottom-right corners.
		var suit_color := RED if suit == "\u2665" or suit == "\u2666" else INK
		var suit_size := 22
		draw_string(
			_face_font,
			inner.position + Vector2(10.0, 26.0),
			suit,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			suit_size,
			Color(suit_color, 0.8)
		)
		var suit_size_vec := _face_font.get_string_size(suit, HORIZONTAL_ALIGNMENT_LEFT, -1, suit_size)
		draw_string(
			_face_font,
			Vector2(inner.end.x - suit_size_vec.x - 10.0, inner.end.y - 12.0),
			suit,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			suit_size,
			Color(suit_color, 0.8)
		)

		# Caption.
		var caption := "PAPER"
		var caption_size := 12
		var caption_vec := _face_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size)
		draw_string(
			_face_font,
			Vector2(w * 0.5 - caption_vec.x * 0.5, h - 22.0),
			caption,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			caption_size,
			Color(INK, 0.5)
		)


func _draw_taken(w: float, h: float) -> void:
	var center := Vector2(w * 0.5, h * 0.5)
	draw_circle(center, 44.0, Color("#d8d2c2"), true, -1.0, true)
	draw_arc(center, 44.0, 0.0, TAU, 56, Color(GOLD, 0.55), 2.0, true)
	draw_line(
		center + Vector2(-26.0, -26.0),
		center + Vector2(26.0, 26.0),
		Color(INK, 0.18),
		2.0,
		true
	)
	draw_line(
		center + Vector2(26.0, -26.0),
		center + Vector2(-26.0, 26.0),
		Color(INK, 0.18),
		2.0,
		true
	)

	if _face_font:
		var text := "TAKEN"
		var font_size := 17
		var text_size := _face_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(
			_face_font,
			center + Vector2(-text_size.x * 0.5, font_size * 0.36),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			Color(INK, 0.55)
		)


func _draw_chosen(w: float, _h: float) -> void:
	var center := Vector2(w * 0.5, size.y * 0.5)
	draw_circle(center, 48.0, Color(GOLD, 0.95), true, -1.0, true)
	draw_arc(center, 48.0, 0.0, TAU, 56, Color("#fff3d0"), 2.0, true)

	if _face_font:
		var role := role_text.strip_edges().to_upper()
		var text := "YOURS" if role.is_empty() else role
		var font_size := 16 if role.is_empty() else 18
		var text_size := _face_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(
			_face_font,
			center + Vector2(-text_size.x * 0.5, font_size * 0.36),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			INK
		)

		# Caption under the medallion.
		var caption := "YOUR PAPER"
		var caption_size := 11
		var caption_vec := _face_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size)
		draw_string(
			_face_font,
			Vector2(w * 0.5 - caption_vec.x * 0.5, size.y - 22.0),
			caption,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			caption_size,
			Color(INK, 0.55)
		)
