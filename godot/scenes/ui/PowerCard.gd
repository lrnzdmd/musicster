@tool
class_name PowerCard
extends PanelContainer

## One big, clickable power ("disturbance") card for the Musicabanda power bar:
## title, short description and the price in coin dots. The whole card is the
## button. The caller owns every text (already translated) and pushes the live
## numbers through `set_state()` each frame; this script derives ONE of four
## states from them, picks the matching theme roles and animates transforms.
## How a role looks lives in the theme (neo-dark.tres / neo-light.tres).
##
## Setters are idempotent and cheap: `set_state()` may run every frame, it only
## re-styles when the derived state changes. Calls made before the node is in the
## tree only record state; _ready() then applies it without animating.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

## The player clicked a READY card.
signal activated(effect_name: String)
## The mouse entered a READY card: `cost` is what clicking would spend.
signal hovered(effect_name: String, cost: int)
## The mouse left a card that had emitted `hovered`, or the card stopped being READY.
signal unhovered(effect_name: String)

enum State {
	## Affordable and allowed: clickable.
	READY,
	## Recharging after a use: a shrinking bar and a countdown.
	COOLDOWN,
	## Not enough tokens.
	POOR,
	## Not usable for another reason (e.g. not your moment): dimmed, silent.
	LOCKED,
}

## More dots than this would overflow a 170 px card; the number still shows the real cost.
const MAX_COIN_DOTS: int = 6
const COIN_SIZE: float = 14.0

const CARD_ROLES: Dictionary[State, StringName] = {
	State.READY: &"PowerCard",
	State.COOLDOWN: &"PowerCardDim",
	State.POOR: &"PowerCardDim",
	State.LOCKED: &"PowerCardDim",
}
const CARD_ROLES_COMPACT: Dictionary[State, StringName] = {
	State.READY: &"PowerCardCompact",
	State.COOLDOWN: &"PowerCardDimCompact",
	State.POOR: &"PowerCardDimCompact",
	State.LOCKED: &"PowerCardDimCompact",
}
const ROLE_CARD_HOVER: StringName = &"PowerCardHover"
const ROLE_CARD_HOVER_COMPACT: StringName = &"PowerCardHoverCompact"
const ROLE_TITLE: StringName = &"PowerTitle"
const ROLE_TITLE_DIM: StringName = &"PowerTitleDim"
## The same, a step smaller, for a title with a word too long for the card ("PARAORECCHIE").
const ROLE_TITLE_SMALL: StringName = &"PowerTitleSmall"
const ROLE_TITLE_DIM_SMALL: StringName = &"PowerTitleDimSmall"
const ROLE_TITLE_COMPACT: StringName = &"PowerTitleCompact"
const ROLE_TITLE_DIM_COMPACT: StringName = &"PowerTitleDimCompact"
## Room the card's padding takes from the title width.
const TITLE_PADDING: float = 24.0
const ROLE_DESCRIPTION: StringName = &"PowerDesc"
const ROLE_DESCRIPTION_DIM: StringName = &"PowerDescDim"
const ROLE_DESCRIPTION_COMPACT: StringName = &"PowerDescCompact"
const ROLE_DESCRIPTION_DIM_COMPACT: StringName = &"PowerDescDimCompact"
const ROLE_COST: StringName = &"PowerCost"
const ROLE_COST_SPEND: StringName = &"PowerCostSpend"
const ROLE_COST_OFF: StringName = &"PowerCostOff"
const ROLE_COST_COMPACT: StringName = &"PowerCostCompact"
const ROLE_COST_SPEND_COMPACT: StringName = &"PowerCostSpendCompact"
const ROLE_COST_OFF_COMPACT: StringName = &"PowerCostOffCompact"
const ROLE_COIN: StringName = &"PowerCoin"
const ROLE_COIN_SPEND: StringName = &"PowerCoinSpend"
const ROLE_COIN_OFF: StringName = &"PowerCoinOff"
const ROLE_CAPTION_RECHARGE: StringName = &"PowerCaptionRecharge"
const ROLE_CAPTION_POOR: StringName = &"PowerCaptionPoor"
const ROLE_CAPTION_COMPACT: StringName = &"PowerCaptionCompact"

@export_group("Juice override (this node only)")
## Overrides the project juice profile for this card; empty uses `data/juice/default.tres`.
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the card to life in the editor so its states and animations can be tuned without
## a match. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_title: String = "Vuvuzela"
@export_multiline var preview_description: String = "Copre il brano per 6 secondi"
@export_range(0, 9) var preview_cost: int = 2
## The state the card shows; the preview feeds `set_state()` the numbers that produce it.
@export var preview_state: State = State.READY
## Share of the recharge still to go, for the COOLDOWN state.
@export_range(0.0, 1.0, 0.01) var preview_cooldown_left: float = 0.6
@export_tool_button("Punch (used)", "Play") var _preview_punch_button: Callable = _preview_punch
@export_tool_button("Hover in / out", "Play") var _preview_hover_button: Callable = _preview_toggle_hover
@export_tool_button("Recharge to ready", "Reload") var _preview_recharge_button: Callable = _preview_recharge

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

