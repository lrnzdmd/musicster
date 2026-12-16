@tool
class_name PulsePips
extends HBoxContainer

## A row of pips that pulse in turn, timed by JuiceProfile.modals.
##
## "The table is waiting" (pause overlay) and "searching for rooms" (play modal): `count` note
## glyphs light up one after the other, the vinyl/audio motif. The pips are generated here, not
## saved in the scene, and wear the `PausePip` theme role. The timing is `ModalJuice.pip_pulse`,
## `pip_dim_alpha` and `pip_stagger`.
##
## Inert in the editor: the pips show, nothing animates.

## Channel of the pulse on every pip (see `Juice`).
const CH_PULSE: StringName = &"pip_pulse"

## Profile to read from; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile = null
## How many pips the row holds.
@export_range(1, 8) var count: int = 3:
	set(value):
		count = clampi(value, 1, 8)
		_rebuild()
## The glyph of each pip (a musical note, never a card suit).
@export var glyph: String = "♪":
	set(value):
		glyph = value
		for pip: Label in _pips:
			pip.text = glyph
## Theme role of each pip label.
@export var pip_variation: StringName = &"PausePip":
	set(value):
		pip_variation = value
		for pip: Label in _pips:
			pip.theme_type_variation = pip_variation
## Starts pulsing as soon as the row enters the tree (never in the editor).
@export var autostart: bool = true

var _pips: Array[Label] = []
var _pulsing: bool = false

func _ready() -> void:
	_rebuild()
	if autostart:
		start()

func _exit_tree() -> void:
	_kill_tweens()

## Starts the loop: every pip dims, then lights up and dims again, each a beat after the last.
func start() -> void:
	if Engine.is_editor_hint() or not is_inside_tree():
		return
	_pulsing = true
	var fx: ModalJuice = JuiceProfile.resolve(juice).modals
	var n: int = _pips.size()
	for i in n:
		var pip: Label = _pips[i]
		pip.modulate.a = fx.pip_dim_alpha
		var tween: Tween = Juice.begin(pip, CH_PULSE).set_loops()
		tween.tween_interval(fx.pip_stagger * i)
		fx.pip_pulse.tween_property(tween, pip, ^"modulate:a", 1.0)
		fx.pip_pulse.tween_property(tween, pip, ^"modulate:a", fx.pip_dim_alpha)
		tween.tween_interval(fx.pip_stagger * (n - 1 - i))

## Stops the loop and leaves every pip fully lit.
func stop() -> void:
	_pulsing = false
	_kill_tweens()
	for pip: Label in _pips:
		pip.modulate.a = 1.0

func is_pulsing() -> bool:
	return _pulsing

func _kill_tweens() -> void:
	for pip: Label in _pips:
		if is_instance_valid(pip):
			Juice.stop(pip, CH_PULSE)

# Brings the generated pips to `count`; the loop restarts when it was running.
func _rebuild() -> void:
	if not is_inside_tree():
		return
	var was_pulsing: bool = _pulsing
	_kill_tweens()
	while _pips.size() > count:
		var extra: Label = _pips.pop_back()
		remove_child(extra)
		extra.queue_free()
	while _pips.size() < count:
		var pip: Label = Label.new()
		pip.name = "Pip%d" % (_pips.size() + 1)
		pip.text = glyph
		pip.theme_type_variation = pip_variation
		add_child(pip)
		_pips.append(pip)
	if was_pulsing:
		start()
