class_name ConfirmModal
extends BaseModal

## Asks before an action that loses work (deleting a deck, emptying it, closing with unsaved
## changes). The caller gives the (translated) copy and what to do on "yes":
##   ConfirmModal.ask(tr("TITLE"), tr("BODY"), tr("CONFIRM_LABEL"), _do_it)
## Cancelling — the button, ESC or a click on the backdrop — does nothing. `destructive` paints
## the confirm button pink and the header as an alert; otherwise the header is a warning.

## The player confirmed (emitted before the callback runs and the modal closes).
signal confirmed

@onready var header: ModalHeader = %Header
@onready var body_lbl: Label = %BodyLabel
@onready var confirm_btn: Button = %ConfirmButton
@onready var cancel_btn: Button = %CancelButton
@onready var corner_marks: Control = %CornerMarks

var _title: String = ""
var _body: String = ""
var _confirm_label: String = ""
var _destructive: bool = true
var _on_confirm: Callable = Callable()

func _ready() -> void:
	super._ready()
	confirm_btn.pressed.connect(_on_confirm_pressed)
	cancel_btn.pressed.connect(close)
	_apply()

## Sets the content of a modal that is already instantiated (before or after _ready).
func setup(title: String, body: String, confirm_label: String, on_confirm: Callable, destructive: bool = true) -> void:
	_title = title
	_body = body
	_confirm_label = confirm_label
	_on_confirm = on_confirm
	_destructive = destructive
	if is_node_ready():
		_apply()

## Pushes a confirmation on the overlay stack and returns it.
static func ask(title: String, body: String, confirm_label: String, on_confirm: Callable, destructive: bool = true) -> ConfirmModal:
	var modal: ConfirmModal = preload("res://scenes/overlays/ConfirmModal.tscn").instantiate() as ConfirmModal
	modal.setup(title, body, confirm_label, on_confirm, destructive)
	OverlayManager.push_modal(modal)
	return modal

func _apply() -> void:
	header.tone = ModalHeader.Tone.ALERT if _destructive else ModalHeader.Tone.MOMENT
	header.kicker = tr("MODAL_KICKER_WARNING")
	header.title = _title
	corner_marks.theme_type_variation = &"CornerMarksAlert" if _destructive else &"CornerMarksMoment"
	body_lbl.text = _body
	confirm_btn.text = _confirm_label
	confirm_btn.theme_type_variation = &"ActionDanger" if _destructive else &"ActionPrimary"

func _on_confirm_pressed() -> void:
	confirmed.emit()
	if _on_confirm.is_valid():
		_on_confirm.call()
	close()
