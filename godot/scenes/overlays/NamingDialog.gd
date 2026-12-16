class_name NamingDialog
extends BaseModal

## The active player claims the song's title and artist (and, in EXPERT, its exact year). While
## it is open the clock is stopped for everyone, for at most a few seconds (`NamingController`),
## and the dialog says so.
##
## ESC, CANCEL and the backdrop never just pop it: every way out goes through `cancelled` so the
## controller can lift the pause. A backdrop click is ignored for the same reason. When the host
## closes the field (the pause ran out) the controller reads `typed()` instead.

## `year` is 0 when the dialog does not ask for it or nothing valid was typed.
signal naming_submitted(title: String, artist: String, year: int)
signal cancelled

@onready var stake_text: Label = %StakeText
@onready var pause_text: Label = %PauseText
@onready var title_input: LineEdit = %TitleInput
@onready var artist_input: LineEdit = %ArtistInput
@onready var year_label: Label = %YearLabel
@onready var year_input: LineEdit = %YearInput
@onready var submit_btn: Button = %SubmitButton
@onready var cancel_btn: Button = %CancelButton

var _asks_year: bool = false
var _required: bool = false

func _ready() -> void:
	close_on_backdrop = false
	super._ready()
	submit_btn.pressed.connect(_on_submit)
	cancel_btn.pressed.connect(_on_cancel)
	for input: LineEdit in [title_input, artist_input, year_input]:
		input.text_changed.connect(func(_t: String) -> void: _update_submit_state())
	title_input.text_submitted.connect(func(_t: String) -> void: artist_input.grab_focus())
	artist_input.text_submitted.connect(func(_t: String) -> void:
		if _asks_year:
			year_input.grab_focus()
		else:
			_on_submit()
	)
	year_input.text_submitted.connect(func(_t: String) -> void: _on_submit())
	_update_stake()
	_update_submit_state()

## `asks_year`: a third field for the exact year (EXPERT). `required`: naming is what keeps the
## card (PRO, EXPERT), not a bonus. `pause_seconds`: how long the clock stays stopped (0 = say
## nothing about how long).
func open(asks_year: bool = false, required: bool = false, pause_seconds: int = 0) -> void:
	_asks_year = asks_year
	_required = required
	title_input.text = ""
	artist_input.text = ""
	year_input.text = ""
	year_label.visible = asks_year
	year_input.visible = asks_year
	pause_text.text = tr("NAMING_PAUSE_CHIP_SECONDS") % pause_seconds if pause_seconds > 0 else tr("NAMING_PAUSE_CHIP")
	_update_stake()
	_update_submit_state()
	title_input.grab_focus()

## The stake chip reads the reward of the rules in force: it is a rule (0 to 3), not a constant.
func _update_stake() -> void:
	var reward: int = GameRules.active_mode.naming_reward_tokens if GameRules.active_mode != null else 1
	if _required:
		stake_text.text = tr("NAMING_STAKE_REQUIRED")
	elif reward <= 0:
		stake_text.text = tr("NAMING_STAKE_NONE")
	elif reward == 1:
		stake_text.text = tr("NAMING_STAKE_ONE")
	else:
		stake_text.text = tr("NAMING_STAKE_MANY") % reward

## The typed year, or 0 when it is not a plausible year.
func _year() -> int:
	var text: String = year_input.text.strip_edges()
	return int(text) if text.is_valid_int() and int(text) >= 1000 and int(text) <= 2999 else 0

## What is in the fields right now: [title, artist, year].
func typed() -> Array:
	return [title_input.text.strip_edges(), artist_input.text.strip_edges(), _year() if _asks_year else 0]

func _is_complete() -> bool:
	return not title_input.text.strip_edges().is_empty() and not artist_input.text.strip_edges().is_empty() \
		and (not _asks_year or _year() > 0)

func _update_submit_state() -> void:
	submit_btn.disabled = not _is_complete()

func _on_submit() -> void:
	if not _is_complete():
		return
	var answer: Array = typed()
	naming_submitted.emit(answer[0], answer[1], answer[2])
	close()

func _on_cancel() -> void:
	cancelled.emit()
	close()

func on_esc() -> void:
	_on_cancel()
