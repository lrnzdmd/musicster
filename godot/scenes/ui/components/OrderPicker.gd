@tool
class_name OrderPicker
extends HBoxContainer

## The answer of *Prima o Dopo*: two face-down cards, A and B, each with an "it came out
## first" button, and under A a "listen again" button the player may use once per round
## (`replay_requested`; the screen plays it locally). The card whose track is playing is lit;
## the reveal turns both over and marks the older one. Inert in the editor.

signal chosen(index: int)
signal replay_requested

## Alpha of the card that is not playing.
const IDLE_ALPHA: float = 0.55

## True while the replay of track A can still be asked for this round.
var replay_available: bool = false
var _locked: bool = true

@onready var _cards: Array[CardUI] = [%CardA as CardUI, %CardB as CardUI]
@onready var _buttons: Array[Button] = [%PickA as Button, %PickB as Button]
@onready var _replay_button: Button = %ReplayA


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for index: int in 2:
		var at: int = index
		_buttons[index].pressed.connect(func() -> void: chosen.emit(at))
	_replay_button.pressed.connect(func() -> void:
		if replay_available:
			replay_requested.emit()
	)
	set_replay_available(false)


## A new pair: both cards face down, buttons closed until the answers open.
func reset() -> void:
	for index: int in 2:
		_cards[index].flip_to_back()
		_cards[index].set_flip_hint_visible(false)
		_cards[index].modulate.a = IDLE_ALPHA
		_buttons[index].theme_type_variation = &"ActionPrimary"
	set_locked(true)
	set_replay_available(false)


## The replay button stays in place (the columns keep their height) and only lights up while
## the replay can be used.
func set_replay_available(available: bool) -> void:
	replay_available = available
	_replay_button.disabled = not available


## Keyboard play (`AnswerKeys`): A or the left arrow says A came out first, B or the right arrow
## says B; R replays track A while that is offered. True when the key was used.
func handle_key(key: InputEventKey) -> bool:
	if key.echo:
		return false
	if key.keycode == KEY_R and replay_available:
		replay_requested.emit()
		return true
	if _locked:
		return false
	var step: int = AnswerKeys.horizontal(key)
	if key.keycode == KEY_A or step < 0:
		chosen.emit(0)
		return true
	if key.keycode == KEY_B or step > 0:
		chosen.emit(1)
		return true
	return false


## Lights the card whose track is playing (-1 = none).
func set_playing(index: int) -> void:
	for at: int in 2:
		Juice.tween_to(_cards[at], ^"modulate:a", 1.0 if at == index or index < 0 else IDLE_ALPHA, JuiceProfile.get_default().card.option_dim)


## No more clicks; the picked button keeps its colour (disabling it would grey it out).
func set_locked(locked: bool, picked: int = -1) -> void:
	_locked = locked
	for index: int in 2:
		var is_pick: bool = index == picked
		_buttons[index].theme_type_variation = &"ActionGo" if is_pick else &"ActionPrimary"
		_buttons[index].disabled = locked and not is_pick
		_buttons[index].mouse_filter = Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_STOP


## The reveal: both cards face up with their years, the older one marked right.
func show_answer(cards: Array, older: int, picked: int) -> void:
	set_playing(-1)
	for index: int in 2:
		_cards[index].setup(Card.from_dict(cards[index]), false)
		_cards[index].reveal(true)
		if index == older:
			_cards[index].show_verdict(true)
		elif index == picked:
			_cards[index].show_verdict(false)
	set_locked(true, picked)
	set_replay_available(false)
