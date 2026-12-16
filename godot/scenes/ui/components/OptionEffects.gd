class_name OptionEffects
extends Node

## What the card powers do to the option cards on this screen: the title and artist masks, the
## dark covers, the *Impazzite* pulse, the *Mescolata* shuffle, and the options *Cinquanta e
## Cinquanta* took away. Shared by Musicabanda and MusicQuiz.
##
## The scene binds the options of every new question with `bind()` and forwards the effects it
## was told about with `set_effect()`; this node never decides who is hit. A shuffle only moves
## the options: each card keeps the click handler of its own index, so the host still receives
## the option the player meant. How fast and how strong it feels is `JuiceProfile.powers`.

const MASKS: Array[String] = [PowerCatalog.HIDE_TITLES, PowerCatalog.HIDE_ARTISTS]
## Alpha of an option taken away by `fifty_fifty`.
const DROPPED_ALPHA: float = 0.12

## Local juice for these effects only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile
## Smallest scale of the *Impazzite* pulse. The scene snaps it to the card-fit steps.
var crazy_scale: float = 0.65

var _row: Node = null
## The row's children, in their original order: what the shuffle moves.
var _items: Array[Control] = []
## The card of each item.
var _cards: Array[CardUI] = []
## The tooltip of each card, kept while a mask hides it.
var _tooltips: Array[String] = []
var _active: Dictionary = {}
var _dropped: Array[int] = []
var _crazy_tweens: Array[Tween] = []
var _shuffle_clock: float = 0.0


func _fx() -> PowerFxJuice:
	return JuiceProfile.resolve(juice).powers


## The options of a new question: `items` are the row's children in order (what moves),
## `cards` the card of each. Every effect starts over.
func bind(row: Node, items: Array[Control], cards: Array[CardUI]) -> void:
	clear()
	_row = row
	_items = items.duplicate()
	_cards = cards.duplicate()
	_tooltips.clear()
	for card: CardUI in _cards:
		_tooltips.append(card.tooltip_text)


func has_effect(id: String) -> bool:
	return _active.has(id)


## Turns one effect on or off. Effects this node does not own are ignored.
func set_effect(id: String, on: bool) -> void:
	if on:
		_active[id] = true
	else:
		_active.erase(id)
	match id:
		PowerCatalog.HIDE_TITLES, PowerCatalog.HIDE_ARTISTS:
			_apply_masks()
		PowerCatalog.DARK_COVERS:
			for card: CardUI in _cards:
				if is_instance_valid(card):
					card.set_cover_hidden(on)
		PowerCatalog.CRAZY:
			_stop_crazy()
			if on:
				_start_crazy()
		PowerCatalog.SHUFFLE:
			_shuffle_clock = 0.0
			if not on:
				_restore_order()


## *Cinquanta e Cinquanta*: these options fade out and stop taking clicks.
func drop(indices: Array) -> void:
	for index: Variant in indices:
		var at: int = int(index)
		if at < 0 or at >= _items.size() or _dropped.has(at):
			continue
		_dropped.append(at)
		Juice.tween_to(_items[at], ^"modulate:a", DROPPED_ALPHA, _fx().shuffle_fade)


func is_dropped(index: int) -> bool:
	return _dropped.has(index)


## Every effect off and the options back in their places.
func clear() -> void:
	_stop_crazy()
	_restore_order()
	for card: CardUI in _cards:
		if is_instance_valid(card):
			card.set_cover_hidden(false)
	for index: int in _dropped:
		if index < _items.size() and is_instance_valid(_items[index]):
			Juice.stop(_items[index], &"modulate:a")
			_items[index].modulate.a = 1.0
	_active.clear()
	_dropped.clear()
	_apply_masks()


func _process(delta: float) -> void:
	if not _active.has(PowerCatalog.SHUFFLE) or _items.size() < 2:
		return
	_shuffle_clock += delta
	if _shuffle_clock < _fx().shuffle_interval:
		return
	_shuffle_clock = 0.0
	_shuffle_once()


## Swaps the places of the options. The cards fade out, move, and fade back in.
func _shuffle_once() -> void:
	if _row == null or not is_instance_valid(_row):
		return
	var order: Array[Control] = _items.duplicate()
	order.shuffle()
	var fade: TweenSpec = _fx().shuffle_fade
	for index: int in order.size():
		var item: Control = order[index]
		if not is_instance_valid(item) or item.get_parent() != _row:
			continue
		_row.move_child(item, index)
		if _dropped.has(_items.find(item)):
			continue
		item.modulate.a = 0.0
		Juice.tween_to(item, ^"modulate:a", 1.0, fade)


func _restore_order() -> void:
	if _row == null or not is_instance_valid(_row):
		return
	for index: int in _items.size():
		# The scene may already have thrown the old question's cards away.
		if is_instance_valid(_items[index]) and _items[index].get_parent() == _row:
			_row.move_child(_items[index], index)
			if not _dropped.has(index):
				_items[index].modulate.a = 1.0


func _apply_masks() -> void:
	var hide_titles: bool = _active.has(PowerCatalog.HIDE_TITLES)
	var hide_artists: bool = _active.has(PowerCatalog.HIDE_ARTISTS)
	for index: int in _cards.size():
		var card: CardUI = _cards[index]
		if not is_instance_valid(card):
			continue
		card.title_lbl.modulate.a = 0.0 if hide_titles else 1.0
		card.artist_lbl.modulate.a = 0.0 if hide_artists else 1.0
		# The mask must also hide the tooltip, or it would leak what it just hid.
		card.tooltip_text = "" if hide_titles or hide_artists else _tooltips[index]


## Each card loops big -> small -> big on its own random period, and a random opening delay
## keeps them from ever pulsing in lockstep.
func _start_crazy() -> void:
	var fx: PowerFxJuice = _fx()
	for card: CardUI in _cards:
		if not is_instance_valid(card):
			continue
		var pivot: Vector2 = card.size * 0.5
		if pivot.x <= 0.0 or pivot.y <= 0.0:
			pivot = card.get_combined_minimum_size() * 0.5
		card.pivot_offset = pivot
		var tween: Tween = card.create_tween()
		tween.set_loops()
		tween.tween_interval(randf_range(0.0, fx.crazy_half_period_max * 2.0))
		tween.tween_property(card, "scale", Vector2(crazy_scale, crazy_scale), randf_range(fx.crazy_half_period_min, fx.crazy_half_period_max)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(card, "scale", Vector2.ONE, randf_range(fx.crazy_half_period_min, fx.crazy_half_period_max)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_crazy_tweens.append(tween)


func _stop_crazy() -> void:
	for tween: Tween in _crazy_tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_crazy_tweens.clear()
	for card: CardUI in _cards:
		if is_instance_valid(card):
			card.scale = Vector2.ONE
