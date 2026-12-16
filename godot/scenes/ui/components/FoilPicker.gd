@tool
class_name FoilPicker
extends VBoxContainer

## The foil of the card shown in the deck view: ◀ PATTERN ▶ steps through "NESSUNO" and the
## unlocked foil patterns (`FoilUnlocks`), and every step is the choice (`pattern_chosen`), so the
## preview card shows it at once. Above, how many foils the deck has out of its limit; below, why
## a new foil is refused once the limit is reached. It decides nothing: `DeckViewModal` asks the
## `FoilCollection` and tells it what to show. Inert in the editor.

## The player stepped to `pattern` (-1 = no foil).
signal pattern_chosen(pattern: int)

@onready var _count_label: Label = %CountLabel
@onready var _prev_btn: Button = %PrevButton
@onready var _next_btn: Button = %NextButton
@onready var _name_label: Label = %PatternName
@onready var _hint: Label = %LimitHint

## What the arrows step through: -1 ("NESSUNO") then the unlocked patterns.
var _steps: Array[int] = [-1]
var _current: int = -1


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_prev_btn.pressed.connect(step.bind(-1))
	_next_btn.pressed.connect(step.bind(1))


## The title of a foil pattern, translated ("Arcobaleno").
static func pattern_title(pattern: int) -> String:
	return TranslationServer.translate("FOIL_PATTERN_%d" % pattern) if pattern >= 0 else TranslationServer.translate("FOIL_NONE")


## Shows the card's foil: `current` its pattern (-1 none), `unlocked` the patterns it may wear,
## `can_choose` false when a new foil would pass the limit (`used` of `limit` in the deck).
func show_choice(current: int, unlocked: Array[int], can_choose: bool, used: int, limit: int) -> void:
	if not is_node_ready():
		return
	_steps = [-1]
	for pattern: int in unlocked:
		_steps.append(pattern)
	_current = current
	_count_label.text = tr("FOIL_COUNT") % [used, limit]
	_name_label.text = pattern_title(current).to_upper()
	var locked_out: bool = not can_choose and current < 0
	_prev_btn.disabled = locked_out or _steps.size() < 2
	_next_btn.disabled = locked_out or _steps.size() < 2
	_hint.text = tr("FOIL_LIMIT_HINT") % limit if locked_out else ""
	_hint.visible = locked_out


## Steps to the previous (-1) or next (+1) choice and reports it.
func step(direction: int) -> void:
	if not is_node_ready() or _prev_btn.disabled or _steps.size() < 2:
		return
	var index: int = maxi(_steps.find(_current), 0)
	pattern_chosen.emit(_steps[posmod(index + direction, _steps.size())])
