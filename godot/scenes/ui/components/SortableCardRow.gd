@tool
class_name SortableCardRow
extends HBoxContainer

## The hand of *Ordina la Mano*: a row of `SortableCardItem`s the player puts in order, oldest
## on the left. `order()` is the hand indices left to right; `show_result()` turns the cards
## over at the reveal. Inert in the editor.

signal listen_requested(hand_index: int)
signal order_changed

const ITEM_SCENE: PackedScene = preload("res://scenes/ui/components/SortableCardItem.tscn")

var items: Array[SortableCardItem] = []


## A fresh face-down hand of `count` cards, in dealt order.
func setup(count: int) -> void:
	if Engine.is_editor_hint():
		return
	for item: SortableCardItem in items:
		item.queue_free()
	items.clear()
	for index: int in count:
		var item: SortableCardItem = ITEM_SCENE.instantiate() as SortableCardItem
		item.hand_index = index
		add_child(item)
		item.card.flip_to_back()
		item.move_requested.connect(_move)
		item.swap_requested.connect(_swap)
		item.listen_requested.connect(func(source: SortableCardItem) -> void: listen_requested.emit(source.hand_index))
		item.set_locked(false)
		items.append(item)


## The hand indices, left (oldest) to right.
func order() -> Array:
	var result: Array = []
	for child: Node in get_children():
		var item: SortableCardItem = child as SortableCardItem
		if item != null and not item.is_queued_for_deletion():
			result.append(item.hand_index)
	return result


func set_locked(locked: bool) -> void:
	for item: SortableCardItem in items:
		item.set_locked(locked)


func set_playing(hand_index: int) -> void:
	for item: SortableCardItem in items:
		item.set_playing(item.hand_index == hand_index)


## The reveal: `cards` (dicts) in the order the player handed in, `right` per place.
func show_result(cards: Array, right: Array) -> void:
	set_locked(true)
	set_playing(-1)
	for place: int in mini(cards.size(), get_child_count()):
		var item: SortableCardItem = get_child(place) as SortableCardItem
		if item == null:
			continue
		item.card.setup(Card.from_dict(cards[place]), false)
		item.card.reveal(true)
		item.card.show_verdict(bool(right[place]) if place < right.size() else false)


func _move(item: SortableCardItem, step: int) -> void:
	var at: int = item.get_index()
	var target: int = clampi(at + step, 0, get_child_count() - 1)
	if target == at:
		return
	move_child(item, target)
	SoundManager.play_chip_clack()
	order_changed.emit()


func _swap(from: SortableCardItem, to: SortableCardItem) -> void:
	var a: int = from.get_index()
	var b: int = to.get_index()
	move_child(from, b)
	move_child(to, a)
	SoundManager.play_card_place()
	order_changed.emit()
