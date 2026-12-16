@tool
class_name CornerMarks
extends Control

## The neo card's corner wedges, for UI surfaces (modals, the active seat, the phase banner).
##
## Drop it as the last child of a panel, full rect: it draws flat 45-degree triangles in the
## panel's corners, inset from the outline the way the card leaves a cream margin inside its
## ink border (card_neo.gdshader, "wedges"). Colour and size come from the theme
## ("CornerMarks" and its variations: wedge colour, size, inset), so the look stays in
## the theme. A colour that is data rather than design (a player's colour on a seat) is applied
## with self_modulate over a white wedge, like the colour of the bet token.
##
## Which corners carry a wedge is layout, so it is an export. Restraint: two corners at most.

@export var top_right: bool = true:
	set(value):
		top_right = value
		queue_redraw()
@export var bottom_right: bool = false:
	set(value):
		bottom_right = value
		queue_redraw()
@export var bottom_left: bool = true:
	set(value):
		bottom_left = value
		queue_redraw()
@export var top_left: bool = false:
	set(value):
		top_left = value
		queue_redraw()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	if theme_type_variation == &"":
		theme_type_variation = &"CornerMarks"
	resized.connect(queue_redraw)

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()

func _draw() -> void:
	var colour: Color = get_theme_color(&"wedge")
	var s: float = float(get_theme_constant(&"size"))
	var inset: float = float(get_theme_constant(&"inset"))
	var w: float = size.x
	var h: float = size.y
	if s <= 0.0 or w < (s + inset) * 2.0 or h < (s + inset) * 2.0:
		return
	if top_right:
		_tri(colour, Vector2(w - inset, inset), Vector2(w - inset - s, inset), Vector2(w - inset, inset + s))
	if bottom_right:
		_tri(colour, Vector2(w - inset, h - inset), Vector2(w - inset, h - inset - s), Vector2(w - inset - s, h - inset))
	if bottom_left:
		_tri(colour, Vector2(inset, h - inset), Vector2(inset + s, h - inset), Vector2(inset, h - inset - s))
	if top_left:
		_tri(colour, Vector2(inset, inset), Vector2(inset, inset + s), Vector2(inset + s, inset))

func _tri(colour: Color, a: Vector2, b: Vector2, c: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c]), colour)
