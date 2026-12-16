@tool
class_name ActiveEffectsStrip
extends HBoxContainer

## The strip of chips above the option cards that tells everybody which
## disturbances are active right now: "title, from whom, seconds left". Chips
## tick down by themselves and remove themselves at zero. The caller owns the
## texts (already translated); only the small fixed "from" caption is translated
## here.
##
## The strip keeps its minimum height when empty, so the cards below never jump
## when the first chip pops in or the last one leaves. Chips are children of the
## strip and are centred by it. Everything here is animation and bookkeeping;
## how a chip looks lives in the theme (neo-dark.tres / neo-light.tres).
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview). Preview chips are
## built at runtime like the game's, so they are never saved into the scene.

const CHIP_SEPARATION: int = 10

const ROLE_CHIP: StringName = &"EffectChip"
const ROLE_TITLE: StringName = &"EffectChipTitle"
const ROLE_FROM: StringName = &"EffectChipFrom"
const ROLE_SECONDS: StringName = &"EffectChipSeconds"

## What the strip tracks per active effect.
class Chip:
	extends RefCounted
	var effect_name: String = ""
	var panel: PanelContainer
	var seconds_label: Label
	var remaining: float = 0.0
	var seconds_shown: int = -1

@export_group("Juice override (this node only)")
## Local juice for this strip only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the strip to life in the editor so its chips can be tuned without a match. The
## game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_title: String = "Vuvuzela"
@export var preview_sender: String = "Dr. GanjaWeed"
@export_range(1.0, 30.0, 0.5, "suffix:s") var preview_seconds: float = 6.0
@export_tool_button("Add effect", "Add") var _preview_add_button: Callable = _preview_add_effect
@export_tool_button("Remove oldest", "Remove") var _preview_remove_button: Callable = _preview_remove_oldest
@export_tool_button("Clear", "Clear") var _preview_clear_button: Callable = _preview_clear

var _chips: Dictionary[String, Chip] = {}
var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
## Gives every preview chip its own effect name, so "Add effect" stacks chips.
var _preview_serial: int = 0


func _ready() -> void:
	set_process(false)
	if EditorPreview.is_inert(preview_enabled):
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.sync(preview_enabled)


## Shows (or replaces) the chip of `effect_name`. `title` and `sender_name` are
## already translated texts; an empty sender hides the "from" caption. A replaced
## chip keeps its place in the row and pops in again.
func add_effect(effect_name: String, title: String, sender_name: String, seconds: float) -> void:
	if seconds <= 0.0:
		return
	var slot: int = -1
	if _chips.has(effect_name):
		slot = _chips[effect_name].panel.get_index()
		_discard_now(_chips[effect_name])
	var chip: Chip = _build_chip(effect_name, title, sender_name, seconds)
	_chips[effect_name] = chip
	add_child(chip.panel)
	if slot >= 0:
		move_child(chip.panel, mini(slot, get_child_count() - 1))
	_refresh_seconds(chip, false)
	_pop_in(chip)
	set_process(true)


## Shrinks the chip out. Does nothing for an effect that is not shown.
func remove_effect(effect_name: String) -> void:
	if not _chips.has(effect_name):
		return
	var chip: Chip = _chips[effect_name]
	_chips.erase(effect_name)
	if not is_inside_tree():
		_discard_now(chip)
		return
	_stop_tweens(chip)
	chip.panel.pivot_offset = chip.panel.size * 0.5
	var fx: EffectsJuice = _fx()
	var shrink: Tween = Juice.begin(chip.panel, &"scale").set_parallel(true)
	fx.chip_shrink.tween_property(shrink, chip.panel, ^"scale", fx.chip_shrink_to)
	shrink.tween_property(chip.panel, ^"modulate:a", 0.0, fx.chip_shrink.duration).set_delay(fx.chip_shrink.delay)
	shrink.chain().tween_callback(chip.panel.queue_free)


## Drops every chip at once, without animation (new round, game over).
func clear() -> void:
	for chip: Chip in _chips.values():
		_discard_now(chip)
	_chips.clear()
	# Chips that were still shrinking out are not tracked any more.
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	set_process(false)


## True while a chip for `effect_name` is shown (a chip shrinking out no longer counts).
func has_effect(effect_name: String) -> bool:
	return _chips.has(effect_name)


## How many effects are shown right now.
func get_effect_count() -> int:
	return _chips.size()


func _process(delta: float) -> void:
	if EditorPreview.is_inert(preview_enabled) or _chips.is_empty():
		set_process(false)
		return
	for chip: Chip in _chips.values():
		chip.remaining -= delta
		if chip.remaining <= 0.0:
			remove_effect(chip.effect_name)
			continue
		_refresh_seconds(chip, true)


func _build_chip(effect_name: String, title: String, sender_name: String, seconds: float) -> Chip:
	var chip: Chip = Chip.new()
	chip.effect_name = effect_name
	chip.remaining = seconds
	chip.panel = PanelContainer.new()
	chip.panel.theme_type_variation = ROLE_CHIP
	chip.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", CHIP_SEPARATION)
	chip.panel.add_child(row)
	row.add_child(_make_label(ROLE_TITLE, title.to_upper()))
	var from_label: Label = _make_label(ROLE_FROM, EditorPreview.tr_format(self, &"FX_FROM", sender_name))
	from_label.visible = not sender_name.is_empty()
	row.add_child(from_label)
	chip.seconds_label = _make_label(ROLE_SECONDS, "")
	row.add_child(chip.seconds_label)
	chip.panel.resized.connect(_center_pivot.bind(chip.panel))
	chip.seconds_label.resized.connect(_center_pivot.bind(chip.seconds_label))
	return chip


func _make_label(role: StringName, text: String) -> Label:
	var label: Label = Label.new()
	label.theme_type_variation = role
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Seconds are shown rounded up, so "1s" lasts until the very end.
func _refresh_seconds(chip: Chip, animate: bool) -> void:
	var seconds: int = ceili(chip.remaining)
	if seconds == chip.seconds_shown:
		return
	chip.seconds_shown = seconds
	chip.seconds_label.text = "%ds" % seconds
	if not animate:
		return
	Juice.punch(chip.seconds_label, _fx().tick_punch)


func _pop_in(chip: Chip) -> void:
	if not is_inside_tree():
		return
	Juice.pop(chip.panel, _fx().chip_pop)


func _discard_now(chip: Chip) -> void:
	_stop_tweens(chip)
	if chip.panel.get_parent() == self:
		remove_child(chip.panel)
	chip.panel.queue_free()
	_chips.erase(chip.effect_name)


static func _stop_tweens(chip: Chip) -> void:
	Juice.stop(chip.panel, &"scale")
	Juice.stop(chip.seconds_label, &"scale")


func _fx() -> EffectsJuice:
	return JuiceProfile.resolve(juice).effects


static func _center_pivot(control: Control) -> void:
	control.pivot_offset = control.size * 0.5


# --- Editor preview ---

## The strip has no resting state to show: chips come and go through the tool buttons.
func _preview_values() -> Array:
	return []


func _apply_preview() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _preview_add_effect() -> void:
	if not _preview.allows_action():
		return
	_preview_serial += 1
	add_effect("preview_%d" % _preview_serial, preview_title, preview_sender, preview_seconds)


func _preview_remove_oldest() -> void:
	if _preview.allows_action() and not _chips.is_empty():
		remove_effect(_chips.keys()[0])


## `clear()` removes every child, so it only runs on a previewing strip, never on an
## inert one whose children could belong to the edited scene.
func _preview_clear() -> void:
	if _preview.allows_action():
		clear()
