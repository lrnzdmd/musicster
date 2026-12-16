@tool
class_name BackgroundRenderer
extends Control

# BackgroundRenderer.gd
# Procedural Comic Pop / Fanzine Animated Background for MUSICSTER
# Renders:
# - Dark green table base (#0F2517 / #132A1C)
# - Scratched and worn lines
# - Asymmetrical rotating vortex spirals
# - 4 Corner pop blobs (LimeGreen & ElectricPurple) with 4px ink borders and hard shadows
# - 5 Parallax vector sparkle stars
# - 1 Parallax stylized Neo Token (DrawNeoToken)
#
# Every colour comes from the theme (type `TableBackground`, declared in both shipped themes)
# and is re-read on NOTIFICATION_THEME_CHANGED; the script never asks which theme is active.

const THEME_TYPE: StringName = &"TableBackground"
## Theme colour items this script draws with, cached by `_refresh_colors()`.
const COLOR_ITEMS: Array[StringName] = [
	&"felt", &"felt_border", &"pinstripe", &"scratch_dark", &"swirl", &"swirl_accent_a",
	&"swirl_accent_b", &"blob_lime", &"blob_purple", &"ink", &"star_yellow", &"star_cyan",
	&"star_white", &"star_pink", &"token_outer", &"token_inner", &"token_center",
]

@export var is_subtle_table: bool = false

var _colors: Dictionary = {}

var time: float = 0.0
var mouse_offset: Vector2 = Vector2.ZERO
var target_mouse_offset: Vector2 = Vector2.ZERO

var scratches: Array = []

# "color" names a theme colour item of `THEME_TYPE`.
var stars: Array = [
	{"base_pos": Vector2(360, 240), "radius": 24.0, "color": &"star_yellow", "phase": 0.0, "speed": 1.1},
	{"base_pos": Vector2(1560, 200), "radius": 32.0, "color": &"star_cyan", "phase": 1.7, "speed": 0.9},
	{"base_pos": Vector2(1740, 640), "radius": 26.0, "color": &"star_white", "phase": 3.2, "speed": 1.3},
	{"base_pos": Vector2(280, 760), "radius": 22.0, "color": &"star_pink", "phase": 4.5, "speed": 1.0},
	{"base_pos": Vector2(1060, 940), "radius": 28.0, "color": &"star_yellow", "phase": 2.1, "speed": 1.2}
]

var token_base_pos: Vector2 = Vector2(1500, 460)

@onready var pop_layer: Control = get_node_or_null("PopLayer")

func _ready() -> void:
	set_process(true)
	if get_parent() and (get_parent().name == "GameTable" or (get_parent().get_parent() and get_parent().get_parent().name == "GameTable")):
		is_subtle_table = true
	_generate_scratches()
	_refresh_colors()
	if pop_layer:
		pop_layer.draw.connect(_on_pop_layer_draw)

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_refresh_colors()
		queue_redraw()

func _refresh_colors() -> void:
	for item: StringName in COLOR_ITEMS:
		_colors[item] = get_theme_color(item, THEME_TYPE)

func _c(item: StringName) -> Color:
	if not _colors.has(item):
		_colors[item] = get_theme_color(item, THEME_TYPE)
	return _colors[item]

func _generate_scratches() -> void:
	scratches.clear()
	var rng = RandomNumberGenerator.new()
	rng.seed = 19881009
	var w = 1920.0
	var h = 1080.0
	for i in range(36):
		var p1 = Vector2(rng.randf_range(40, w - 40), rng.randf_range(40, h - 40))
		var angle = rng.randf_range(0, TAU)
		var length = rng.randf_range(40, 160)
		var p2 = p1 + Vector2(cos(angle), sin(angle)) * length
		var is_white = rng.randf() > 0.65
		var alpha: float = rng.randf_range(0.04, 0.09) if is_white else rng.randf_range(0.08, 0.16)
		var width = rng.randf_range(1.5, 3.0)
		# White scratches are a neutral highlight; dark ones take the theme's scratch tone.
		scratches.append({"p1": p1, "p2": p2, "white": is_white, "alpha": alpha, "width": width})

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var vp_size = get_viewport_rect().size
		if vp_size.x > 0 and vp_size.y > 0:
			target_mouse_offset = (event.position - vp_size * 0.5) / (vp_size * 0.5)

