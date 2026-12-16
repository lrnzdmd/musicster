@tool
extends PanelContainer

# CassetteProfile.gd
# Vintage Pop Fanzine Musicassette profile with animated spools & DrawNeoToken.
# Every colour is a `profile_*` item of the `CassetteArt` theme type (both shipped themes).

const THEME_TYPE: StringName = &"CassetteArt"

var spool_angle: float = 0.0

@onready var player_name_input: LineEdit = get_node_or_null("MarginContainer/LabelPanel/PlayerNameInput")
@onready var pronto_sticker: Control = get_node_or_null("../ProntoSticker")

func _process(delta: float) -> void:
	spool_angle += delta * 1.5
	queue_redraw()

func _ink() -> Color:
	return get_theme_color(&"profile_ink", THEME_TYPE)

func _draw() -> void:
	var w = size.x
	var h = size.y

	# 1. Four Cross Screws at corners
	var screw_margin = 10.0
	_draw_screw(Vector2(screw_margin, screw_margin))
	_draw_screw(Vector2(w - screw_margin, screw_margin))
	_draw_screw(Vector2(screw_margin, h - screw_margin))
	_draw_screw(Vector2(w - screw_margin, h - screw_margin))

	# 2. Dark Acrylic Tape Compartment (lower center)
	var comp_w = 200.0
	var comp_h = 36.0
	var comp_x = (w - comp_w) * 0.5
	var comp_y = h - comp_h - 9.0
	var comp_rect = Rect2(comp_x, comp_y, comp_w, comp_h)

	# Compartment shadow & background
	draw_rect(comp_rect, get_theme_color(&"profile_compartment", THEME_TYPE))
	draw_rect(comp_rect, _ink(), false, 2.5)

	# Tape ribbon connecting spools
	var spool_left_center = Vector2(comp_x + 36.0, comp_y + comp_h * 0.5)
	var spool_right_center = Vector2(comp_x + comp_w - 36.0, comp_y + comp_h * 0.5)
	draw_line(spool_left_center + Vector2(0, 4), spool_right_center + Vector2(0, 4), get_theme_color(&"profile_tape", THEME_TYPE), 6.0)

	# Left Spool (White vintage toothed cog)
	_draw_spool_cog(spool_left_center, spool_angle)

	# Right Spool (Embedded DrawNeoToken!)
	_draw_embedded_neo_token(spool_right_center, spool_angle * 1.2)

func _draw_screw(pos: Vector2) -> void:
	var ink: Color = _ink()
	draw_circle(pos, 5.0, get_theme_color(&"profile_screw", THEME_TYPE))
	draw_arc(pos, 5.0, 0, TAU, 16, ink, 1.5, true)
	draw_line(pos + Vector2(-3, 0), pos + Vector2(3, 0), ink, 1.5)
	draw_line(pos + Vector2(0, -3), pos + Vector2(0, 3), ink, 1.5)

func _draw_spool_cog(center: Vector2, angle: float) -> void:
	var ink: Color = _ink()
	var r = 12.0
	draw_circle(center, r, get_theme_color(&"profile_spool", THEME_TYPE))
	draw_arc(center, r, 0, TAU, 20, ink, 2.0, true)
	# Spool teeth (6 teeth)
	for i in range(6):
		var a = angle + float(i) * (TAU / 6.0)
		var p1 = center + Vector2(cos(a), sin(a)) * (r * 0.4)
		var p2 = center + Vector2(cos(a), sin(a)) * (r * 0.95)
		draw_line(p1, p2, ink, 2.0)
	# Center dark hole
	draw_circle(center, 4.5, get_theme_color(&"profile_compartment", THEME_TYPE))
	draw_arc(center, 4.5, 0, TAU, 12, ink, 1.5, true)

func _draw_embedded_neo_token(center: Vector2, angle: float) -> void:
	var ink: Color = _ink()
	var r = 13.0
	# Outer NeoCyan disc
	draw_circle(center, r, get_theme_color(&"profile_token_outer", THEME_TYPE))
	draw_arc(center, r, 0, TAU, 20, ink, 2.0, true)
	# Casino notches
	for i in range(6):
		var a1 = angle + float(i) * (TAU / 6.0) - 0.15
		var a2 = angle + float(i) * (TAU / 6.0) + 0.15
		draw_arc(center, r - 1.0, a1, a2, 3, ink, 2.5, true)
	# Inner HotPink disc
	draw_circle(center, r * 0.6, get_theme_color(&"profile_token_mid", THEME_TYPE))
	draw_arc(center, r * 0.6, 0, TAU, 16, ink, 1.5, true)
	# Center AcidYellow core
	draw_circle(center, r * 0.3, get_theme_color(&"profile_token_core", THEME_TYPE))
	draw_arc(center, r * 0.3, 0, TAU, 12, ink, 1.2, true)