var effect_name: String = ""

var _title: String = ""
var _description: String = ""
var _cost: int = 0
var _cooldown_left: float = 0.0
var _cooldown_total: float = 0.0
var _target_state: State = State.LOCKED
var _state: State = State.LOCKED
var _state_known: bool = false
var _cooldown_seconds_shown: int = -1
var _mouse_inside: bool = false
var _hover_active: bool = false
var _is_built: bool = false
var _compact: bool = false
var _coins: Array[Panel] = []

@onready var _column: VBoxContainer = %Column
@onready var _compact_header: HBoxContainer = %CompactHeader
@onready var _title_label: Label = %Title
@onready var _description_label: Label = %Description
## The price sits on an ink plate, like the year on the card's banner.
@onready var _footer: VBoxContainer = %Footer
@onready var _cost_plate: PanelContainer = %CostPlate
@onready var _cost_row: HBoxContainer = %CostRow
@onready var _coins_box: HBoxContainer = %Coins
@onready var _cost_label: Label = %CostLabel
@onready var _cooldown_bar: ProgressBar = %CooldownBar
@onready var _caption: Label = %Caption


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_build()
	_preview.sync(preview_enabled)


func _build() -> void:
	if _is_built:
		return
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	visibility_changed.connect(_on_visibility_changed)
	resized.connect(_update_pivot)
	_update_pivot()
	_is_built = true
	if _compact:
		_apply_compact()
	_refresh_texts()
	_rebuild_coins()
	_enter_state(_target_state, false)
	if _state == State.COOLDOWN:
		_refresh_cooldown()


## Text and price of the power. `title` and `description` are already translated.
func setup(p_effect_name: String, title: String, description: String, cost: int) -> void:
	effect_name = p_effect_name
	_title = title
	_description = description
	_cost = maxi(cost, 0)
	if not _is_built:
		return
	_refresh_texts()
	_rebuild_coins()
	_apply_look()


## A new price for the same power, safe to call every frame (only a change repaints). A hovered
## card tells the wallet the new spend.
func set_cost(cost: int) -> void:
	var value: int = maxi(cost, 0)
	if value == _cost:
		return
	_cost = value
	if not _is_built:
		return
	_refresh_texts()
	_rebuild_coins()
	_apply_look()
	if _hover_active:
		hovered.emit(effect_name, _cost)


## Switches between normal vertical card (170x150) and compact horizontal card (185x68).
func set_compact(is_compact: bool) -> void:
	if _compact == is_compact:
		return
	_compact = is_compact
	if not _is_built:
		return
	_apply_compact()
	_rebuild_coins()
	_apply_look()


func _apply_compact() -> void:
	if _compact:
		custom_minimum_size = Vector2(180, 74)
		if _cost_plate.get_parent() != _compact_header:
			_cost_plate.reparent(_compact_header)
		if _title_label.get_parent() != _compact_header:
			_title_label.reparent(_compact_header)
		_compact_header.visible = true
		_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_cost_plate.size_flags_horizontal = Control.SIZE_SHRINK_END
		_description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_footer.custom_minimum_size.y = 0
		_column.add_theme_constant_override("separation", 2)
	else:
		custom_minimum_size = Vector2(170, 150)
		if _cost_plate.get_parent() != _footer:
			_cost_plate.reparent(_footer)
			_footer.move_child(_cost_plate, 0)
		if _title_label.get_parent() != _column:
			_title_label.reparent(_column)
			_column.move_child(_title_label, 0)
		_compact_header.visible = false
		_title_label.size_flags_horizontal = Control.SIZE_FILL
		_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_cost_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_footer.custom_minimum_size.y = 36
		_column.remove_theme_constant_override("separation")


## Live numbers, safe to call every frame. Cooldown wins over a poor wallet, which
## wins over `can_use`: a recharging card says so even when it is also unaffordable.
func set_state(tokens_available: int, cooldown_left: float, cooldown_total: float, can_use: bool) -> void:
	_cooldown_left = maxf(cooldown_left, 0.0)
	_cooldown_total = maxf(cooldown_total, 0.0)
	_target_state = _derive_state(tokens_available, can_use)
	if not _is_built:
		return
	if _target_state != _state or not _state_known:
		_enter_state(_target_state, true)
	if _state == State.COOLDOWN:
		_refresh_cooldown()


