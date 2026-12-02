extends Control
##
## Ambient card-table background.
## Everything is drawn procedurally: emerald felt gradient, soft moving
## spotlights, a subtle diamond lattice and a vignette. No textures required.
##

const TOP_COLOR := Color("#071e1a")
const BOTTOM_COLOR := Color("#113c32")
const GOLD := Color("#d9b45b")

var _time := 0.0
var _redraw_accum := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	# The background is calm, so 30 fps is plenty.
	_redraw_accum += delta
	if _redraw_accum >= 1.0 / 30.0:
		_redraw_accum = 0.0
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 2.0 or h < 2.0:
		return

	_draw_gradient(w, h)
	_draw_glow(w, h)
	_draw_lattice(w, h)
	_draw_vignette(w, h)


func _draw_gradient(w: float, h: float) -> void:
	var bands := 64
	var band_h := h / float(bands)
	for i in range(bands):
		var k := float(i) / float(bands - 1)
		var color := TOP_COLOR.lerp(BOTTOM_COLOR, smoothstep(0.0, 1.0, k))
		draw_rect(Rect2(0.0, i * band_h, w, band_h + 1.0), color)


func _draw_glow(w: float, h: float) -> void:
	# Two slow, overlapping spotlights give the felt some life.
	var spots := [
		{
			"pos": Vector2(w * (0.30 + 0.06 * sin(_time * 0.11)), h * (0.32 + 0.04 * cos(_time * 0.09))),
			"radius": min(w, h) * 0.52,
			"color": Color("#1f5d4c"),
			"alpha": 0.16
		},
		{
			"pos": Vector2(w * (0.74 + 0.05 * cos(_time * 0.08)), h * (0.70 + 0.05 * sin(_time * 0.10))),
			"radius": min(w, h) * 0.46,
			"color": Color("#123f35"),
			"alpha": 0.20
		},
	]

	for spot in spots:
		var steps := 20
		for i in range(steps, 0, -1):
			var r: float = spot["radius"] * (float(i) / float(steps))
			var alpha: float = spot["alpha"] * (1.0 - float(i) / float(steps + 1))
			draw_circle(spot["pos"], r, Color(spot["color"], alpha), true, -1.0, true)


func _draw_lattice(w: float, h: float) -> void:
	var step := 96.0
	var radius := 5.0
	var y := step * 0.5
	while y < h:
		var x := step * 0.5
		while x < w:
			var points := PackedVector2Array([
				Vector2(x, y - radius),
				Vector2(x + radius, y),
				Vector2(x, y + radius),
				Vector2(x - radius, y),
			])
			draw_colored_polygon(points, Color(GOLD, 0.035))
			x += step
		y += step


func _draw_vignette(w: float, h: float) -> void:
	var steps := 30
	var band: float = min(w, h) * 0.014
	for i in range(steps):
		var alpha := 0.012 * float(steps - i) / float(steps)
		var inset: float = float(i) * band
		var color := Color(0, 0, 0, alpha)
		draw_rect(Rect2(inset, inset, w - inset * 2.0, band), color)
		draw_rect(Rect2(inset, h - inset - band, w - inset * 2.0, band), color)
		draw_rect(Rect2(inset, inset, band, h - inset * 2.0), color)
		draw_rect(Rect2(w - inset - band, inset, band, h - inset * 2.0), color)
