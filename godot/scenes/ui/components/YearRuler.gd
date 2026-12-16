@tool
class_name YearRuler
extends Control

## The reveal of *Bersaglio*: a ruler of years with the right year above it and one tag per
## player below it, each where its guess fell (green when it scored, pink when not). Tags that
## would overlap step down a row. Everything is placed with anchors on the ruler, so it follows
## the ruler's size. Inert in the editor.

const TAG_SCENE: PackedScene = preload("res://scenes/ui/components/RulerTag.tscn")
## Vertical step between two rows of player tags.
const ROW_STEP: float = 34.0
## Two tags closer than this (as a fraction of the ruler) go on different rows.
const MIN_GAP: float = 0.09
## Height of the ruler bar, and its top inside the control.
const TRACK_TOP: float = 46.0
const TRACK_HEIGHT: float = 14.0

@onready var _track: ProgressBar = %Track
@onready var _min_label: Label = %MinLabel
@onready var _max_label: Label = %MaxLabel

var _tags: Array[Control] = []


## `entries` are {"name", "year", "scored"} per player who answered.
func show_result(min_year: int, max_year: int, right_year: int, entries: Array) -> void:
	if Engine.is_editor_hint():
		return
	clear()
	visible = true
	var lo: int = mini(min_year, right_year)
	var hi: int = maxi(maxi(max_year, right_year), lo + 1)
	for entry: Dictionary in entries:
		lo = mini(lo, int(entry["year"]))
		hi = maxi(hi, int(entry["year"]))
	_min_label.text = str(lo)
	_max_label.text = str(hi)
	_add_tag(str(right_year), &"YearChip", &"YearChipText", _ratio(right_year, lo, hi), 0.0)
	var placed: Array[Vector2] = []
	var sorted: Array = entries.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["year"]) < int(b["year"]))
	for entry: Dictionary in sorted:
		var at: float = _ratio(int(entry["year"]), lo, hi)
		var row: int = 0
		for other: Vector2 in placed:
			if absf(other.x - at) < MIN_GAP and int(other.y) == row:
				row += 1
		placed.append(Vector2(at, row))
		var role: StringName = &"SeatStatusGood" if entry["scored"] else &"SeatStatusBad"
		_add_tag("%s · %d" % [str(entry["name"]).to_upper(), int(entry["year"])], role, &"SeatStatusText", at, TRACK_TOP + TRACK_HEIGHT + 10.0 + row * ROW_STEP)


func clear() -> void:
	for tag: Control in _tags:
		tag.queue_free()
	_tags.clear()


func _ratio(year: int, lo: int, hi: int) -> float:
	return clampf(float(year - lo) / float(hi - lo), 0.0, 1.0)


func _add_tag(text: String, role: StringName, label_role: StringName, at: float, top: float) -> void:
	var tag: PanelContainer = TAG_SCENE.instantiate() as PanelContainer
	tag.theme_type_variation = role
	var label: Label = tag.get_node(^"Text") as Label
	label.theme_type_variation = label_role
	label.text = text
	add_child(tag)
	# Centred on its year: both anchors on the spot, the tag grows to both sides.
	tag.anchor_left = at
	tag.anchor_right = at
	tag.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tag.offset_top = top
	tag.offset_bottom = top
	_tags.append(tag)