## Quick pop and flash, for when this power was used (by anyone).
func punch() -> void:
	if not _is_built:
		return
	_pop_scale(_fx().punch)
	Juice.flash(self, _fx().flash)


## The state the card is in right now, for the scene and for tests.
func get_state() -> State:
	return _state


func _derive_state(tokens: int, can_use: bool) -> State:
	if _cooldown_left > 0.0:
		return State.COOLDOWN
	if tokens < _cost:
		return State.POOR
	if not can_use:
		return State.LOCKED
	return State.READY


func _enter_state(next: State, animate: bool) -> void:
	var was_known: bool = _state_known
	var previous: State = _state
	_state = next
	_state_known = true
	if animate and was_known and previous == State.READY and next != State.READY and _hover_active:
		_hover_active = false
		unhovered.emit(effect_name)
		Juice.hover_out(self, _fx().hover)
	if animate and was_known and previous != State.READY and next == State.READY and _mouse_inside and not _hover_active:
		_hover_active = true
		hovered.emit(effect_name, _cost)
		Juice.hover_in(self, _fx().hover)
	_apply_look()
	# Recharged while the player was watching: a small nudge says "usable again".
	if animate and was_known and previous == State.COOLDOWN and next == State.READY:
		_pop_scale(_fx().ready_pop)


## Pushes the current state into roles and visibility. Never touches transforms.
func _apply_look() -> void:
	var is_ready: bool = _state == State.READY
	if _compact:
		theme_type_variation = ROLE_CARD_HOVER_COMPACT if _hover_active else CARD_ROLES_COMPACT[_state]
		_title_label.theme_type_variation = ROLE_TITLE_COMPACT if is_ready else ROLE_TITLE_DIM_COMPACT
		_description_label.theme_type_variation = ROLE_DESCRIPTION_COMPACT if is_ready else ROLE_DESCRIPTION_DIM_COMPACT
	else:
		theme_type_variation = ROLE_CARD_HOVER if _hover_active else CARD_ROLES[_state]
		var compact: bool = _title_needs_compact()
		if is_ready:
			_title_label.theme_type_variation = ROLE_TITLE_SMALL if compact else ROLE_TITLE
		else:
			_title_label.theme_type_variation = ROLE_TITLE_DIM_SMALL if compact else ROLE_TITLE_DIM
		_description_label.theme_type_variation = ROLE_DESCRIPTION if is_ready else ROLE_DESCRIPTION_DIM

	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_ready else Control.CURSOR_ARROW
	_cost_plate.visible = _state != State.COOLDOWN
	_cost_row.visible = _state != State.COOLDOWN
	_cooldown_bar.visible = _state == State.COOLDOWN

	if _compact:
		# In compact 2-row rack, the description is ALWAYS VISIBLE so players clearly know what each power does!
		_description_label.visible = true
		_caption.visible = _state == State.COOLDOWN
		if _state == State.COOLDOWN:
			_caption.theme_type_variation = ROLE_CAPTION_COMPACT
	else:
		_description_label.visible = true
		_caption.visible = _state == State.COOLDOWN or _state == State.POOR
		match _state:
			State.COOLDOWN:
				_caption.theme_type_variation = ROLE_CAPTION_RECHARGE
			State.POOR:
				_caption.theme_type_variation = ROLE_CAPTION_POOR
				_caption.text = tr("PWR_NOT_ENOUGH")

	var coin_role: StringName = ROLE_COIN_OFF
	var cost_role: StringName = ROLE_COST_OFF_COMPACT if _compact else ROLE_COST_OFF
	if is_ready:
		coin_role = ROLE_COIN_SPEND if _hover_active else ROLE_COIN
		cost_role = (ROLE_COST_SPEND_COMPACT if _compact else ROLE_COST_SPEND) if _hover_active else (ROLE_COST_COMPACT if _compact else ROLE_COST)
	for coin: Panel in _coins:
		coin.theme_type_variation = coin_role
	_cost_label.theme_type_variation = cost_role


