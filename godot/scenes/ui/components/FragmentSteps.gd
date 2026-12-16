@tool
class_name FragmentSteps
extends HBoxContainer

## The point tiers of *Intro Flash* as a row of chips ("up to 5 s · 4 PT", "up to 10 s · 3 PT", ...):
## the one the track is in is lit, the ones it has left behind are dimmed. Inert in the editor.

const TAG_SCENE: PackedScene = preload("res://scenes/ui/components/RulerTag.tscn")
const ROLE_CHIP: StringName = &"YearChip"
const ROLE_TEXT: StringName = &"YearChipText"
## The fragment playing: the yellow chip, dark text.
const ROLE_CHIP_NOW: StringName = &"Chip"
const ROLE_TEXT_NOW: StringName = &"LabelOnGold"
## Alpha of a fragment already played.
const PLAYED_ALPHA: float = 0.4

var _chips: Array[PanelContainer] = []


## One chip per fragment.
func setup(seconds: Array[float], points: Array[int]) -> void:
	if Engine.is_editor_hint():
		return
	for chip: PanelContainer in _chips:
		chip.queue_free()
	_chips.clear()
	for index: int in seconds.size():
		var chip: PanelContainer = TAG_SCENE.instantiate() as PanelContainer
		(chip.get_node(^"Text") as Label).text = tr("IF_STEP") % [int(seconds[index]), points[index]]
		add_child(chip)
		_chips.append(chip)
	show_step(-1)


## Lights fragment `step` (-1 = none yet).
func show_step(step: int) -> void:
	for index: int in _chips.size():
		var now: bool = index == step
		_chips[index].theme_type_variation = ROLE_CHIP_NOW if now else ROLE_CHIP
		(_chips[index].get_node(^"Text") as Label).theme_type_variation = ROLE_TEXT_NOW if now else ROLE_TEXT
		_chips[index].modulate.a = PLAYED_ALPHA if index < step else 1.0
