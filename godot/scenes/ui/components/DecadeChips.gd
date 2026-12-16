@tool
class_name DecadeChips
extends HBoxContainer

## A row of decade filter chips ('50 ... '20), shared by the deck builder, the deck view and the
## random-deck setup. The chips are `Segment` toggles: the pressed ones are drawn as selected by
## the theme.
##
##  - Single choice (default): an "ALL" chip plus one chip per decade, as a radio group;
##    `decade_selected` carries the decade (1980) or -1 for all.
##  - `multi_select`: no "ALL" chip, every decade toggles on its own; `selection_changed`
##    carries the decades that are on.
##
## `set_counts()` feeds the songs per decade: with `show_counts` the chips read "'80 · 36", with
## `disable_empty` a decade with no song cannot be picked. Inert in the editor.

## Single choice: the picked decade, -1 for "all".
signal decade_selected(decade: int)
## Multiple choice: the decades that are on, ascending.
signal selection_changed(decades: Array[int])

## Height of a chip; the width comes from the text, or from the row when `expand` is on.
const CHIP_HEIGHT: float = 36.0
## With `expand`, the "ALL" chip takes this many decade chips' worth of the row (its word is longer).
const ALL_CHIP_STRETCH: float = 1.6

## Every decade toggles on its own instead of a radio group with an "ALL" chip.
@export var multi_select: bool = false
## Chips share the row's width instead of sitting at their natural width on the left.
@export var expand: bool = true
## Chips show how many songs each decade holds.
@export var show_counts: bool = false
## A decade with no song is disabled (and switched off in multi_select).
@export var disable_empty: bool = false

## decade (-1 = all) -> its chip.
var chips: Dictionary = {}
var _counts: Dictionary = {}
## Counts have arrived: until then no decade counts as empty (nothing is disabled or switched off).
var _counts_known: bool = false
var _group: ButtonGroup = null


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_build()


## The decades the chips cover, oldest first (the range the decade histogram draws).
static func decades() -> Array[int]:
	var list: Array[int] = []
	for decade: int in range(DecadeBar.FIRST_DECADE, DecadeBar.LAST_DECADE + 1, 10):
		list.append(decade)
	return list


## "'80" for 1980: the one spelling of a decade in the deck screens.
static func decade_label(decade: int) -> String:
	return "'%02d" % posmod(decade, 100)


## Songs per decade (decade -> count) for the labels and the empty-decade rule.
func set_counts(counts: Dictionary) -> void:
	_counts = counts.duplicate()
	_counts_known = true
	_apply_counts()


func _apply_counts() -> void:
	if chips.is_empty():
		return
	var changed: bool = false
	for decade: int in decades():
		var chip: Button = chips[decade]
		var count: int = int(_counts.get(decade, 0))
		chip.text = decade_label(decade) + (" · %d" % count if show_counts and _counts_known else "")
		var empty: bool = disable_empty and _counts_known and count == 0
		if empty and chip.button_pressed and multi_select:
			chip.set_pressed_no_signal(false)
			changed = true
		chip.disabled = empty
	if changed:
		selection_changed.emit(selected_decades())


## Single choice: presses the chip of `decade` (-1 = all) without emitting. Every other chip is
## released by hand: `set_pressed_no_signal` does not go through the button group.
func select(decade: int) -> void:
	if not chips.has(decade):
		return
	for chip_decade: Variant in chips:
		(chips[chip_decade] as Button).set_pressed_no_signal(int(chip_decade) == decade)


## Single choice: the pressed decade, -1 for all.
func selected() -> int:
	for decade: Variant in chips:
		if (chips[decade] as Button).button_pressed:
			return int(decade)
	return -1


## Multiple choice: the decades that are on, ascending.
func selected_decades() -> Array[int]:
	var on: Array[int] = []
	for decade: int in decades():
		if (chips[decade] as Button).button_pressed:
			on.append(decade)
	return on


## Multiple choice: switches every enabled decade on or off, then reports once.
func set_all(on: bool) -> void:
	for decade: int in decades():
		var chip: Button = chips[decade]
		chip.set_pressed_no_signal(on and not chip.disabled)
	selection_changed.emit(selected_decades())


func _build() -> void:
	for chip: Node in get_children():
		chip.queue_free()
	chips.clear()
	if not multi_select:
		_group = ButtonGroup.new()
		_add_chip(-1, tr("DECKBUILDER_DECADE_ALL")).set_pressed_no_signal(true)
	for decade: int in decades():
		_add_chip(decade, decade_label(decade)).set_pressed_no_signal(multi_select)
	_apply_counts()


func _add_chip(decade: int, text: String) -> Button:
	var chip: Button = Button.new()
	chip.theme_type_variation = &"Segment"
	chip.toggle_mode = true
	chip.button_group = _group
	chip.text = text
	chip.custom_minimum_size.y = CHIP_HEIGHT
	chip.clip_text = true
	if expand:
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.size_flags_stretch_ratio = ALL_CHIP_STRETCH if decade < 0 else 1.0
	chip.toggled.connect(_on_chip_toggled.bind(decade))
	add_child(chip)
	chips[decade] = chip
	return chip


func _on_chip_toggled(on: bool, decade: int) -> void:
	if multi_select:
		selection_changed.emit(selected_decades())
	elif on:
		decade_selected.emit(decade)
