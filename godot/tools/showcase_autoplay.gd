@tool
class_name ShowcaseAutoplay
extends Node

## Presses the preview buttons of a showcase by itself, one after the other, so the animations
## keep playing while an artist tunes their numbers in the inspector (data/juice/default.tres).
##
## It walks every previewing component under `root` (nodes with `preview_enabled` on and at
## least one `@export_tool_button`) and presses one button every `interval` seconds, taking
## turns between the components. It runs in the editor and in a run of the showcase, only while
## its own `preview_enabled` is on.
##
## The buttons change `preview_*` values (a card more, the next status...). The values a press
## changed are put back for every save, so the showcase file never drifts.
##
## It never fights the artist: in the editor it pauses while a node under `root` is selected
## (and first puts back that node's preview values, so the Inspector shows what is saved), and
## it pauses while its section is hidden (another tab of the Tuning Lab). `status_label` says,
## on the canvas, whether it is pressing or why it paused.

## Where to look for components; empty = the parent.
@export var root: NodePath = ^""
## Seconds between two presses.
@export_range(0.1, 10.0, 0.05, "or_greater", "suffix:s") var interval: float = 0.7
## Buttons never pressed, by property name (`_preview_card_button`) or by label ("Next page").
@export var skip_buttons: PackedStringArray = []
## A label on the canvas that shows what the autoplay is doing; empty = none.
@export var status_label: NodePath = ^""

@export_group("Editor Preview")
## Starts pressing. Off in every game scene.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		if is_node_ready():
			_sync()

## [node, button property] pairs, in the order they are pressed.
var _presses: Array[Array] = []
var _cursor: int = 0
var _elapsed: float = 0.0
## Value of every `preview_*` field before the autoplay first changed it, per node.
var _changed: Dictionary[Node, Dictionary] = {}


func _ready() -> void:
	set_process(false)
	_sync()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_restore()
	elif what == NOTIFICATION_EXIT_TREE:
		_restore()


func _sync() -> void:
	var running: bool = preview_enabled and is_inside_tree()
	if running:
		_collect()
	else:
		_restore()
	_elapsed = 0.0
	set_process(running)
	_show_status("AUTOPLAY ACCESO: preme da solo i bottoni delle preview. Selezioni un nodo e si ferma." if running \
		else "AUTOPLAY SPENTO: premi tu i bottoni (nodo → Inspector → Editor Preview).")


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < interval:
		return
	_elapsed = 0.0
	var base: Node = _base()
	if base is CanvasItem and not (base as CanvasItem).is_visible_in_tree():
		return
	var selected: Node = _selected_under(base)
	if selected != null:
		_restore_node(selected)
		_show_status("AUTOPLAY IN PAUSA: stai modificando \"%s\". Deseleziona (Esc) e riparte." % selected.name)
		return
	_show_status("AUTOPLAY ACCESO: preme da solo i bottoni delle preview. Selezioni un nodo e si ferma.")
	if _presses.is_empty():
		_collect()
		return
	_press(_presses[_cursor % _presses.size()])
	_cursor = (_cursor + 1) % _presses.size()


func _base() -> Node:
	return get_parent() if root.is_empty() else get_node_or_null(root)


## Editor only: the first selected node that lives under `base` (not the autoplay itself).
func _selected_under(base: Node) -> Node:
	if not Engine.is_editor_hint() or base == null or not Engine.has_singleton(&"EditorInterface"):
		return null
	var selection: Object = Engine.get_singleton(&"EditorInterface").call(&"get_selection")
	for node: Node in selection.call(&"get_selected_nodes"):
		if node != self and (node == base or base.is_ancestor_of(node)):
			return node
	return null


func _show_status(text: String) -> void:
	var label: Label = get_node_or_null(status_label) as Label if not status_label.is_empty() else null
	if label != null and label.text != text:
		label.text = text


func _press(entry: Array) -> void:
	var node: Node = entry[0]
	if not is_instance_valid(node) or not node.is_inside_tree() or node.get("preview_enabled") != true:
		_collect()
		return
	var before: Dictionary = _preview_fields(node)
	(node.get(entry[1]) as Callable).call()
	var originals: Dictionary = _changed.get_or_add(node, {})
	for field: String in before:
		if node.get(field) != before[field] and not originals.has(field):
			originals[field] = before[field]


## Interleaves the components' buttons: one of each, then the second of each, and so on.
func _collect() -> void:
	_presses.clear()
	_cursor = 0
	var base: Node = _base()
	if base == null:
		return
	var per_node: Array[Array] = []
	for node: Node in base.find_children("*", "", true, false):
		if node == self or node.get("preview_enabled") != true:
			continue
		var buttons: Array[String] = _buttons_of(node)
		if not buttons.is_empty():
			per_node.append([node, buttons])
	var round_index: int = 0
	var added: bool = true
	while added:
		added = false
		for item: Array in per_node:
			var buttons: Array[String] = item[1]
			if round_index < buttons.size():
				_presses.append([item[0], buttons[round_index]])
				added = true
		round_index += 1


func _buttons_of(node: Node) -> Array[String]:
	var names: Array[String] = []
	for prop: Dictionary in node.get_property_list():
		if int(prop["hint"]) != PROPERTY_HINT_TOOL_BUTTON:
			continue
		var label: String = String(prop["hint_string"]).get_slice(",", 0)
		if prop["name"] in skip_buttons or label in skip_buttons:
			continue
		if node.get("foil_enabled") == true and prop["name"] in ["_preview_flip_button", "_preview_cycle_foil_btn"]:
			continue
		names.append(prop["name"])
	return names


func _preview_fields(node: Node) -> Dictionary:
	var fields: Dictionary = {}
	for prop: Dictionary in node.get_property_list():
		var field: String = prop["name"]
		if field.begins_with("preview_") and field != "preview_enabled" \
				and int(prop["usage"]) & PROPERTY_USAGE_STORAGE != 0:
			fields[field] = node.get(field)
	return fields


## Puts back what the presses changed on one node and forgets it, so the artist edits the values
## the scene saves.
func _restore_node(node: Node) -> void:
	if not _changed.has(node):
		return
	var originals: Dictionary = _changed[node]
	for field: String in originals:
		node.set(field, originals[field])
	_changed.erase(node)


## Puts back what the presses changed; the components' previews re-apply it themselves.
func _restore() -> void:
	for node: Node in _changed:
		if not is_instance_valid(node):
			continue
		var originals: Dictionary = _changed[node]
		for field: String in originals:
			node.set(field, originals[field])
	_changed.clear()
