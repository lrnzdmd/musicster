@tool
class_name VinylMark
extends Control

## A small vinyl record, the card back's motif, for the places where something is loading or
## waiting for content (an empty deck list, tracks being fetched). It is not decoration: it only
## appears where the game would otherwise show a bare sentence.
##
## Colours come from the "VinylMark" theme type (disc, groove, label, hole), so the look stays in
## the theme. `spinning` turns it slowly; leave it off for a static empty state.

@export var spinning: bool = false:
	set(value):
		spinning = value
		set_process(spinning and not Engine.is_editor_hint())

const SPIN_SPEED: float = 1.6

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	if theme_type_variation == &"":
		theme_type_variation = &"VinylMark"
	resized.connect(_update_pivot)
	_update_pivot()
	set_process(spinning and not Engine.is_editor_hint())

func _process(delta: float) -> void:
	rotation += delta * SPIN_SPEED

func _update_pivot() -> void:
	pivot_offset = size * 0.5

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()

func _draw() -> void:
	var radius: float = minf(size.x, size.y) * 0.5
	if radius <= 2.0:
		return
	var centre: Vector2 = size * 0.5
	draw_circle(centre, radius, get_theme_color(&"disc"))
	var groove: Color = get_theme_color(&"groove")
	for step: float in [0.82, 0.68, 0.54]:
		draw_arc(centre, radius * step, 0.0, TAU, 48, groove, 1.5)
	draw_circle(centre, radius * 0.32, get_theme_color(&"label"))
	draw_circle(centre, radius * 0.07, get_theme_color(&"hole"))
