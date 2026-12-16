@tool
class_name YearPicker
extends VBoxContainer

## The answer of *Bersaglio*: a big year, a slider with ±1 / ±10 steps and a lock button.
## The player moves the year freely, then locks it; `submitted` carries the locked year.
## Looks come from the theme roles set in the scene. Inert in the editor.

signal submitted(year: int)

## Translation key of the lock button while the year can still move (a correction screen says
## "confirm" rather than "lock").
@export var lock_label: String = "AR_YEAR_LOCK"

var year: int = 1990
## True once the player has moved the year this round: a moved year is an answer even if the
## clock runs out before LOCK (the screen sends it); an untouched one is not.
var moved: bool = false
var _min_year: int = 1950
var _max_year: int = 2025
var _locked: bool = false

@onready var _year_label: Label = %Year
@onready var _slider: HSlider = %Slider
@onready var _lock_button: Button = %LockButton


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_slider.value_changed.connect(func(value: float) -> void:
		moved = true
		_set_year(roundi(value))
	)
	(%Minus10 as Button).pressed.connect(func() -> void: _step(-10))
	(%Minus1 as Button).pressed.connect(func() -> void: _step(-1))
	(%Plus1 as Button).pressed.connect(func() -> void: _step(1))
	(%Plus10 as Button).pressed.connect(func() -> void: _step(10))
	_lock_button.pressed.connect(func() -> void:
		if not _locked:
			submitted.emit(year)
	)


## The years the slider spans, and where it starts (the middle when `start` is 0).
func setup(min_year: int, max_year: int, start: int = 0) -> void:
	_min_year = min_year
	_max_year = maxi(max_year, min_year + 1)
	_slider.min_value = _min_year
	_slider.max_value = _max_year
	_set_year(start if start > 0 else (_min_year + _max_year) / 2)
	moved = false
	set_locked(false)


## Locked: the year can no longer move and the button says so.
func set_locked(locked: bool) -> void:
	_locked = locked
	_slider.editable = not locked
	for button: Button in [%Minus10, %Minus1, %Plus1, %Plus10]:
		(button as Button).disabled = locked
	_lock_button.disabled = locked
	_lock_button.text = tr("AR_YEAR_LOCKED") if locked else tr(lock_label)


## Keyboard play (`AnswerKeys`): the arrows move the year by 1, with Shift by 10 (held keys
## repeat), Enter locks it. True when the key was used.
func handle_key(key: InputEventKey) -> bool:
	if _locked:
		return false
	var step: int = AnswerKeys.horizontal(key)
	if key.keycode == KEY_UP:
		step = 1
	elif key.keycode == KEY_DOWN:
		step = -1
	if step != 0:
		_step(step * (10 if key.shift_pressed else 1))
		return true
	if AnswerKeys.is_confirm(key) and not key.echo:
		submitted.emit(year)
		return true
	return false


func _step(delta: int) -> void:
	if not _locked:
		moved = true
		_set_year(year + delta)


func _set_year(value: int) -> void:
	year = clampi(value, _min_year, _max_year)
	_year_label.text = str(year)
	if not is_equal_approx(_slider.value, float(year)):
		_slider.set_value_no_signal(year)
