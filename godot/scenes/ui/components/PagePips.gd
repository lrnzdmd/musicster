@tool
class_name PagePips
extends HBoxContainer

## Which page of a short sequence is open (the tutorial): one note glyph per page, the current one
## lit and popped, the others dimmed. The pips are generated here, not saved in the scene, and wear
## the `TutorialPip` theme role. The pop and the dim are `TutorialJuice.pip_pop` / `pip_dim_alpha`.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

## Juice channel of the pop on the lit pip.
const CH_POP: StringName = &"page_pip_pop"
const THEME_ROLE: StringName = &"TutorialPip"

## The glyph of each pip (a musical note, never a card suit).
@export var glyph: String = "♪":
	set(value):
		glyph = value
		for pip: Label in _pips:
			pip.text = glyph

@export_group("Juice override (this node only)")
## Local juice for this node only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Shows some pips in the editor. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export_range(1, 12) var preview_count: int = 4
@export_range(0, 11) var preview_current: int = 1

var _pips: Array[Label] = []
var _current: int = -1
var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_preview.sync(preview_enabled)


## `count` pips, page `current` (0-based) lit; the lit one pops when it changes.
func show_page(current: int, count: int) -> void:
	if count != _pips.size():
		_rebuild(count)
		_current = -1
	var fx: TutorialJuice = JuiceProfile.resolve(juice).tutorial
	for index: int in _pips.size():
		_pips[index].modulate.a = 1.0 if index == current else fx.pip_dim_alpha
	if current != _current and current >= 0 and current < _pips.size():
		var pip: Label = _pips[current]
		pip.pivot_offset = pip.size * 0.5
		Juice.pop(pip, fx.pip_pop, Vector2.ONE, CH_POP)
	_current = current


func _rebuild(count: int) -> void:
	for pip: Label in _pips:
		pip.queue_free()
	_pips.clear()
	for index: int in count:
		var pip := Label.new()
		pip.theme_type_variation = THEME_ROLE
		pip.text = glyph
		add_child(pip)
		_pips.append(pip)


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_count, preview_current, glyph]


func _apply_preview() -> void:
	show_page(clampi(preview_current, 0, preview_count - 1), preview_count)
