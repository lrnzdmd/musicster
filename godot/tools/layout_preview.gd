@tool
class_name LayoutPreview
extends VBoxContainer

## The "Misure" section of the Tuning Lab: a table card, an open timeline slot, an answer card
## and one bar per modal width class, all at the sizes of `data/look/layout.tres`. Edit that file
## in the Inspector and this rebuilds at once.
##
## Follows the EditorPreview contract: inert until `preview_enabled` is on; the nodes it builds
## have no owner, so the scene never saves them.

const CARD_SCENE: PackedScene = preload("res://scenes/ui/Card.tscn")
const SLOT_SCENE: PackedScene = preload("res://scenes/ui/TimelineSlot.tscn")
## What each modal class is used for, in the order of `LayoutProfile.ModalSize`.
const MODAL_USES: Dictionary = {
	LayoutProfile.ModalSize.COMPACT: "Compact: menu di pausa",
	LayoutProfile.ModalSize.SMALL: "Small: conferme, messaggi, nome del brano, pausa remota",
	LayoutProfile.ModalSize.MEDIUM: "Medium: impostazioni, podio",
	LayoutProfile.ModalSize.LARGE: "Large: regole, scelta avversario",
	LayoutProfile.ModalSize.WIDE: "Wide: gioca, giocatore singolo, mazzo casuale",
}

@export_group("Editor Preview")
## Builds the preview. Off in every game scene; on in the Tuning Lab.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		if not value:
			_clear()
		_preview.sync(value)
## Rebuilds everything now (it also rebuilds by itself when the layout file changes).
@export_tool_button("Rebuild", "Reload") var _preview_rebuild_button: Callable = _preview_rebuild

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
var _built: Array[Node] = []


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_preview.sync(preview_enabled)


func _preview_values() -> Array:
	return [EditorPreview.signature(LayoutProfile.get_default())]


func _preview_rebuild() -> void:
	if not _preview.allows_action():
		return
	_preview.refresh()


func _apply_preview() -> void:
	_clear()
	var layout: LayoutProfile = LayoutProfile.get_default()
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override(&"separation", 32)
	_add(cards, self)
	_add_card(cards, "Carta sul tavolo: %d × %d" % [layout.table_card_size().x, layout.table_card_size().y], layout.table_card_size())
	var slot_box := VBoxContainer.new()
	_add(slot_box, cards)
	_add_caption(slot_box, "Slot aperto: come la carta sul tavolo")
	var slot: TimelineSlot = SLOT_SCENE.instantiate() as TimelineSlot
	slot.preview_enabled = true
	slot.preview_expanded = true
	slot.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_add(slot, slot_box)
	_add_card(cards, "Carta-risposta: %d × %d" % [layout.option_card_size().x, layout.option_card_size().y], layout.option_card_size())
	for size_class: LayoutProfile.ModalSize in MODAL_USES:
		var bar := PanelContainer.new()
		bar.theme_type_variation = &"ModalShell"
		bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		bar.custom_minimum_size.x = layout.modal_width(size_class)
		_add(bar, self)
		_add_caption(bar, "%s  (%d px)" % [MODAL_USES[size_class], layout.modal_width(size_class)])


func _add_card(parent: Node, caption: String, card_size: Vector2) -> void:
	var box := VBoxContainer.new()
	_add(box, parent)
	_add_caption(box, caption)
	var card: CardUI = CARD_SCENE.instantiate() as CardUI
	card.preview_enabled = true
	card.custom_minimum_size = card_size
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_add(card, box)


func _add_caption(parent: Node, text: String) -> void:
	var label := Label.new()
	label.theme_type_variation = &"FieldLabel"
	label.text = text
	_add(label, parent)


## Adds a built node; only the top-level ones are remembered, freeing them frees the rest.
func _add(node: Node, parent: Node) -> void:
	parent.add_child(node)
	if parent == self:
		_built.append(node)


func _clear() -> void:
	for node: Node in _built:
		if is_instance_valid(node):
			node.queue_free()
	_built.clear()
