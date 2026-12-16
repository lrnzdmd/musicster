class_name GameRulesModal
extends BaseModal

## Modal overlay allowing players to customize match parameters (card targets, tokens, costs, fuzzy matching).
## Reusable across SinglePlayerModal, WaitingRoomScene, and PlayModal.
##
## Every row is a SettingRow instanced from one spec per mode, so the Classic rows and the
## Musicabanda/MusicQuiz rows cannot drift apart: a row is a label with an optional hint, a
## control (a stepper for small ranges, a slider for wide ones) and a dot that lights up when
## the value differs from the mode's default.

signal rules_confirmed(rules_dict: Dictionary)

@export var read_only: bool = false

const SETTING_ROW_SCENE: PackedScene = preload("res://scenes/ui/components/SettingRow.tscn")

## Ranges this wide or narrower get a "- value +" stepper; wider ones get a slider.
const STEPPER_MAX_SPAN: float = 10.0
const SCROLL_MIN_HEIGHT: float = 120.0
const SCROLL_MAX_HEIGHT: float = 560.0
## Keys edited as a whole percentage but stored as a fraction (0.65 is shown as 65%).
const FRACTION_KEYS: Array[String] = ["fuzzy_tolerance", "crazy_scale_factor", "band_scale"]

@onready var header: ModalHeader = %Header
@onready var read_only_chip: PanelContainer = %ReadOnlyChip
@onready var rules_scroll: ScrollContainer = %RulesScroll
@onready var rules_vbox: VBoxContainer = %RulesVBox
@onready var reset_btn: Button = %ResetButton
@onready var tutorial_btn: Button = %TutorialButton
@onready var cancel_btn: Button = %CancelButton
@onready var confirm_btn: Button = %ConfirmButton

# The Classic rules, always built (hidden where the mode does not use them).
var timeline_length_row: SettingRow
var anchor_cards_row: SettingRow
var starting_tokens_row: SettingRow
var trade_cost_row: SettingRow
var skip_cost_row: SettingRow
var naming_reward_row: SettingRow
var fuzzy_tolerance_row: SettingRow
## The fuzzy-tolerance slider itself. Its parent is the row, so `.get_parent().visible` tells
## whether the rule applies to the mode (the mode tests read it that way).
var fuzzy_tolerance_slider: Range

var _initial_rules: Dictionary = {}
## The MusicQuiz / Musicabanda rows, by rule key.
var _quiz_sliders: Dictionary = {}
var _sections: Dictionary = {}
var _section_rows: Dictionary = {}
var _defaults: Dictionary = {}

func _ready() -> void:
	super._ready()
	header.close_pressed.connect(close)
	header.kicker = GameRules.active_mode.mode_name
	_build_sections()
	_build_rows()
	_defaults = GameRules.active_mode.get_script().new().to_dict()

	cancel_btn.pressed.connect(close)
	reset_btn.pressed.connect(_on_reset_pressed)
	if tutorial_btn:
		tutorial_btn.pressed.connect(func() -> void:
			Tutorials.show_intro(GameRules.active_mode.tutorial_id(), true)
		)
	confirm_btn.pressed.connect(_on_confirm_pressed)

	if _initial_rules.is_empty():
		_load_from_active_rules()
	else:
		_apply_dict_to_ui(_initial_rules)

	_apply_read_only(read_only)
	_update_section_visibility()
	_fit_scroll_height.call_deferred()

func setup(custom_rules: Dictionary = {}, is_read_only: bool = false) -> void:
	read_only = is_read_only
	_initial_rules = custom_rules
	if is_inside_tree():
		if _initial_rules.is_empty():
			_load_from_active_rules()
		else:
			_apply_dict_to_ui(_initial_rules)
		_apply_read_only(read_only)

# --- Building ---------------------------------------------------------------------------------

