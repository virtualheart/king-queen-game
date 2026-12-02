extends RefCounted
##
## Shared visual language for King Queen.
## A small, dependency-free theme builder so every screen looks consistent
## without shipping any external art assets.
##

const BG_TOP := Color("#071e1a")
const BG_BOTTOM := Color("#0f3a31")
const FELT := Color("#0d2c25")
const SURFACE := Color("#12362d")
const SURFACE_LIGHT := Color("#17443a")
const CREAM := Color("#f2ecdc")
const MUTED := Color("#9cb7ab")
const GOLD := Color("#d9b45b")
const GOLD_LIGHT := Color("#f2d78a")
const GOLD_DARK := Color("#a8843b")
const INK := Color("#1c2621")
const CARD := Color("#f7f1e1")
const CARD_EDGE := Color("#c9a45c")
const SUCCESS := Color("#5fbf82")
const DANGER := Color("#e0685f")
const INFO := Color("#6fb3e0")
const WHITE := Color("#ffffff")


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 18

	# ---------------------------------------------------------
	# Labels
	# ---------------------------------------------------------
	theme.set_color("font_color", "Label", CREAM)
	theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.25))
	theme.set_constant("shadow_offset_x", "Label", 0)
	theme.set_constant("shadow_offset_y", "Label", 2)
	theme.set_color("default_color", "RichTextLabel", CREAM)
	theme.set_font_size("normal_font_size", "RichTextLabel", 18)

	# Emoji use a system font (Noto Color Emoji / Segoe UI Emoji / Apple Color Emoji)
	# with a monochrome symbol font as a final fallback.
	var emoji_font := SystemFont.new()
	emoji_font.font_names = PackedStringArray([
		"Noto Color Emoji",
		"Apple Color Emoji",
		"Segoe UI Emoji",
		"Noto Sans Symbols2",
		"DejaVu Sans",
	])
	emoji_font.allow_system_fallback = true

	theme.set_type_variation("EmojiLabel", "Label")
	theme.set_font("font", "EmojiLabel", emoji_font)
	theme.set_font_size("font_size", "EmojiLabel", 30)
	theme.set_color("font_color", "EmojiLabel", CREAM)
	theme.set_constant("outline_size", "EmojiLabel", 0)

	theme.set_type_variation("EmojiButton", "Button")
	theme.set_font("font", "EmojiButton", emoji_font)
	theme.set_font_size("font_size", "EmojiButton", 24)
	theme.set_stylebox("normal", "EmojiButton", _emoji_style(Color(WHITE, 0.05), Color(GOLD, 0.14)))
	theme.set_stylebox("hover", "EmojiButton", _emoji_style(Color(GOLD, 0.20), GOLD_LIGHT))
	theme.set_stylebox("pressed", "EmojiButton", _emoji_style(Color(GOLD, 0.32), GOLD_LIGHT))
	theme.set_stylebox("disabled", "EmojiButton", _emoji_style(Color(WHITE, 0.02), Color(GOLD, 0.06)))
	theme.set_stylebox("focus", "EmojiButton", StyleBoxEmpty.new())

	# ---------------------------------------------------------
	# Panels
	# ---------------------------------------------------------
	theme.set_stylebox("panel", "PanelContainer", panel_style(SURFACE, Color(GOLD, 0.16), 22, 1, 24, true))

	# Soft glass card used for the main menu / room panels
	theme.set_type_variation("SurfacePanel", "PanelContainer")
	theme.set_stylebox("panel", "SurfacePanel", panel_style(Color(SURFACE, 0.94), Color(GOLD, 0.22), 24, 1, 30, true))

	# Dense panel for the two side columns in-game
	theme.set_type_variation("SidePanel", "PanelContainer")
	theme.set_stylebox("panel", "SidePanel", panel_style(Color(SURFACE, 0.78), Color(GOLD, 0.14), 20, 1, 22, true))

	# The big paper table
	theme.set_type_variation("TablePanel", "PanelContainer")
	theme.set_stylebox("panel", "TablePanel", panel_style(Color(FELT, 0.64), Color(GOLD, 0.20), 26, 1, 24, true))

	# Small rounded chips (round counter, player count...)
	theme.set_type_variation("ChipPanel", "PanelContainer")
	theme.set_stylebox("panel", "ChipPanel", panel_style(Color(SURFACE_LIGHT, 0.9), Color(GOLD, 0.28), 14, 1, 12))

	# ---------------------------------------------------------
	# Buttons
	# ---------------------------------------------------------
	theme.set_type_variation("PrimaryButton", "Button")
	theme.set_type_variation("GhostButton", "Button")
	theme.set_type_variation("DangerButton", "Button")
	theme.set_type_variation("NameButton", "Button")

	_define_button(theme, "Button",
		Color("#163f35"), Color("#1e5144"), Color("#0e2d26"),
		Color(GOLD, 0.16), GOLD, CREAM, MUTED,
		Color(0, 0, 0, 0.28))

	_define_button(theme, "PrimaryButton",
		GOLD, GOLD_LIGHT, GOLD_DARK,
		Color(GOLD_LIGHT, 0.9), WHITE, INK, Color(INK, 0.55),
		Color(0, 0, 0, 0.30))
	theme.set_font_size("font_size", "PrimaryButton", 18)

	_define_button(theme, "GhostButton",
		Color(0, 0, 0, 0), Color(CREAM, 0.10), Color(0, 0, 0, 0.15),
		Color(MUTED, 0.5), GOLD, CREAM, Color(MUTED, 0.55),
		Color(0, 0, 0, 0.0))
	theme.set_color("font_color", "GhostButton", MUTED)
	theme.set_color("font_hover_color", "GhostButton", GOLD_LIGHT)

	_define_button(theme, "DangerButton",
		Color("#5a2a28"), Color("#7a3a36"), Color("#3f1d1c"),
		Color(DANGER, 0.55), DANGER, CREAM, MUTED,
		Color(0, 0, 0, 0.30))

	_define_button(theme, "NameButton",
		Color("#123a31"), Color("#1c5144"), Color("#0b2822"),
		Color(GOLD, 0.22), GOLD, CREAM, MUTED,
		Color(0, 0, 0, 0.28))

	# Paper cards: the Button only supplies the physical card body,
	# the actual artwork is drawn by card_face.gd on top.
	theme.set_type_variation("CardButton", "Button")
	theme.set_stylebox("normal", "CardButton", panel_style(CARD, CARD_EDGE, 18, 1, 0, true))
	theme.set_stylebox("hover", "CardButton", panel_style(Color("#fffaf0"), GOLD, 18, 2, 0, true))
	theme.set_stylebox("pressed", "CardButton", panel_style(Color("#e9e0cb"), GOLD_DARK, 18, 2, 0, true))
	theme.set_stylebox("disabled", "CardButton", panel_style(Color("#d7d1c3"), Color("#b9b3a3"), 18, 1, 0, false))
	theme.set_stylebox("focus", "CardButton", StyleBoxEmpty.new())
	theme.set_stylebox("hover_pressed", "CardButton", panel_style(Color("#e9e0cb"), GOLD_DARK, 18, 2, 0, true))

	# ---------------------------------------------------------
	# Inputs
	# ---------------------------------------------------------
	theme.set_stylebox("normal", "LineEdit", panel_style(Color("#0b2923"), Color(GOLD, 0.22), 12, 1, 14))
	theme.set_stylebox("focus", "LineEdit", panel_style(Color("#0d3029"), GOLD, 12, 2, 14))
	theme.set_stylebox("read_only", "LineEdit", panel_style(Color("#0b2923"), Color(MUTED, 0.2), 12, 1, 14))
	theme.set_color("font_color", "LineEdit", CREAM)
	theme.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.75))
	theme.set_color("caret_color", "LineEdit", GOLD)
	theme.set_color("selection_color", "LineEdit", Color(GOLD, 0.3))
	theme.set_font_size("font_size", "LineEdit", 18)
	theme.set_constant("minimum_character_width", "LineEdit", 4)

	# ---------------------------------------------------------
	# Misc
	# ---------------------------------------------------------
	theme.set_stylebox("separator", "HSeparator", line_style(Color(GOLD, 0.18), 1))
	theme.set_constant("separation", "HSeparator", 14)
	theme.set_constant("separation", "HBoxContainer", 12)
	theme.set_constant("separation", "VBoxContainer", 12)

	theme.set_stylebox("panel", "Panel", panel_style(SURFACE, Color(GOLD, 0.15), 18, 1, 18))
	theme.set_stylebox("panel", "PopupPanel", panel_style(SURFACE_LIGHT, GOLD, 16, 1, 16))
	theme.set_stylebox("panel", "TooltipPanel", panel_style(Color("#081f1b"), Color(GOLD, 0.4), 10, 1, 10))
	theme.set_color("font_color", "TooltipLabel", CREAM)

	theme.set_stylebox("scroll", "VScrollBar", panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 0, 0))
	theme.set_stylebox("grabber", "VScrollBar", panel_style(Color(GOLD, 0.35), Color(0, 0, 0, 0), 6, 0, 0))
	theme.set_stylebox("grabber_highlight", "VScrollBar", panel_style(Color(GOLD, 0.6), Color(0, 0, 0, 0), 6, 0, 0))
	theme.set_stylebox("grabber_pressed", "VScrollBar", panel_style(GOLD, Color(0, 0, 0, 0), 6, 0, 0))

	# ---------------------------------------------------------
	# Slider + timer bar
	# ---------------------------------------------------------
	theme.set_stylebox("slider", "HSlider", panel_style(Color("#08241f"), Color(GOLD, 0.20), 5, 1, 0))
	theme.set_stylebox("grabber_area", "HSlider", panel_style(Color(GOLD, 0.70), Color(0, 0, 0, 0), 5, 0, 0))
	theme.set_stylebox("grabber_area_highlight", "HSlider", panel_style(GOLD_LIGHT, Color(0, 0, 0, 0), 5, 0, 0))
	theme.set_icon("grabber", "HSlider", _circle_texture(8, GOLD_LIGHT, GOLD_DARK))
	theme.set_icon("grabber_highlight", "HSlider", _circle_texture(9, WHITE, GOLD))
	theme.set_icon("grabber_disabled", "HSlider", _circle_texture(8, MUTED, Color(MUTED, 0.5)))

	theme.set_stylebox("background", "ProgressBar", panel_style(Color("#08241f"), Color(GOLD, 0.18), 6, 1, 0))
	theme.set_stylebox("fill", "ProgressBar", panel_style(GOLD, Color(0, 0, 0, 0), 6, 0, 0))
	theme.set_color("font_color", "ProgressBar", INK)
	theme.set_font_size("font_size", "ProgressBar", 12)

	return theme


