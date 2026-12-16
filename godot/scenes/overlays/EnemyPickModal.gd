class_name EnemyPickModal
extends BaseModal

## *Scelta del Nemico*: the chooser sees the candidate cards face up (title, artist, year), can
## listen to each of them, and picks the one the active player will have to place. Only the chooser
## ever opens it; the host sent the candidates to them alone. ESC does nothing: when time runs out
## the host picks.

signal picked(index: int)

@onready var header: ModalHeader = %Header
@onready var countdown_label: Label = %CountdownLabel
@onready var _cards: Array[CardUI] = [%Card0 as CardUI, %Card1 as CardUI, %Card2 as CardUI]
@onready var _buttons: Array[Button] = [%Pick0 as Button, %Pick1 as Button, %Pick2 as Button]
@onready var _listen_buttons: Array[Button] = [%Listen0 as Button, %Listen1 as Button, %Listen2 as Button]
@onready var _preview: PreviewPlayer = %PreviewPlayer

var _seconds_left: float = 0.0
## The candidates, in the order they were dealt.
var _candidates: Array[Card] = []


func _ready() -> void:
	super._ready()
	for index: int in _buttons.size():
		var at: int = index
		_buttons[index].pressed.connect(func() -> void: _pick(at))
		_listen_buttons[index].pressed.connect(func() -> void: _listen(at))
	_preview.playing_changed.connect(func(_card: Card, _playing: bool) -> void: _refresh_listen_buttons())


## The candidates (card dictionaries), whose card they will be, and how long the chooser has.
func setup(cards: Array, active_name: String, seconds: float) -> void:
	header.title = tr("EC_PICK_TITLE") % active_name.to_upper()
	_seconds_left = seconds
	_candidates.clear()
	for index: int in _cards.size():
		var has_card: bool = index < cards.size()
		_cards[index].get_parent().visible = has_card
		if has_card:
			var card: Card = Card.from_dict(cards[index])
			_candidates.append(card)
			_cards[index].setup(card, true)
			_cards[index].set_flip_hint_visible(false)
	_refresh_countdown()
	_refresh_listen_buttons()


func on_esc() -> void:
	pass


## Silences a running preview at once. The owner calls it before it removes the modal, so the
## preview cannot cut the live track of the turn that starts right after the pick.
func stop_preview() -> void:
	_preview.stop()


func _process(delta: float) -> void:
	_seconds_left = maxf(_seconds_left - delta, 0.0)
	_refresh_countdown()


func _refresh_countdown() -> void:
	countdown_label.text = tr("EC_PICK_SECONDS") % ceili(_seconds_left)


func _listen(index: int) -> void:
	if index < _candidates.size():
		_preview.toggle(_candidates[index])


func _refresh_listen_buttons() -> void:
	for index: int in _listen_buttons.size():
		var playing: bool = index < _candidates.size() and _preview.is_playing(_candidates[index])
		_listen_buttons[index].text = tr("EC_LISTEN_STOP") if playing else tr("EC_LISTEN_BTN")
		_listen_buttons[index].theme_type_variation = &"ActionGo" if playing else &"ActionDenseSecondary"


func _pick(index: int) -> void:
	SoundManager.play_card_place()
	stop_preview()
	picked.emit(index)
	close()
