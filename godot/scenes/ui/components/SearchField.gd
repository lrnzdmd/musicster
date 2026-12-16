@tool
class_name SearchField
extends LineEdit

## A search box that emits search_changed once the player stops typing.
##
## Every keystroke restarts a short timer; `search_changed` fires when it runs out, so the
## owner filters a long list once per pause instead of once per letter. With `debounce_sec`
## at 0 the signal is immediate. Inert in the editor.

## Emitted `debounce_sec` after the last edit, with the text as it is then.
signal search_changed(text: String)

## Quiet time after the last keystroke before `search_changed` fires; 0 means no delay.
@export_range(0.0, 2.0, 0.05, "suffix:s") var debounce_sec: float = 0.2

var _timer: Timer


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_debounce_timeout)
	add_child(_timer, false, Node.INTERNAL_MODE_FRONT)
	text_changed.connect(_on_text_changed)


## Empties the box and reports the empty search right away (the "clear" buttons use this).
func clear_search() -> void:
	text = ""
	_timer.stop()
	search_changed.emit("")


func _on_text_changed(new_text: String) -> void:
	if debounce_sec <= 0.0:
		_timer.stop()
		search_changed.emit(new_text)
		return
	_timer.start(debounce_sec)


func _on_debounce_timeout() -> void:
	search_changed.emit(text)
