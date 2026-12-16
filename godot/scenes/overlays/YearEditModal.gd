class_name YearEditModal
extends BaseModal

## Corrects the year of one card of the deck being built. iTunes often reports the year of a
## reissue, a remaster or a compilation instead of the original release, and in a timeline game
## a wrong year is a wrong answer. The player sets the year with the `YearPicker` of the answer
## rounds; `year_chosen` carries it (the builder swaps the card for a corrected copy).
##   YearEditModal.edit(card, _on_year_chosen)

signal year_chosen(card: Card, year: int)

## Oldest year the picker offers (the newest is the current one).
const FIRST_YEAR: int = 1920

@onready var header: ModalHeader = %Header
@onready var _song_lbl: Label = %SongLabel
@onready var _hint_lbl: Label = %HintLabel
@onready var _picker: YearPicker = %YearPicker
@onready var _cancel_btn: Button = %CancelButton

var _card: Card = null

func _ready() -> void:
	super._ready()
	header.close_pressed.connect(close)
	_cancel_btn.pressed.connect(close)
	_picker.submitted.connect(_on_submitted)
	_apply()

## Pushes the modal for `card`; `on_chosen(card, year)` runs when the player confirms.
static func edit(card: Card, on_chosen: Callable) -> YearEditModal:
	var modal: YearEditModal = preload("res://scenes/overlays/YearEditModal.tscn").instantiate() as YearEditModal
	modal.setup(card)
	modal.year_chosen.connect(on_chosen)
	OverlayManager.push_modal(modal)
	return modal

func setup(card: Card) -> void:
	_card = card
	if is_node_ready():
		_apply()

func _apply() -> void:
	if _card == null:
		return
	_song_lbl.text = "%s — %s" % [_card.title, _card.artist]
	var tag: String = _card.version_tag()
	_hint_lbl.text = tr("DB_YEAR_HINT_TAG") % [_card.year, tag] if not tag.is_empty() else tr("DB_YEAR_HINT") % _card.year
	var this_year: int = int(Time.get_date_dict_from_system().year)
	_picker.setup(FIRST_YEAR, this_year, clampi(_card.year, FIRST_YEAR, this_year))

func _on_submitted(year: int) -> void:
	SoundManager.play_card_place()
	year_chosen.emit(_card, year)
	close()
