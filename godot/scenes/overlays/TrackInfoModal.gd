class_name TrackInfoModal
extends BaseModal

## Lets the player write the title, artist and year of one of their own files that MusicBrainz
## did not recognise (`Card.info_editable`): a voice memo, a demo, a song the database does not
## have. A song MusicBrainz found never reaches this modal. The year is the `YearPicker` of the
## year correction; its button confirms everything. `info_chosen` carries the three values (the
## builder swaps the card for `Card.with_info`, which a rescan of the file keeps).
##   TrackInfoModal.edit(card, _on_info_chosen)

signal info_chosen(card: Card, artist: String, title: String, year: int)

const FIRST_YEAR: int = YearEditModal.FIRST_YEAR

@onready var header: ModalHeader = %Header
@onready var _file_lbl: Label = %FileLabel
@onready var _hint_lbl: Label = %HintLabel
@onready var _title_edit: LineEdit = %TitleEdit
@onready var _artist_edit: LineEdit = %ArtistEdit
@onready var _picker: YearPicker = %YearPicker
@onready var _cancel_btn: Button = %CancelButton

var _card: Card = null


func _ready() -> void:
	super._ready()
	header.close_pressed.connect(close)
	_cancel_btn.pressed.connect(close)
	_picker.submitted.connect(_on_submitted)
	_apply()


## Pushes the modal for the local `card`; `on_chosen(card, artist, title, year)` runs on confirm.
static func edit(card: Card, on_chosen: Callable) -> TrackInfoModal:
	var modal: TrackInfoModal = preload("res://scenes/overlays/TrackInfoModal.tscn").instantiate() as TrackInfoModal
	modal.setup(card)
	modal.info_chosen.connect(on_chosen)
	OverlayManager.push_modal(modal)
	return modal


func setup(card: Card) -> void:
	_card = card
	if is_node_ready():
		_apply()


func _apply() -> void:
	if _card == null:
		return
	_file_lbl.text = tr("DB_INFO_FILE") % _card.local_path.get_file()
	_hint_lbl.text = tr("DB_INFO_HINT")
	_title_edit.text = _card.title
	_artist_edit.text = _card.artist
	var this_year: int = int(Time.get_date_dict_from_system().year)
	_picker.setup(FIRST_YEAR, this_year, clampi(_card.year, FIRST_YEAR, this_year) if _card.year > 0 else this_year)
	_title_edit.grab_focus.call_deferred()


func _on_submitted(year: int) -> void:
	var title: String = _title_edit.text.strip_edges()
	var artist: String = _artist_edit.text.strip_edges()
	if title.is_empty() or artist.is_empty():
		SoundManager.play_failure()
		_hint_lbl.text = tr("DB_INFO_MISSING_FIELDS")
		return
	SoundManager.play_card_place()
	info_chosen.emit(_card, artist, title, year)
	close()
