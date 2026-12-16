class_name PasswordPromptModal
extends BaseModal

## Asks for the password of a locked room before joining it, from the room list or after an
## invite the host refused with WRONG_PASSWORD:
##   PasswordPromptModal.ask(func(password: String) -> void: NetworkManager.join_lobby(id, password))
## Cancelling — the button, ESC or a click on the backdrop — joins nothing.

@onready var header: ModalHeader = %Header
@onready var password_input: LineEdit = %PasswordInput
@onready var enter_btn: Button = %EnterButton
@onready var cancel_btn: Button = %CancelButton

var _on_submit: Callable = Callable()

func _ready() -> void:
	super._ready()
	header.title = tr("PWD_TITLE")
	header.kicker = tr("MODAL_KICKER_INFO")
	enter_btn.pressed.connect(_submit)
	cancel_btn.pressed.connect(close)
	password_input.text_changed.connect(func(_t: String) -> void: _update_enter_state())
	password_input.text_submitted.connect(func(_t: String) -> void: _submit())
	_update_enter_state()
	password_input.grab_focus()

## Pushes the prompt on the overlay stack; `on_submit` gets the typed password.
static func ask(on_submit: Callable) -> PasswordPromptModal:
	var modal: PasswordPromptModal = preload("res://scenes/overlays/PasswordPromptModal.tscn").instantiate() as PasswordPromptModal
	modal._on_submit = on_submit
	OverlayManager.push_modal(modal)
	return modal

func _update_enter_state() -> void:
	enter_btn.disabled = password_input.text.strip_edges().is_empty()

func _submit() -> void:
	var password: String = password_input.text.strip_edges()
	if password.is_empty():
		return
	close()
	if _on_submit.is_valid():
		_on_submit.call(password)
