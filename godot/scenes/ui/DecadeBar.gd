@tool
class_name DecadeBar
extends Control

## A tiny histogram of a deck's songs per decade (1950s to 2020s), drawn with the theme's ink.
## One column per decade, tallest = the busiest decade. Colours and the label size come from the
## "DecadeBar" theme type. With `show_labels` the decade labels ('50 ... '20) sit under the columns.

const FIRST_DECADE: int = 1950
const LAST_DECADE: int = 2020

@export var show_labels: bool = false:
	set(value):
		show_labels = value
		queue_redraw()

var _counts: Dictionary = {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	if theme_type_variation == &"":
		theme_type_variation = &"DecadeBar"

## `decades` maps a decade start year (1980) to a song count.
func set_data(decades: Dictionary) -> void:
	_counts = decades.duplicate()
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()

func _draw() -> void:
	var columns: int = (LAST_DECADE - FIRST_DECADE) / 10 + 1
	var font: Font = get_theme_default_font()
	var font_size: int = get_theme_font_size(&"font_size")
	var label_h: float = (font.get_height(font_size) + 2.0) if show_labels else 0.0
	var plot_h: float = size.y - label_h
	if plot_h <= 2.0 or size.x <= 0.0:
		return
	var gap: float = 4.0
	var col_w: float = (size.x - gap * (columns - 1)) / columns
	var peak: int = 1
	for decade: Variant in _counts:
		peak = maxi(peak, int(_counts[decade]))
	var bar: Color = get_theme_color(&"bar")
	var dim: Color = get_theme_color(&"bar_dim")
	var label_colour: Color = get_theme_color(&"label")
	for i: int in columns:
		var decade: int = FIRST_DECADE + i * 10
		var count: int = int(_counts.get(decade, 0))
		var x: float = i * (col_w + gap)
		if count > 0:
			var h: float = maxf(3.0, plot_h * float(count) / float(peak))
			draw_rect(Rect2(x, plot_h - h, col_w, h), bar)
		else:
			draw_rect(Rect2(x, plot_h - 3.0, col_w, 3.0), dim)
		if show_labels:
			var text: String = "'%02d" % (decade % 100)
			var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, Vector2(x + (col_w - text_w) * 0.5, size.y - 3.0), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, label_colour)
