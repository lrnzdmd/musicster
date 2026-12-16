@tool
class_name ListRow
extends PanelContainer

## A generic list row with leading and trailing slots (LAN rooms, roster, bots).
##
## One horizontal strip: leading nodes, a main label (the title), trailing nodes. The caller
## picks the row's look with `theme_type_variation` (RankRow, RosterRowHost, ...) and fills only
## what differs: `add_leading()` puts a node before the title (an avatar), `add_trailing()` after
## it (badges, a dropdown, a button). `set_main()` swaps the title label for a control that
## should take its place (an editable name).
##
## Nodes sit directly in the strip, in the order they were added, so the separation applies
## evenly between all of them.

## Text of the main label.
@export var title: String = "":
	set(value):
		title = value
		if _title_label != null:
			_title_label.text = title
## Theme role of the main label.
@export var title_variation: StringName = &"LabelSubheading":
	set(value):
		title_variation = value
		if _title_label != null:
			_title_label.theme_type_variation = title_variation
## Gap between the nodes of the row, in pixels.
@export_range(0, 64) var separation: int = 12:
	set(value):
		separation = value
		if _strip != null:
			_strip.add_theme_constant_override("separation", separation)
# Resolved on first use, so a caller can fill the row before it enters the tree.
var _strip: HBoxContainer = null:
	get:
		if _strip == null:
			_strip = get_node_or_null(^"%Strip") as HBoxContainer
		return _strip
var _title_label: Label = null:
	get:
		if _title_label == null and not _main_replaced:
			_title_label = get_node_or_null(^"%Title") as Label
		return _title_label
var _main_replaced: bool = false

# How many nodes sit before the title in the strip.
var _leading_count: int = 0

func _ready() -> void:
	if _title_label != null:
		_title_label.text = title
		_title_label.theme_type_variation = title_variation
	_strip.add_theme_constant_override("separation", separation)

## Sets the main label's text.
func set_title(text: String) -> void:
	title = text

## The main label, for the few callers that tune its flags (alignment, overrun).
func get_title_label() -> Label:
	return _title_label

## Puts `node` in the strip before the title, after the leading nodes already there.
func add_leading(node: Node) -> void:
	_strip.add_child(node)
	_strip.move_child(node, _leading_count)
	_leading_count += 1

## Puts `node` at the end of the strip, after the trailing nodes already there.
func add_trailing(node: Node) -> void:
	_strip.add_child(node)

## Replaces the title label with `node`, which takes the label's place and its share of the
## row (it expands to fill). The label is removed.
func set_main(node: Control) -> void:
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var index: int = _title_label.get_index()
	_strip.add_child(node)
	_strip.move_child(node, index)
	_strip.remove_child(_title_label)
	_title_label.queue_free()
	_title_label = null
	_main_replaced = true