func _process(delta: float) -> void:
	time += delta
	mouse_offset = mouse_offset.lerp(target_mouse_offset, clamp(delta * 2.5, 0.0, 1.0))
	queue_redraw()
	if pop_layer:
		pop_layer.queue_redraw()

func _draw() -> void:
	var rect_size = size if size.x > 0 else Vector2(1920, 1080)
	
	# 1. Base Dark Green Table
	draw_rect(Rect2(Vector2.ZERO, rect_size), _c(&"felt"))

	# 2. Worn Scratches
	var scratch_dark: Color = _c(&"scratch_dark")
	for sc in scratches:
		var col: Color = Color(1, 1, 1, sc.alpha) if sc.white else Color(scratch_dark, sc.alpha)
		draw_line(sc.p1, sc.p2, col, sc.width)

	if is_subtle_table:
		# Subtle dark casino felt border and inner gold pinstripe
		draw_rect(Rect2(Vector2.ZERO, rect_size), _c(&"felt_border"), false, 14.0)
		draw_rect(Rect2(Vector2(16, 16), rect_size - Vector2(32, 32)), _c(&"pinstripe"), false, 2.0)
		return

	# 3. Rotating Vortex Spirals
	_draw_vortex(rect_size)
	
	# If PopLayer doesn't exist, draw pop elements directly here
	if not pop_layer:
		_draw_pop_elements(rect_size)

func _on_pop_layer_draw() -> void:
	if not pop_layer or is_subtle_table:
		return
	var rect_size = pop_layer.size if pop_layer.size.x > 0 else Vector2(1920, 1080)
	_draw_pop_elements(rect_size)

func _draw_pop_elements(rect_size: Vector2) -> void:
	if is_subtle_table:
		return
	var target = pop_layer if pop_layer else self
	
	# 4. Corner Blobs (LimeGreen & ElectricPurple)
	_draw_corner_blobs(target, rect_size)
	
	# 5. Floating Parallax Stars
	_draw_sparkle_stars(target)
	
	# 6. Floating Parallax Neo Token
	_draw_neo_token(target)

func _draw_vortex(rect_size: Vector2) -> void:
	var center = rect_size * 0.5 + Vector2(sin(time * 0.15) * 45.0, cos(time * 0.12) * 30.0)
	var max_r = rect_size.length() * 0.65
	var spiral_count = 4
	
	for i in range(spiral_count):
		var dir = 1.0 if (i % 2 == 0) else -0.75
		var base_angle = float(i) * (TAU / float(spiral_count)) + time * 0.05 * dir
		var points_bg: PackedVector2Array = []
		var steps = 80
		
		for j in range(steps):
			var t = float(j) / float(steps)
			var angle = base_angle + t * 4.4 + sin(t * 5.0 + time * 0.7) * 0.14
			var r = pow(t, 0.86) * max_r * (0.92 + 0.08 * sin(time * 0.4 + float(i)))
			var pt = center + Vector2(cos(angle), sin(angle)) * r
			points_bg.append(pt)
		
		# Deep emerald swirl ribbon
		draw_polyline(points_bg, _c(&"swirl"), 18.0, true)
		# Comic fluorescent accent line
		var accent_col = _c(&"swirl_accent_a") if (i % 2 == 0) else _c(&"swirl_accent_b")
		draw_polyline(points_bg, accent_col, 3.5, true)

func _draw_corner_blobs(target: CanvasItem, rect_size: Vector2) -> void:
	# Blob 1: Top-Left (LimeGreen)
	_draw_organic_corner_blob(
		target, Vector2(-20, -20), 440.0, 360.0, 0.0, PI * 0.5,
		_c(&"blob_lime"), 1.2, 0.0
	)
	
	# Blob 2: Bottom-Right (ElectricPurple)
	_draw_organic_corner_blob(
		target, rect_size + Vector2(20, 20), 480.0, 380.0, PI, PI * 1.5,
		_c(&"blob_purple"), 0.9, 2.5
	)
	
	# Blob 3: Top-Right (ElectricPurple / HotPink)
	_draw_organic_corner_blob(
		target, Vector2(rect_size.x + 20, -20), 380.0, 320.0, PI * 0.5, PI,
		_c(&"blob_purple"), 1.3, 4.0
	)
	
	# Blob 4: Bottom-Left (LimeGreen accent near cassette)
	_draw_organic_corner_blob(
		target, Vector2(-20, rect_size.y + 20), 390.0, 300.0, PI * 1.5, TAU,
		_c(&"blob_lime"), 1.1, 1.7
	)

