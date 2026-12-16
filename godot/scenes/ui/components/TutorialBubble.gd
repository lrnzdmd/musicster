@tool
class_name TutorialBubble
extends PanelContainer

## The speech bubble of a tutorial guide: a title and one or two lines. `say()` pops the bubble and
## types the text in (`TutorialJuice.bubble_pop`, `type_chars_per_second`); the look is the
## `TutorialBubble`, `TutorialBubbleTitle` and `TutorialBubbleText` theme roles. Used by
## `TutorialModal`, and by the in-match tips later.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

const CH_TYPE: StringName = &"bubble_type"

@export_group("Juice override (this node only)")
## Local juice for this node only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Shows a line in the editor. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_title: String = "TUTORIAL_SCREEN_WELCOME_1_TITLE"
@export_multiline var preview_body: String = "TUTORIAL_SCREEN_WELCOME_1_BODY"
@export_tool_button("Say it again", "Play") var _preview_say_button: Callable = _preview_say

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

@onready var _title: Label = %Title
@onready var _body: Label = %Body


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_preview.sync(preview_enabled)


## Shows `title` and `body` (already translated): the bubble pops and the body types in.
func say(title: String, body: String) -> void:
	_title.text = title
	_body.text = body
	var fx: TutorialJuice = JuiceProfile.resolve(juice).tutorial
	pivot_offset = size * 0.5
	Juice.pop(self, fx.bubble_pop)
	Juice.stop(_body, CH_TYPE)
	if fx.type_chars_per_second <= 0.0 or body.is_empty():
		_body.visible_ratio = 1.0
		return
	_body.visible_ratio = 0.0
	var tween: Tween = Juice.begin(_body, CH_TYPE)
	tween.tween_property(_body, ^"visible_ratio", 1.0, body.length() / fx.type_chars_per_second)


## Shows the whole text at once (a click while it types).
func finish_typing() -> void:
	Juice.stop(_body, CH_TYPE)
	_body.visible_ratio = 1.0


func is_typing() -> bool:
	return _body.visible_ratio < 1.0


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_title, preview_body]


func _apply_preview() -> void:
	say(tr(preview_title), tr(preview_body))


func _preview_say() -> void:
	if _preview.allows_action():
		_preview.refresh()
