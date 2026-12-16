@tool
class_name ScrewMarks
extends Control

## Four slotted screws in the corners of a device body (the cassette deck), like the screws on the
## back of the neo card. Screws mean "this is a physical object", so they only go on device bodies,
## never on plain panels. Colours, inset and radius come from the "ScrewMarks" theme type; the slot
## angle is varied per screw by a fixed pattern, so the screws look hand-turned but never flicker.

const SLOT_ANGLES: Array[float] = [0.5, -0.4, 0.2, 0.9]

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	if theme_type_variation == &"":
		theme_type_variation = &"ScrewMarks"
	resized.connect(queue_redraw)

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()

func _draw() -> void:
	var inset: float = float(get_theme_constant(&"inset"))
	var radius: float = float(get_theme_constant(&"radius"))
	var screw: Color = get_theme_color(&"screw")
	var ink: Color = get_theme_color(&"ink")
	if size.x < (inset + radius) * 2.0 or size.y < (inset + radius) * 2.0:
		return
	var corners: Array[Vector2] = [
		Vector2(inset + radius, inset + radius),
		Vector2(size.x - inset - radius, inset + radius),
		Vector2(inset + radius, size.y - inset - radius),
		Vector2(size.x - inset - radius, size.y - inset - radius),
	]
	for i: int in corners.size():
		var centre: Vector2 = corners[i]
		draw_circle(centre, radius, ink)
		draw_circle(centre, radius - 1.5, screw)
		var slot: Vector2 = Vector2.from_angle(SLOT_ANGLES[i]) * (radius - 2.0)
		draw_line(centre - slot, centre + slot, ink, 1.5)