func _build_sections() -> void:
	for id: String in ["victory", "turn", "points", "tokens", "powers", "guess"]:
		var section: VBoxContainer = VBoxContainer.new()
		section.add_theme_constant_override("separation", 14)
		var title: Label = Label.new()
		title.theme_type_variation = &"ModalSection"
		title.text = tr("RULES_SECTION_%s" % id.to_upper())
		section.add_child(title)
		var rows: VBoxContainer = VBoxContainer.new()
		rows.add_theme_constant_override("separation", 14)
		section.add_child(rows)
		rules_vbox.add_child(section)
		_sections[id] = section
		_section_rows[id] = rows

## The mode decides which rows exist (`uses_classic_rules`, `target_rule`, `shows_fuzzy_rule`,
## `rule_fields`): this modal never asks which mode is active.
func _build_rows() -> void:
	var mode: BaseGameMode = GameRules.active_mode
	var classic: bool = mode.uses_classic_rules()
	var target: Array = mode.target_rule()

	# Classic rows, always built so the fields below always exist.
	timeline_length_row = _add_row("victory", "timeline_length", "RULES_WIN_CARDS", "RULES_HINT_WIN_CARDS", 5, 20)
	anchor_cards_row = _add_row("victory", "starting_anchor_cards", "RULES_ANCHOR_CARDS", "RULES_HINT_ANCHOR", 1, 3)
	starting_tokens_row = _add_row("tokens", "starting_tokens", "RULES_STARTING_TOKENS", "RULES_HINT_STARTING_TOKENS", 0, 5)
	trade_cost_row = _add_row("tokens", "trade_cost", "RULES_TRADE_COST", "RULES_HINT_TRADE", 1, 5)
	skip_cost_row = _add_row("tokens", "skip_cost", "RULES_SKIP_COST", "RULES_HINT_SKIP", 0, 3)
	naming_reward_row = _add_row("tokens", "naming_reward_tokens", "RULES_NAMING_REWARD", "RULES_HINT_NAMING", 0, 3)
	fuzzy_tolerance_row = _add_row("guess", "fuzzy_tolerance", "RULES_FUZZY_TOLERANCE", "RULES_HINT_TOLERANCE", 50, 95, 5.0)
	fuzzy_tolerance_slider = fuzzy_tolerance_row.control as Range

	timeline_length_row.visible = not target.is_empty()
	if not target.is_empty():
		timeline_length_row.label_text = tr(target[0]).trim_suffix(":")
		timeline_length_row.hint_text = tr(target[1]) if not str(target[1]).is_empty() else ""
		timeline_length_row.min_value = target[2]
		timeline_length_row.max_value = target[3]
	fuzzy_tolerance_row.visible = mode.shows_fuzzy_rule()
	if not classic:
		# Points modes: the Classic token rows do not apply.
		for rule: SettingRow in [anchor_cards_row, starting_tokens_row, trade_cost_row, skip_cost_row, naming_reward_row]:
			rule.visible = false
		fuzzy_tolerance_row.max_value = 100
	for field: Array in mode.rule_fields():
		_quiz_sliders[field[1]] = _add_row(field[0], field[1], field[2], "", field[3], field[4])

## One rule: a SettingRow (stepper for a small span, slider for a wide one) in its section.
func _add_row(section_id: String, key: String, label_key: String, hint_key: String, lo: float, hi: float, step_value: float = 1.0) -> SettingRow:
	var row: SettingRow = SETTING_ROW_SCENE.instantiate() as SettingRow
	row.kind = SettingRow.Kind.STEPPER if hi - lo <= STEPPER_MAX_SPAN else SettingRow.Kind.SLIDER
	row.label_text = tr(label_key).trim_suffix(":")
	row.hint_text = tr(hint_key) if not hint_key.is_empty() else ""
	row.min_value = lo
	row.max_value = hi
	row.step = step_value
	row.suffix = "%" if FRACTION_KEYS.has(key) else ""
	row.set_meta("rule_key", key)
	row.value_changed.connect(func(_v: float) -> void:
		SoundManager.play_chip_clack()
		_update_changed_marks()
	)
	_section_rows[section_id].add_child(row)
	return row

func _update_section_visibility() -> void:
	for id: String in _sections:
		var any_visible: bool = false
		for row: Node in (_section_rows[id] as Node).get_children():
			if (row as Control).visible:
				any_visible = true
		(_sections[id] as Control).visible = any_visible

