class_name MessageModal
extends BaseModal

## Generic message modal: an event ("the host disconnected") or a problem the player can fix
## ("not enough opponents"). The caller provides the (translated) copy and the kind:
##   MessageModal.show_message(tr("TITLE"), tr("BODY"), MessageModal.Kind.WARNING)
## An optional action adds a second button next to "HO CAPITO" (a fix, e.g. "ADD A BOT"):
##   MessageModal.show_message(t, b, Kind.WARNING, {"label": tr("X"), "callback": _fix})

## What the message is. The kind picks the header colour and the kicker:
## INFO is purple, WARNING (a validation problem with a fix) yellow, ERROR (an event that
## went wrong) pink.
enum Kind { INFO, WARNING, ERROR }

const KIND_TONE: Dictionary = {
	Kind.INFO: ModalHeader.Tone.PAUSE,
	Kind.WARNING: ModalHeader.Tone.MOMENT,
	Kind.ERROR: ModalHeader.Tone.ALERT,
}
const KIND_MARKS: Dictionary = {
	Kind.INFO: &"CornerMarksPause",
	Kind.WARNING: &"CornerMarksMoment",
	Kind.ERROR: &"CornerMarksAlert",
}
const KIND_KICKER: Dictionary = {
	Kind.INFO: "MODAL_KICKER_INFO",
	Kind.WARNING: "MODAL_KICKER_WARNING",
	Kind.ERROR: "MODAL_KICKER_ERROR",
}

@onready var header: ModalHeader = %Header
@onready var title_lbl: Label = header.title_label
@onready var body_lbl: Label = %BodyLabel
@onready var ok_btn: Button = %OkButton
@onready var action_btn: Button = %ActionButton
@onready var corner_marks: Control = %CornerMarks

var _title: String = ""
var _body: String = ""
var _kind: Kind = Kind.ERROR
var _action: Dictionary = {}

func _ready() -> void:
	super._ready()
	ok_btn.pressed.connect(close)
	action_btn.pressed.connect(_on_action_pressed)
	_apply()
	match _kind:
		Kind.ERROR:
			SoundManager.play("alert_error")
		Kind.WARNING:
			SoundManager.play("alert_warning")

## Sets the content of a modal that is already instantiated (before or after _ready).
func setup(title: String, body: String, kind: Kind = Kind.ERROR, action: Dictionary = {}) -> void:
	_title = title
	_body = body
	_kind = kind
	_action = action
	if is_node_ready():
		_apply()

static func show_message(title: String, body: String, kind: Kind = Kind.ERROR, action: Dictionary = {}) -> void:
	var modal: MessageModal = preload("res://scenes/overlays/MessageModal.tscn").instantiate() as MessageModal
	modal.setup(title, body, kind, action)
	OverlayManager.push_modal(modal)

func _apply() -> void:
	header.tone = KIND_TONE[_kind]
	header.kicker = tr(KIND_KICKER[_kind])
	header.title = _title
	corner_marks.theme_type_variation = KIND_MARKS[_kind]
	body_lbl.text = _body
	var has_action: bool = not _action.is_empty()
	action_btn.visible = has_action
	if has_action:
		action_btn.text = str(_action.get("label", ""))
		# The fix is the commit; acknowledging is the quiet choice next to it.
		ok_btn.theme_type_variation = &"ActionSecondary"
	else:
		ok_btn.theme_type_variation = &"ActionPrimary"

func _on_action_pressed() -> void:
	var callback: Callable = _action.get("callback", Callable())
	if callback.is_valid():
		callback.call()
	close()
