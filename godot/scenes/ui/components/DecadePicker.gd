@tool
class_name DecadePicker
extends HFlowContainer

## The answer of *Re della Decade*: one button per decade of the deck. A click answers; the
## reveal marks the right decade and, if it was wrong, the player's own.
## Inert in the editor.

signal chosen(decade: int)

## Room for one decade button.
const BUTTON_SIZE: Vector2 = Vector2(150, 64)

## decade -> its button.
var buttons: Dictionary = {}
## The decade the arrow keys stand on, -1 before the first arrow of the round.
var cursor: int = -1
var _locked: bool = false


## One button per decade, in order. Rebuilt only when the decades change.
func setup(decades: Array[int]) -> void:
	if Engine.is_editor_hint():
		return
	var sorted: Array[int] = decades.duplicate()
	sorted.sort()
	if sorted == _decades():
		set_locked(false)
		return
	for button: Button in buttons.values():
		button.queue_free()
	buttons.clear()
	for decade: int in sorted:
		var button: Button = Button.new()
		button.theme_type_variation = &"Segment"
		button.custom_minimum_size = BUTTON_SIZE
		button.text = tr("AR_DECADE") % (decade % 100)
		button.pressed.connect(func() -> void: chosen.emit(decade))
		add_child(button)
		buttons[decade] = button
	set_locked(false)


## No more clicks (answered, or the reveal); `picked` stays lit. Unlocking forgets the cursor.
func set_locked(locked: bool, picked: int = -1) -> void:
	_locked = locked
	cursor = -1
	for decade: int in buttons:
		_paint(buttons[decade], &"ActionPrimary" if decade == picked else &"Segment", locked, decade == picked)


## Keyboard play (`AnswerKeys`): a number key answers with that decade (1 = the oldest
## button); the arrows move a lit cursor and Enter answers with it. True when the key was used.
func handle_key(key: InputEventKey) -> bool:
	if _locked or buttons.is_empty() or key.echo:
		return false
	var decades: Array[int] = _decades()
	var number: int = AnswerKeys.digit(key)
	if number > 0 and number <= decades.size():
		chosen.emit(decades[number - 1])
		return true
	var step: int = AnswerKeys.horizontal(key)
	if step != 0:
		var at: int = decades.find(cursor)
		at = (0 if step > 0 else decades.size() - 1) if at < 0 else clampi(at + step, 0, decades.size() - 1)
		cursor = decades[at]
		for decade: int in buttons:
			_paint(buttons[decade], &"ActionPrimary" if decade == cursor else &"Segment", false, false)
		return true
	if AnswerKeys.is_confirm(key) and cursor >= 0:
		chosen.emit(cursor)
		return true
	return false


## The reveal: every decade that counted as right in green (two near a decade change,
## `DecadeGameMode.accepted_decades`), a wrong pick of the local player in pink.
func show_answer(right: Array[int], picked: int) -> void:
	for decade: int in buttons:
		var role: StringName = &"Segment"
		if right.has(decade):
			role = &"ActionGo"
		elif decade == picked:
			role = &"ActionDanger"
		_paint(buttons[decade], role, true, role != &"Segment")


## A locked button that must keep its colour is not disabled (that would grey it out): it
## just stops taking the mouse.
func _paint(button: Button, role: StringName, locked: bool, keep_colour: bool) -> void:
	button.theme_type_variation = role
	button.disabled = locked and not keep_colour
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_STOP


func _decades() -> Array[int]:
	var keys: Array[int] = []
	keys.assign(buttons.keys())
	keys.sort()
	return keys
