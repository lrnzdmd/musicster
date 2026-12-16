class_name AnswerKeys
extends RefCounted

## Keyboard play of the answer modes (docs/GAME_AUDIT.md §4.2): the number keys pick an option,
## the arrows move, Enter confirms. A screen reads its keys in `_input` (so a button the mouse
## left focused cannot swallow Enter or the arrows first) and asks `key_for` here first: a
## shortcut never fires while a modal is open, while the chat is open or while a text field has
## the focus (the chat line, a hand's notes). ESC is never a shortcut: it stays the modals' and
## the exit confirmation's (`OverlayManager`, `MatchLifecycle`).


## The key press `event` is, when shortcuts may fire on `screen`; null otherwise. `allow_echo`
## lets a held key repeat (the year slider's arrows).
static func key_for(screen: Control, event: InputEvent, chat: ChatBox = null, allow_echo: bool = false) -> InputEventKey:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or (key.echo and not allow_echo) or not screen.is_inside_tree():
		return null
	if key.keycode == KEY_ESCAPE or OverlayManager.is_any_modal_open():
		return null
	if chat != null and chat.is_expanded:
		return null
	var focus: Control = screen.get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return null
	return key


## 1 to 9 for the number keys (main row or keypad), 0 for any other key.
static func digit(key: InputEventKey) -> int:
	if key.keycode >= KEY_1 and key.keycode <= KEY_9:
		return key.keycode - KEY_0
	if key.keycode >= KEY_KP_1 and key.keycode <= KEY_KP_9:
		return key.keycode - KEY_KP_0
	return 0


## Enter, on the main block or the keypad.
static func is_confirm(key: InputEventKey) -> bool:
	return key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER


## -1 for the left arrow, +1 for the right one, 0 otherwise.
static func horizontal(key: InputEventKey) -> int:
	if key.keycode == KEY_LEFT:
		return -1
	if key.keycode == KEY_RIGHT:
		return 1
	return 0
