class_name RandomDeckModal
extends BaseModal

## Sets up a balanced random selection from the song library for the deck builder: how many
## cards, which decades, and whether they replace the deck or are added to it. The selection
## is spread evenly across the chosen decades (`SongLibrary.get_random_balanced_selection`).
##   RandomDeckModal.open(draft_keys, _on_generated)
## `generated` carries the cards and the mode; the builder applies them as one undo step.

signal generated(cards: Array[Card], replace: bool)

## Deck sizes offered, in cards (each one is a chip of the scene, in this order).
const SIZES: Array[int] = [25, 50, 100, 150, 200, 300]
## Size picked when the modal opens.
const DEFAULT_SIZE: int = 100

@onready var header: ModalHeader = %Header
@onready var _sizes_box: HBoxContainer = %SizesBox
@onready var _size_hint: Label = %SizeHint
@onready var _decades: DecadeChips = %Decades
@onready var _all_btn: Button = %AllDecadesBtn
@onready var _none_btn: Button = %NoDecadesBtn
@onready var _replace_btn: Button = %ReplaceBtn
@onready var _add_btn: Button = %AddBtn
@onready var _summary: Label = %Summary
@onready var _cancel_btn: Button = %CancelButton
@onready var _generate_btn: Button = %GenerateButton

## Song keys already in the deck: skipped when adding.
var _exclude: Dictionary = {}
var _size: int = DEFAULT_SIZE

func _ready() -> void:
	super._ready()
	header.close_pressed.connect(close)
	_cancel_btn.pressed.connect(close)
	_generate_btn.pressed.connect(_on_generate_pressed)
	var size_chips: Array[Node] = _sizes_box.get_children()
	for i: int in mini(size_chips.size(), SIZES.size()):
		var chip: Button = size_chips[i] as Button
		var cards: int = SIZES[i]
		chip.text = str(cards)
		chip.set_pressed_no_signal(cards == _size)
		chip.pressed.connect(func() -> void:
			_size = cards
			_refresh()
		)
	_decades.set_counts(SongLibrary.decade_counts())
	_decades.selection_changed.connect(func(_on: Array[int]) -> void: _refresh())
	_all_btn.pressed.connect(_decades.set_all.bind(true))
	_none_btn.pressed.connect(_decades.set_all.bind(false))
	_replace_btn.toggled.connect(func(_on: bool) -> void: _refresh())
	_add_btn.toggled.connect(func(_on: bool) -> void: _refresh())
	_refresh()

## Pushes the setup; `deck_keys` are the song keys of the deck being built.
static func open(deck_keys: Dictionary, on_generated: Callable) -> RandomDeckModal:
	var modal: RandomDeckModal = preload("res://scenes/overlays/RandomDeckModal.tscn").instantiate() as RandomDeckModal
	modal._exclude = deck_keys
	modal.generated.connect(on_generated)
	OverlayManager.push_modal(modal)
	return modal

## How many songs the current choice can draw from.
func _available() -> int:
	var on: Array[int] = _decades.selected_decades()
	var counts: Dictionary = SongLibrary.decade_counts()
	var total: int = 0
	for decade: int in on:
		total += int(counts.get(decade, 0))
	if _add_btn.button_pressed:
		# Songs already in the deck cannot be drawn again.
		for key: String in _exclude:
			var card: Card = SongLibrary.songs.get(key)
			if card != null and on.has(card.decade):
				total -= 1
	return maxi(total, 0)

func _refresh() -> void:
	var players: int = mini(Deck.MAX_PLAYERS_CAP, floori(float(_size) / Deck.CARDS_PER_PLAYER))
	_size_hint.text = tr("DB_RANDOM_SIZE_HINT") % [_size, players]
	var available: int = _available()
	var picked: int = mini(_size, available)
	_generate_btn.disabled = picked == 0
	if available == 0:
		_summary.text = tr("DB_RANDOM_NONE")
	elif picked < _size:
		_summary.text = tr("DB_RANDOM_SHORT") % [picked, available]
	else:
		_summary.text = tr("DB_RANDOM_SUMMARY") % [picked, _decades.selected_decades().size()]

func _on_generate_pressed() -> void:
	var replace: bool = _replace_btn.button_pressed
	var exclude: Dictionary = {} if replace else _exclude
	var cards: Array[Card] = SongLibrary.get_random_balanced_selection(_size, _decades.selected_decades(), exclude)
	SoundManager.play_chip_clack()
	generated.emit(cards, replace)
	close()