func _draw_organic_corner_blob(target: CanvasItem, corner: Vector2, rx: float, ry: float, start_a: float, end_a: float, color: Color, wobble_spd: float, phase: float) -> void:
	var steps = 28
	var arc_pts: PackedVector2Array = []
	
	for i in range(steps + 1):
		var t = float(i) / float(steps)
		var a = lerp(start_a, end_a, t)
		var wobble = sin(a * 4.0 + time * wobble_spd + phase) * 16.0 + cos(a * 2.0 - time * 0.8) * 10.0
		var pt = corner + Vector2(cos(a) * (rx + wobble), sin(a) * (ry + wobble))
		arc_pts.append(pt)
	
	var poly: PackedVector2Array = PackedVector2Array()
	poly.append(corner)
	poly.append_array(arc_pts)
	poly.append(corner)
	
	var shadow_poly = PackedVector2Array()
	var shadow_off = Vector2(7, 7)
	for p in poly:
		shadow_poly.append(p + shadow_off)
	
	target.draw_colored_polygon(shadow_poly, _c(&"ink"))
	target.draw_colored_polygon(poly, color)
	target.draw_polyline(arc_pts, _c(&"ink"), 4.5, true)

func _draw_sparkle_stars(target: CanvasItem) -> void:
	for s in stars:
		var wobble = Vector2(sin(time * s.speed + s.phase) * 8.0, cos(time * s.speed * 1.2 + s.phase) * 10.0)
		var parallax = mouse_offset * (s.radius * 0.6)
		var pos = s.base_pos + wobble + parallax
		var rot = sin(time * s.speed + s.phase) * 0.25
		_draw_comic_sparkle(target, pos, s.radius, rot, _c(s.color))

func _draw_comic_sparkle(target: CanvasItem, pos: Vector2, radius: float, rot: float, color: Color) -> void:
	var outer_r = radius
	var inner_r = radius * 0.24
	var pts = PackedVector2Array()
	var shadow_pts = PackedVector2Array()
	var shadow_off = Vector2(4, 4)
	
	for i in range(8):
		var a = rot + float(i) * (TAU / 8.0)
		var r = outer_r if (i % 2 == 0) else inner_r
		var p = pos + Vector2(cos(a), sin(a)) * r
		pts.append(p)
		shadow_pts.append(p + shadow_off)
	
	target.draw_colored_polygon(shadow_pts, _c(&"ink"))
	target.draw_colored_polygon(pts, color)
	
	var outline = pts.duplicate()
	outline.append(pts[0])
	target.draw_polyline(outline, _c(&"ink"), 3.0, true)

func _draw_neo_token(target: CanvasItem) -> void:
	var bob = Vector2(cos(time * 1.1) * 10.0, sin(time * 1.5) * 14.0)
	var parallax = mouse_offset * 25.0
	var pos = token_base_pos + bob + parallax
	var rot = sin(time * 1.2) * 0.16
	var r = 40.0
	var shadow_off = Vector2(6, 6)
	
	# Shadow
	target.draw_circle(pos + shadow_off, r, _c(&"ink"))
	
	# Outer circle NeoCyan
	target.draw_circle(pos, r, _c(&"token_outer"))
	target.draw_arc(pos, r, 0, TAU, 32, _c(&"ink"), 4.0, true)
	
	# Casino notches around edge
	for i in range(8):
		var a1 = rot + float(i) * (TAU / 8.0) - 0.12
		var a2 = rot + float(i) * (TAU / 8.0) + 0.12
		target.draw_arc(pos, r - 2.0, a1, a2, 4, _c(&"ink"), 5.0, true)
	
	# Inner circle HotPink
	target.draw_circle(pos, r * 0.65, _c(&"token_inner"))
	target.draw_arc(pos, r * 0.65, 0, TAU, 24, _c(&"ink"), 3.0, true)
	
	# Center disc AcidYellow
	target.draw_circle(pos, r * 0.32, _c(&"token_center"))
	target.draw_arc(pos, r * 0.32, 0, TAU, 16, _c(&"ink"), 2.5, true)
	
	# Center ink core
	target.draw_circle(pos, r * 0.12, _c(&"ink"))
