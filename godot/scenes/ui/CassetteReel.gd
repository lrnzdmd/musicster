@tool
class_name CassetteReel
extends Control

## Spinning 8-tooth cassette hub reel driven by the `CassetteArt` theme variation.


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if theme_type_variation == &"":
		theme_type_variation = &"CassetteArt"
	resized.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - 0.5
	if r <= 2.0:
		return
	var ink: Color = get_theme_color(&"ink", &"CassetteArt")
	var fill_col: Color = get_theme_color(&"reel", &"CassetteArt")
	draw_circle(c, r, ink)
	draw_circle(c, r - 1.6, fill_col)
	for i: int in 8:
		var a: float = float(i) * TAU / 8.0
		var dir: Vector2 = Vector2.from_angle(a)
		draw_line(c + dir * (r - 4.5), c + dir * (r - 1.2), ink, 1.6, true)
