@tool
class_name SettingRow
extends HBoxContainer

## One setting: label (+ optional hint), control (slider, "- value +" stepper or toggle), value
## label and a "changed" dot that lights up when the value differs from its default.
##
## `kind` picks the control; the rest of the row is the same for all of them, so the rows of the
## rules and settings modals cannot drift apart. The control is a direct child of the row, which
## keeps `control.get_parent()` the thing to hide when the whole setting does not apply.
##
## Every number is a float (a toggle is 0.0 / 1.0, see `checked`). `value` clamps to
## [min_value, max_value] and snaps to `step`, like a Range; `set_value_no_signal` loads a value
## without a `value_changed` (loading is not a change by the player).
##
## The row only reads its own exports and never touches an autoload, so it renders in the editor
## (label, value, dot) and in the showcase without a running game. Sound and persistence are
## the owner's job: connect `value_changed`.

## Emitted when the player (or `value =`) changes the value; not by `set_value_no_signal`.
signal value_changed(value: float)

enum Kind {
	SLIDER, ## HSlider + value label, for wide ranges
	STEPPER, ## "- value +", for small integer ranges where a slider is imprecise
	TOGGLE, ## CheckButton; value is 0.0 or 1.0
}

@export var kind: Kind = Kind.SLIDER:
	set(new_kind):
		kind = new_kind
		_refresh()

@export_group("Texts")
@export var label_text: String = "":
	set(new_text):
		label_text = new_text
		_refresh()
@export_multiline var hint_text: String = "":
	set(new_text):
		hint_text = new_text
		_refresh()
## Appended to the number by the default format ("%" shows 80 as "80%").
@export var suffix: String = "":
	set(new_suffix):
		suffix = new_suffix
		_refresh()

@export_group("Range")
@export var min_value: float = 0.0:
	set(new_min):
		min_value = new_min
		_refresh()
@export var max_value: float = 100.0:
	set(new_max):
		max_value = new_max
		_refresh()
@export var step: float = 1.0:
	set(new_step):
		step = new_step
		_refresh()
@export var value: float = 0.0:
	set(new_value):
		set_value(new_value)
	get:
		return _value

@export_group("State")
@export var editable: bool = true:
	set(new_editable):
		editable = new_editable
		_refresh()
## Lit when the value differs from the setting's default; the owner decides when.
@export var modified: bool = false:
	set(new_modified):
		modified = new_modified
		_refresh()

@export_group("Layout")
## True: the label column takes the spare width and the control keeps its size (rules modal).
## False: the control takes the spare width and the label column keeps `label_min_width`.
@export var label_expands: bool = true:
	set(new_expands):
		label_expands = new_expands
		_refresh()
@export var label_min_width: float = 0.0:
	set(new_width):
		label_min_width = new_width
		_refresh()
@export var slider_min_width: float = 196.0:
	set(new_width):
		slider_min_width = new_width
		_refresh()
@export var value_min_width: float = 56.0:
	set(new_width):
		value_min_width = new_width
		_refresh()
## Theme variation of the slider's value label (the theme decides how it looks).
@export var value_variation: StringName = &"LabelSubheading":
	set(new_variation):
		value_variation = new_variation
		_refresh()
@export var show_changed_dot: bool = true:
	set(new_show):
		show_changed_dot = new_show
		_refresh()

## Turns the number into the text of the value label; empty means `str(int(value)) + suffix`.
var format: Callable = Callable():
	set(new_format):
		format = new_format
		_refresh()

var _value: float = 0.0
## True while the row pushes its own state into the slider, so the slider's echo is ignored.
var _syncing: bool = false

@onready var _text_column: VBoxContainer = %TextColumn
@onready var _label: Label = %Label
@onready var _hint: Label = %Hint
@onready var _slider: HSlider = %Slider
@onready var _stepper: HBoxContainer = %Stepper
@onready var _minus: Button = %Minus
@onready var _plus: Button = %Plus
@onready var _step_value: Label = %StepValue
@onready var _check: CheckButton = %Check
@onready var _value_label: Label = %ValueLabel
@onready var _dot_slot: Control = %DotSlot
@onready var _dot: Panel = %Dot

