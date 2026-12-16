@tool
class_name VerdictMark
extends Control

## The shape that tells a verdict without its colour (docs/GAME_AUDIT.md §4.2, colour-blind
## players): a disc with a tick for right, a cross for wrong. The colour only doubles the shape.
##
## A card wears one over its year banner (`CardUI.show_verdict`), so every mode that marks a card
## right or wrong shows it; the end-of-match recap rows wear one too. It decides nothing: the owner
## calls `show_mark()` / `clear()`. Drawn with lines and circles, no glyph and no emoji, so it is
## the same in every font and language.
##
## Every colour is a theme item of the `VerdictMark` type, declared in both shipped themes. Its
## proportions are the exports below (tunable on each instance). Previewable in the editor
## ("Editor Preview" group, see EditorPreview); with its own preview off it draws only what its
## owner told it, so in a game scene it stays empty until a verdict.

enum Kind { NONE, RIGHT, WRONG }

const THEME_TYPE: StringName = &"VerdictMark"

## Share of the smaller side the disc fills (1 = touches the edges).
@export_range(0.2, 1.0, 0.01) var disc_ratio: float = 0.92
## Width of the disc's outline, as a share of the disc's radius.
@export_range(0.0, 0.5, 0.01) var outline_ratio: float = 0.16
## Width of the tick and of the cross, as a share of the disc's radius.
@export_range(0.05, 0.6, 0.01) var stroke_ratio: float = 0.24
## How far the cross arms reach from the centre, as a share of the disc's radius.
@export_range(0.1, 0.9, 0.01) var cross_reach: float = 0.42

@export_group("Editor Preview")
## Draws a mark in the editor so its look can be tuned. The game never sets a value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_right: bool = true
@export_tool_button("Right / wrong", "Reload") var _preview_flip_button: Callable = _preview_flip

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
var _kind: Kind = Kind.NONE


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	resized.connect(_on_resized)
	_on_resized()
	_preview.sync(preview_enabled)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _kind != Kind.NONE:
		queue_redraw()


## Shows the tick (`is_right`) or the cross.
func show_mark(is_right: bool) -> void:
	_kind = Kind.RIGHT if is_right else Kind.WRONG
	queue_redraw()


## Draws nothing again (a reused card, a new turn).
func clear() -> void:
	if _kind != Kind.NONE:
		_kind = Kind.NONE
		queue_redraw()


func kind() -> Kind:
	return _kind


func _on_resized() -> void:
	pivot_offset = size * 0.5


func _draw() -> void:
	if _kind == Kind.NONE:
		return
	var radius: float = minf(size.x, size.y) * 0.5 * disc_ratio
	if radius <= 0.0:
		return
	var centre: Vector2 = size * 0.5
	var right: bool = _kind == Kind.RIGHT
	var outline_width: float = radius * outline_ratio
	draw_circle(centre, radius, get_theme_color(&"outline", THEME_TYPE))
	draw_circle(centre, maxf(radius - outline_width, 0.0), get_theme_color(&"ok_fill" if right else &"ko_fill", THEME_TYPE))
	var glyph: Color = get_theme_color(&"glyph", THEME_TYPE)
	var stroke: float = maxf(radius * stroke_ratio, 1.0)
	if right:
		var tick := PackedVector2Array([
			centre + Vector2(-0.45, 0.02) * radius,
			centre + Vector2(-0.12, 0.34) * radius,
			centre + Vector2(0.46, -0.32) * radius,
		])
		draw_polyline(tick, glyph, stroke, true)
	else:
		var reach: float = radius * cross_reach
		draw_line(centre + Vector2(-reach, -reach), centre + Vector2(reach, reach), glyph, stroke, true)
		draw_line(centre + Vector2(-reach, reach), centre + Vector2(reach, -reach), glyph, stroke, true)


# --- Editor preview ------------------------------------------------------------------------

func _preview_values() -> Array:
	return [preview_right, disc_ratio, outline_ratio, stroke_ratio, cross_reach]


func _apply_preview() -> void:
	show_mark(preview_right)


func _preview_flip() -> void:
	if not _preview.allows_action():
		return
	preview_right = not preview_right
	_preview.refresh()
