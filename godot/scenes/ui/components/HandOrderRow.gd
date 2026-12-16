@tool
class_name HandOrderRow
extends PanelContainer

## One line of the *Ordina la Mano* reveal table: a name, the player's cards in the order they
## handed them in (`HandOrderChip`s, oldest first) and what the hand scored. The node tree lives in
## `HandOrderRow.tscn`; this script only fills it. It decides nothing. Inert in the editor.

const SCENE_PATH: String = "res://scenes/ui/components/HandOrderRow.tscn"
const CHIP_SCENE: PackedScene = preload("res://scenes/ui/components/HandOrderChip.tscn")
## Look of the row of the local player.
const MINE_LOOK: StringName = &"TrackRowSelected"

@onready var _name_label: Label = %NameLabel
@onready var _chips: HBoxContainer = %Chips
@onready var _points_label: Label = %PointsLabel


## Instances a row. Loaded by path: a `preload` of the scene that references this script is a cycle.
static func create() -> HandOrderRow:
	return (load(SCENE_PATH) as PackedScene).instantiate() as HandOrderRow


## `entries` are `{"index": hand place, "card": Card, "kind": VerdictMark.Kind}`, left to right.
func setup(title: String, entries: Array[Dictionary], points_text: String, is_mine: bool) -> void:
	_name_label.text = title
	_points_label.text = points_text
	for child: Node in _chips.get_children():
		child.queue_free()
	for entry: Dictionary in entries:
		var chip: HandOrderChip = CHIP_SCENE.instantiate() as HandOrderChip
		_chips.add_child(chip)
		chip.setup(int(entry["index"]), entry["card"] as Card, entry["kind"] as VerdictMark.Kind)
	if is_mine:
		theme_type_variation = MINE_LOOK
