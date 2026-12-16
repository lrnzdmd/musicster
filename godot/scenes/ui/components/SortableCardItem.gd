@tool
class_name SortableCardItem
extends VBoxContainer

## One card of a hand to sort (*Ordina la Mano*): a face-down card with "listen" between two
## arrows. Drag it onto another card to swap them, or move it one place with the arrows; the
## row (`SortableCardRow`) owns the order. Under the card the player can write a short note
## ("Queen?", "lenta", "'80"; a click on the card opens it) to remember which song it is: the note
## is part of the item, so it travels with the card, and it is only on this screen (nothing is
## sent). Inert in the editor.

signal move_requested(item: SortableCardItem, step: int)
signal swap_requested(from: SortableCardItem, to: SortableCardItem)
signal listen_requested(item: SortableCardItem)

## Alpha of the item while it is being dragged away.
const DRAGGED_ALPHA: float = 0.4

## The card's index in the hand the host dealt (it never changes while the item moves). Its
## letter (A, B, ...) stays above the card, so a moved card is still the one you listened to.
var hand_index: int = 0:
	set(value):
		hand_index = value
		if is_node_ready():
			(%Letter as Label).text = char(65 + value)
var locked: bool = false

@onready var card: CardUI = %Card
@onready var note_field: LineEdit = %NoteField
@onready var listen_button: Button = %ListenButton
@onready var _left: Button = %LeftButton
@onready var _right: Button = %RightButton


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_flip_hint_visible(false)
	(%Letter as Label).text = char(65 + hand_index)
	_left.pressed.connect(func() -> void: move_requested.emit(self, -1))
	_right.pressed.connect(func() -> void: move_requested.emit(self, 1))
	listen_button.pressed.connect(func() -> void: listen_requested.emit(self))
	note_field.text_submitted.connect(func(_text: String) -> void: note_field.release_focus())


## The player's note on this card ("" when none).
func note() -> String:
	return note_field.text.strip_edges()


## A click on the card (not a drag) opens its note, so marking a card needs no aiming.
func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT and not click.pressed and card.get_global_rect().has_point(click.global_position):
		note_field.grab_focus()
		accept_event()


func set_locked(value: bool) -> void:
	locked = value
	for button: Button in [_left, _right, listen_button]:
		button.disabled = value
	mouse_default_cursor_shape = Control.CURSOR_ARROW if value else CursorManager.GRAB


## The track of this card is the one playing (its listen button lights up).
func set_playing(playing: bool) -> void:
	listen_button.theme_type_variation = &"ActionGo" if playing else &"IconDenseSecondary"


func _get_drag_data(_at_position: Vector2) -> Variant:
	if locked:
		return null
	var preview: Control = card.duplicate(0) as Control
	preview.modulate.a = 0.8
	set_drag_preview(preview)
	modulate.a = DRAGGED_ALPHA
	return {"sortable_item": self}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if locked or not data is Dictionary or not (data as Dictionary).has("sortable_item"):
		return false
	var other: Variant = data["sortable_item"]
	return other is SortableCardItem and other != self and (other as Node).get_parent() == get_parent()


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	swap_requested.emit(data["sortable_item"] as SortableCardItem, self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		modulate.a = 1.0