func _ready() -> void:
	_value = _clamped(_value)
	_slider.value_changed.connect(_on_slider_value_changed)
	_minus.pressed.connect(func() -> void: set_value(_value - step))
	_plus.pressed.connect(func() -> void: set_value(_value + step))
	_check.toggled.connect(func(pressed: bool) -> void: set_value(1.0 if pressed else 0.0))
	_refresh()

# --- Public API -------------------------------------------------------------------------------

## The interactive widget, a direct child of the row: the HSlider, the stepper box or the
## CheckButton, depending on `kind`.
var control: Control:
	get:
		if not is_node_ready():
			return null
		match kind:
			Kind.STEPPER:
				return _stepper
			Kind.TOGGLE:
				return _check
		return _slider

## Toggle rows: the value as a bool.
var checked: bool:
	get:
		return _value > 0.5
	set(new_checked):
		set_value(1.0 if new_checked else 0.0)

func set_value(new_value: float) -> void:
	if not is_node_ready():
		_value = new_value # clamped in _ready, once min/max/step have all been loaded
		return
	var clamped: float = _clamped(new_value)
	if is_equal_approx(clamped, _value):
		_refresh() # a clamped-back slider drag still has to snap the control back
		return
	_value = clamped
	_refresh()
	SfxCatalog.play_in_game(&"setting_toggle" if kind == Kind.TOGGLE else &"setting_slide")
	value_changed.emit(_value)

## Loads a value without `value_changed`; the control and the value label follow.
func set_value_no_signal(new_value: float) -> void:
	_value = _clamped(new_value) if is_node_ready() else new_value
	_refresh()

# --- Internals --------------------------------------------------------------------------------

func _clamped(raw: float) -> float:
	if kind == Kind.TOGGLE:
		return 1.0 if raw > 0.5 else 0.0
	# Snapped from min_value, like a Range, so a 50..95 range by 5 steps 50, 55, 60...
	var snapped_value: float = min_value + snappedf(raw - min_value, step) if step > 0.0 else raw
	return clampf(snapped_value, min_value, max_value)

func _value_text() -> String:
	if format.is_valid():
		return str(format.call(_value))
	return str(int(_value)) + suffix

func _on_slider_value_changed(new_value: float) -> void:
	if not _syncing:
		set_value(new_value)

## Pushes every export and the current value into the nodes of the scene.
func _refresh() -> void:
	if not is_node_ready():
		return
	_value = _clamped(_value) # a narrowed range pulls the value in
	_syncing = true

	_label.text = label_text
	_hint.text = hint_text
	_hint.visible = not hint_text.is_empty()
	_text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL if label_expands else Control.SIZE_FILL
	_text_column.custom_minimum_size.x = label_min_width

	_slider.visible = kind == Kind.SLIDER
	_value_label.visible = kind == Kind.SLIDER
	_stepper.visible = kind == Kind.STEPPER
	_check.visible = kind == Kind.TOGGLE

	_slider.step = step
	_slider.min_value = min_value
	_slider.max_value = max_value
	_slider.set_value_no_signal(_value)
	_slider.editable = editable
	_slider.custom_minimum_size.x = slider_min_width
	_slider.size_flags_horizontal = Control.SIZE_FILL if label_expands else Control.SIZE_EXPAND_FILL

	_value_label.theme_type_variation = value_variation
	_value_label.custom_minimum_size.x = value_min_width
	_value_label.text = _value_text()

	_step_value.text = _value_text()
	_minus.disabled = not editable or _value <= min_value
	_plus.disabled = not editable or _value >= max_value

	_check.set_pressed_no_signal(_value > 0.5)
	_check.disabled = not editable

	_dot_slot.visible = show_changed_dot
	_dot.modulate.a = 1.0 if modified else 0.0

	_syncing = false
