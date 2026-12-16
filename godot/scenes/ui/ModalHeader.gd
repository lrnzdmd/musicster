@tool
class_name ModalHeader
extends VBoxContainer

## The head of every modal: a small kicker that names the context, the title on a plate
## (the neo card's year-banner treatment) and an optional close button.
##
## The tone picks the family: SETUP (cyan, forms and browsers), ALERT (pink, destructive or
## error), PAUSE (purple, pause and information), MOMENT (yellow, the game talking: guesses,
## podium). Text on pink and purple is cream, on cyan and yellow it is ink, as on the card.
## The matching corner wedges are a CornerMarks node in the modal's shell, not part of this.

signal close_pressed

enum Tone { SETUP, ALERT, PAUSE, MOMENT }

const PLATE_ROLES: Dictionary = {
	Tone.SETUP: &"ModalTitlePlate",
	Tone.ALERT: &"ModalTitlePlateAlert",
	Tone.PAUSE: &"ModalTitlePlatePause",
	Tone.MOMENT: &"ModalTitlePlateMoment",
}

@export var tone: Tone = Tone.SETUP:
	set(value):
		tone = value
		_apply()
@export var title: String = "":
	set(value):
		title = value
		_apply()
@export var kicker: String = "":
	set(value):
		kicker = value
		_apply()
@export var show_close: bool = true:
	set(value):
		show_close = value
		_apply()

@onready var _kicker_label: Label = %Kicker
@onready var _plate: PanelContainer = %TitlePlate
@onready var _title_label: Label = %TitleText
@onready var _close_button: Button = %CloseButton

## The label inside the plate, for scripts and tests that read the title back.
var title_label: Label:
	get:
		return _title_label

func _ready() -> void:
	_close_button.pressed.connect(func() -> void: close_pressed.emit())
	_apply()

func _apply() -> void:
	if not is_node_ready():
		return
	_kicker_label.text = kicker
	_kicker_label.visible = not kicker.is_empty()
	_title_label.text = title
	_plate.theme_type_variation = PLATE_ROLES[tone]
	var light_text: bool = tone == Tone.ALERT or tone == Tone.PAUSE
	_title_label.theme_type_variation = &"ModalTitleLight" if light_text else &"ModalTitle"
	_close_button.visible = show_close