static func panel_style(
	bg: Color,
	border: Color = Color(0, 0, 0, 0),
	radius: int = 16,
	border_width: int = 0,
	padding: int = 16,
	shadow: bool = false
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding
	box.content_margin_bottom = padding

	if border_width > 0:
		box.border_color = border
		box.border_width_left = border_width
		box.border_width_right = border_width
		box.border_width_top = border_width
		box.border_width_bottom = border_width

	if shadow:
		box.shadow_color = Color(0, 0, 0, 0.34)
		box.shadow_size = 14
		box.shadow_offset = Vector2(0, 7)

	box.anti_aliasing = true
	return box


static func line_style(color: Color, thickness: int = 1) -> StyleBoxLine:
	var line := StyleBoxLine.new()
	line.color = color
	line.thickness = thickness
	return line


static func _define_button(
	theme: Theme,
	type_name: String,
	normal_bg: Color,
	hover_bg: Color,
	pressed_bg: Color,
	border: Color,
	hover_border: Color,
	font_color: Color,
	disabled_color: Color,
	shadow_color: Color
) -> void:
	theme.set_stylebox("normal", type_name, button_style(normal_bg, border, 14, 1, shadow_color))
	theme.set_stylebox("hover", type_name, button_style(hover_bg, hover_border, 14, 2, shadow_color))
	theme.set_stylebox("pressed", type_name, button_style(pressed_bg, hover_border, 14, 2, Color(0, 0, 0, 0.15)))
	theme.set_stylebox("disabled", type_name, button_style(Color(normal_bg, 0.45), Color(border, 0.4), 14, 1, Color(0, 0, 0, 0)))
	theme.set_stylebox("focus", type_name, button_style(Color(0, 0, 0, 0), Color(GOLD_LIGHT, 0.65), 14, 2, Color(0, 0, 0, 0)))

	theme.set_color("font_color", type_name, font_color)
	theme.set_color("font_hover_color", type_name, WHITE if font_color != INK else INK)
	theme.set_color("font_pressed_color", type_name, font_color)
	theme.set_color("font_disabled_color", type_name, Color(disabled_color, 0.6))
	theme.set_color("font_focus_color", type_name, font_color)
	theme.set_font_size("font_size", type_name, 17)


static func button_style(
	bg: Color,
	border: Color,
	radius: int,
	border_width: int,
	shadow_color: Color
) -> StyleBoxFlat:
	var box := panel_style(bg, border, radius, border_width, 0)
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	if shadow_color.a > 0.0:
		box.shadow_color = shadow_color
		box.shadow_size = 8
		box.shadow_offset = Vector2(0, 4)
	return box


static func _emoji_style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := panel_style(bg, border, 12, 1, 4)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box


static func role_color(role: String) -> Color:
	match role:
		"King":
			return GOLD_LIGHT
		"Queen":
			return Color("#e88fb0")
		"Police":
			return INFO
		"Thief":
			return DANGER
		"Bishop":
			return Color("#b79ce0")
		"Milkman":
			return Color("#8fd0b8")
		_:
			return CREAM


static func role_emoji(role: String) -> String:
	match role:
		"King":
			return "👑"
		"Queen":
			return "👸"
		"Police":
			return "🕵️"
		"Thief":
			return "🦹"
		"Bishop":
			return "⛪"
		"Milkman":
			return "🥛"
		_:
			return "🎭"


static func role_description(role: String) -> String:
	match role:
		"King":
			return "You rule the table. Stay hidden and let the Police do the work."
		"Queen":
			return "Royalty in hiding. Help the table read the room."
		"Police":
			return "Find the Thief. You get one accusation this round."
		"Thief":
			return "Lie low. If the Police accuses anyone else, you profit."
		"Bishop":
			return "A quiet ally. Watch the table and trust your instincts."
		"Milkman":
			return "An honest worker in a den of secrets. Stay calm."
		_:
			return "Choose a paper to discover your secret role."


static func _circle_texture(radius: int, fill: Color, border: Color) -> ImageTexture:
	var size := radius * 2
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(radius, radius)

	for y in range(size):
		for x in range(size):
			var distance := Vector2(x + 0.5, y + 0.5).distance_to(center)
			var color := Color(0, 0, 0, 0)
			if distance <= float(radius) - 1.0:
				color = fill
			elif distance <= float(radius):
				color = border
			image.set_pixel(x, y, color)

	return ImageTexture.create_from_image(image)