## The scroll holds the rows' real height up to a cap; past it, the rows scroll.
func _fit_scroll_height() -> void:
	var wanted: float = rules_vbox.get_combined_minimum_size().y
	rules_scroll.custom_minimum_size.y = clampf(wanted, SCROLL_MIN_HEIGHT, SCROLL_MAX_HEIGHT)

# --- Values -----------------------------------------------------------------------------------

func _all_rows() -> Array[SettingRow]:
	var rows: Array[SettingRow] = [
		timeline_length_row, anchor_cards_row, starting_tokens_row,
		trade_cost_row, skip_cost_row, naming_reward_row, fuzzy_tolerance_row,
	]
	for row: SettingRow in _quiz_sliders.values():
		rows.append(row)
	return rows

func _load_from_active_rules() -> void:
	_apply_dict_to_ui(GameRules.get_active_mode_dict())

## Sets one row from a rules dictionary; fractions are shown as whole percentages.
func _set_row(row: SettingRow, d: Dictionary, fallback: float) -> void:
	var key: String = row.get_meta("rule_key")
	var raw: float = float(d.get(key, fallback))
	if FRACTION_KEYS.has(key):
		raw = round(raw * 100.0)
	# Loading a value is not a change by the player: no click, no signal.
	row.set_value_no_signal(raw)

func _apply_dict_to_ui(d: Dictionary) -> void:
	if d.is_empty():
		return
	_set_row(timeline_length_row, d, 10.0)
	_set_row(anchor_cards_row, d, 1.0)
	_set_row(starting_tokens_row, d, 2.0)
	_set_row(trade_cost_row, d, 3.0)
	_set_row(skip_cost_row, d, 1.0)
	_set_row(naming_reward_row, d, 1.0)
	_set_row(fuzzy_tolerance_row, d, 0.70)
	for row: SettingRow in _quiz_sliders.values():
		_set_row(row, d, row.min_value)
	_update_changed_marks()

## Lights the dot of every rule that differs from the mode's default.
func _update_changed_marks() -> void:
	if _defaults.is_empty():
		return
	for row: SettingRow in _all_rows():
		var key: String = row.get_meta("rule_key")
		var default_value: float = float(_defaults.get(key, row.value))
		if FRACTION_KEYS.has(key):
			default_value = round(default_value * 100.0)
		row.modified = not is_equal_approx(row.value, default_value)

func _apply_read_only(is_ro: bool) -> void:
	for row: SettingRow in _all_rows():
		row.editable = not is_ro
	reset_btn.visible = not is_ro
	confirm_btn.visible = not is_ro
	read_only_chip.visible = is_ro
	if is_ro:
		cancel_btn.text = tr("RM_CLOSE")

func _on_reset_pressed() -> void:
	SoundManager.play_chip_clack()
	var defaults: BaseGameMode = GameRules.active_mode.get_script().new()
	_apply_dict_to_ui(defaults.to_dict())

func _on_confirm_pressed() -> void:
	SoundManager.play_card_place()
	var rules: Dictionary = {
		"timeline_length": int(timeline_length_row.value),
		"starting_anchor_cards": int(anchor_cards_row.value),
		"starting_tokens": int(starting_tokens_row.value),
		"trade_cost": int(trade_cost_row.value),
		"skip_cost": int(skip_cost_row.value),
		"naming_reward_tokens": int(naming_reward_row.value),
		"fuzzy_tolerance": float(fuzzy_tolerance_row.value) / 100.0,
	}
	if not GameRules.active_mode.uses_classic_rules():
		rules = GameRules.get_active_mode_dict()
		rules["timeline_length"] = int(timeline_length_row.value)
		if GameRules.active_mode.shows_fuzzy_rule():
			rules["fuzzy_tolerance"] = float(fuzzy_tolerance_row.value) / 100.0
	for key: String in _quiz_sliders:
		var value: float = (_quiz_sliders[key] as SettingRow).value
		rules[key] = value / 100.0 if FRACTION_KEYS.has(key) else value
	GameRules.apply_custom_rules(rules)
	rules_confirmed.emit(rules)
	close()