## True when one word of the title is wider than the card or title exceeds 1 line easily.
func _title_needs_compact() -> bool:
	if _compact:
		return true
	var font: Font = get_theme_font(&"font", ROLE_TITLE)
	var font_size: int = get_theme_font_size(&"font_size", ROLE_TITLE)
	var room: float = custom_minimum_size.x - TITLE_PADDING
	if font == null or room <= 0.0:
		return false
	var total_w: float = font.get_string_size(_title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if total_w > room * 1.25:
		return true
	for word: String in _title.to_upper().split(" ", false):
		if font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > room:
			return true
	return false


func _refresh_texts() -> void:
	_title_label.text = _title.to_upper()
	_description_label.text = _description
	_cost_label.text = str(_cost)
	tooltip_text = _description


## One dot per token of the price, up to what fits in the card.
func _rebuild_coins() -> void:
	var wanted: int = 1 if _compact else mini(_cost, MAX_COIN_DOTS)
	for old_coin: Panel in _coins:
		_coins_box.remove_child(old_coin)
		old_coin.queue_free()
	_coins.clear()
	var dot_size: float = 10.0 if _compact else COIN_SIZE
	if _compact:
		_coins_box.add_theme_constant_override("separation", 2)
		_cost_row.add_theme_constant_override("separation", 3)
	else:
		_coins_box.remove_theme_constant_override("separation")
		_cost_row.remove_theme_constant_override("separation")
	for index: int in wanted:
		var coin: Panel = Panel.new()
		coin.custom_minimum_size = Vector2(dot_size, dot_size)
		coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_coins_box.add_child(coin)
		_coins.append(coin)


## Bar and countdown text; only writes what actually changed this frame.
func _refresh_cooldown() -> void:
	var fraction: float = clampf(_cooldown_left / _cooldown_total, 0.0, 1.0) if _cooldown_total > 0.0 else 0.0
	if not is_equal_approx(_cooldown_bar.value, fraction):
		_cooldown_bar.value = fraction
	var seconds: int = ceili(_cooldown_left)
	if seconds == _cooldown_seconds_shown:
		return
	_cooldown_seconds_shown = seconds
	_caption.text = EditorPreview.tr_format(self, &"PWR_RECHARGE", seconds)


func _on_gui_input(event: InputEvent) -> void:
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event == null or not mouse_event.pressed:
		return
	if mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _state != State.READY:
		return
	punch()
	activated.emit(effect_name)


func _on_mouse_entered() -> void:
	_mouse_inside = true
	if not _is_built or _state != State.READY or _hover_active:
		return
	_hover_active = true
	_apply_look()
	Juice.hover_in(self, _fx().hover)
	hovered.emit(effect_name, _cost)


func _on_mouse_exited() -> void:
	_mouse_inside = false
	_end_hover()


## A hidden card never receives mouse_exited, which would leave the wallet preview stuck.
func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		return
	_mouse_inside = false
	_end_hover()


func _end_hover() -> void:
	if not _hover_active:
		return
	_hover_active = false
	if _is_built:
		_apply_look()
		Juice.hover_out(self, _fx().hover)
	unhovered.emit(effect_name)


func _rest_scale() -> Vector2:
	return Vector2.ONE * (_fx().hover.scale if _hover_active else 1.0)


## Kick the scale up (absolute `spec.scale`) and let it settle back on whatever the card
## rests at, hovered or not.
func _pop_scale(spec: PunchSpec) -> void:
	Juice.tween_from(self, ^"scale", Vector2.ONE * spec.scale, _rest_scale(), spec.tween)


## Growing from the bottom edge keeps the card standing on its shadow.
func _update_pivot() -> void:
	pivot_offset = Vector2(size.x * 0.5, size.y)


func _fx() -> PowerCardJuice:
	return JuiceProfile.resolve(juice).power_card


# --- Editor preview ---

## Cooldown length used to turn `preview_cooldown_left` into seconds.
const PREVIEW_COOLDOWN_TOTAL: float = 10.0

func _preview_values() -> Array:
	return [preview_title, preview_description, preview_cost, preview_state, preview_cooldown_left]


## Drives the card through its public API, exactly as a game scene does: the wanted state
## is turned into the numbers that `set_state()` derives it from.
func _apply_preview() -> void:
	_build()
	setup("preview", preview_title, preview_description, preview_cost)
	var tokens: int = preview_cost
	var cooldown_left: float = 0.0
	var can_use: bool = true
	match preview_state:
		State.COOLDOWN:
			cooldown_left = PREVIEW_COOLDOWN_TOTAL * maxf(preview_cooldown_left, 0.01)
		State.POOR:
			tokens = preview_cost - 1
		State.LOCKED:
			can_use = false
	set_state(tokens, cooldown_left, PREVIEW_COOLDOWN_TOTAL, can_use)


func _preview_punch() -> void:
	if _preview.allows_action():
		punch()


## The mouse never reaches a node in the editor viewport, so the hover is simulated.
func _preview_toggle_hover() -> void:
	if not _preview.allows_action():
		return
	if _hover_active:
		_on_mouse_exited()
	else:
		_on_mouse_entered()


## From recharging to ready, which plays the "usable again" nudge.
func _preview_recharge() -> void:
	if not _preview.allows_action():
		return
	preview_state = State.COOLDOWN
	_preview.refresh()
	preview_state = State.READY
	_preview.refresh()
