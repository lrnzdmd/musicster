@tool
class_name TimelineSlot
extends Control

## Drop slot for the MUSICSTER timeline.
## A slot has two shapes:
## - collapsed: a small pulsing square with a [+], so a long timeline does not read as a
##   wall of card-sized empty frames
## - expanded: card-sized, the real drop target, with the dashed outline, the hover fill
##   and a bigger [+]
## TimelineView picks the one slot nearest to the mouse and calls set_expanded(); the slot
## only owns how each shape looks and how it animates between them. A slot carrying a bet
## is always expanded (the token needs the room) and a disabled slot never is.
## It also hosts the placed preview panel and the BetToken that marks a bet on it.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

signal slot_clicked(index: int)
signal slot_hovered(slot: TimelineSlot)
signal slot_unhovered(slot: TimelineSlot)
signal card_hovered(slot: TimelineSlot, card: Control)
signal card_unhovered(slot: TimelineSlot, card: Control)
signal card_placed(slot: TimelineSlot, card: Control)

enum State {
	IDLE,
	HIGHLIGHTED,
	PLACED,
	CHALLENGED
}

const COLLAPSED_SIZE: Vector2 = Vector2(44.0, 44.0)
const DASH_LEN: float = 8.0
const STROKE_WIDTH: float = 3.5
## The card's corner radius as a share of its width (card_neo.gdshader: 38/500).
const CARD_RADIUS_RATIO: float = 38.0 / 500.0
const MIN_CORNER_RADIUS: float = 5.0
const CORNER_SEGMENTS: int = 8
## Colours come from the theme type `TimelineSlot` (both shipped themes declare it):
##  - `rest`: dashed outline at rest;
##  - `highlight`: outline, [+] and translucent fill while the slot is highlighted;
##  - `plus_rest`: the [+] at rest. The theme's [+] is white at 40 % alpha, which vanishes in
##    a 44 px square on the dark table; tinting it keeps it in the outline's colour.
## Neo Dark uses electric yellow; Neo Light uses royal purple, which keeps AAA contrast on
## its warm bone table and matches the timeline header.
const THEME_TYPE: StringName = &"TimelineSlot"
const HIGHLIGHT_BG_ALPHA: float = 0.28
const DISABLED_ALPHA: float = 0.35

## The fold's undershoot must never squash the square to nothing.
const MIN_EXTENT: float = 24.0

# Juice channels, all bound to the slot itself (open/fold timings, pulse and highlight numbers
# live in `SlotJuice`).
const CHANNEL_WIDTH: StringName = &"slot_width"
const CHANNEL_HEIGHT: StringName = &"slot_height"
const CHANNEL_HIGHLIGHT: StringName = &"slot_highlight"
const CHANNEL_CLICK: StringName = &"slot_click"

@export var slot_index: int = 0
@export var is_active: bool = true
@export var has_bet: bool = false
## Size when expanded. TimelineView sets it to its card size before the slot enters the tree;
## (0, 0) = the table card of `data/look/layout.tres`, the size a slot opens to on the table.
@export var full_size: Vector2 = Vector2.ZERO

var _is_highlighted: bool = false
@export var is_highlighted: bool:
	get:
		return _is_highlighted
	set(val):
		if EditorPreview.is_inert(preview_enabled):
			_is_highlighted = val
			return
		set_highlight(val)

var _is_placed: bool = false
@export var is_placed: bool:
	get:
		return _is_placed
	set(val):
		if EditorPreview.is_inert(preview_enabled):
			_is_placed = val
			return
		set_placed(val)

@export_group("Juice override (this node only)")
## Overrides the project juice profile for this slot; empty uses `data/juice/default.tres`.
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the slot to life in the editor so its shapes and animations can be tuned without
## a match. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
## Card-sized drop target instead of the small pulsing square.
@export var preview_expanded: bool = false
@export var preview_highlighted: bool = false
@export var preview_active: bool = true
## Shifts the pulse phase, as neighbouring slots do on the timeline.
@export_range(0, 20) var preview_index: int = 0
## An opponent's bet on this slot; empty = no bet.
@export var preview_bet_name: String = ""
@export var preview_bet_color: Color = Color(1.0, 0.165, 0.427)
@export_range(0, 9) var preview_bet_seq: int = 1
@export_tool_button("Open / fold", "Play") var _preview_open_button: Callable = _preview_toggle_open
@export_tool_button("Highlight on / off", "Play") var _preview_highlight_button: Callable = _preview_toggle_highlight
@export_tool_button("Click punch", "Play") var _preview_click_button: Callable = _preview_click

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
var _is_built: bool = false

var current_state: State = State.IDLE

@onready var body: Control = get_node_or_null("Body")
@onready var outline: Control = %Outline if has_node("%Outline") else get_node_or_null("Outline")
@onready var plus_icon: Label = %PlusIcon if has_node("%PlusIcon") else get_node_or_null("PlusIcon")
@onready var placed_preview: Control = %PlacedPreview if has_node("%PlacedPreview") else get_node_or_null("PlacedPreview")
## The marker of the bet this slot carries (a square token on the bettor's colour).
@onready var bet_token: BetToken = %BetToken if has_node("%BetToken") else get_node_or_null("BetToken") as BetToken
@onready var tape_top_left: PanelContainer = get_node_or_null("TapeTopLeft")
@onready var tape_bottom_right: PanelContainer = get_node_or_null("TapeBottomRight")

# Compatibility alias for test suites and external controllers
@onready var slot_btn: Control = %PlusIcon if has_node("%PlusIcon") else get_node_or_null("PlusIcon")

var current_card: Control = null
var current_bg_alpha: float = 0.0
var current_border_color: Color = Color.TRANSPARENT
var _is_hovered: bool = false

## What TimelineView asked for. is_expanded() also folds in bet and disabled state.
var _expand_requested: bool = false
## Shape the extent tweens are heading to (or already at).
var _shape_expanded: bool = false
var _pulse_weight: float = 0.0
var _plus_highlight_scale: float = 1.0

func _get_color_resting() -> Color:
	return get_theme_color(&"rest", THEME_TYPE)

func _get_color_highlight() -> Color:
	return get_theme_color(&"highlight", THEME_TYPE)

func _get_plus_rest_color() -> Color:
	return get_theme_color(&"plus_rest", THEME_TYPE)

func _get_plus_highlight_color() -> Color:
	return _get_color_highlight()

func _get_fill_color(alpha: float) -> Color:
	var base: Color = _get_color_highlight()
	base.a = alpha
	return base

## Re-reads the theme colours. Called on NOTIFICATION_THEME_CHANGED, which fires whenever the
## slot's own or an ancestor's theme changes (ThemeManager assigns one to every Control).
func _apply_theme_colors() -> void:
	# A highlight fade still running would land on the old theme's colour: re-aim it.
	if Juice.running(self, CHANNEL_HIGHLIGHT) != null:
		_update_highlight()
		return
	current_border_color = _get_color_highlight() if _is_highlighted else _get_color_resting()
	if plus_icon:
		plus_icon.modulate = _get_plus_highlight_color() if _is_highlighted else _get_plus_rest_color()
	if outline:
		outline.queue_redraw()

func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		set_process(false)
		return
	_build()
	_preview.sync(preview_enabled)

func _build() -> void:
	if _is_built:
		return
	_is_built = true
	_shape_expanded = is_expanded()
	_set_extent(_expanded_size() if _shape_expanded else COLLAPSED_SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_sync_pivots()
	current_border_color = _get_color_resting()
	if plus_icon:
		plus_icon.modulate = _get_plus_rest_color()

	if tape_bottom_right:
		tape_bottom_right.position = Vector2(size.x - 36.0, size.y - 24.0)

	if outline:
		outline.draw.connect(_on_outline_draw)
		outline.mouse_filter = Control.MOUSE_FILTER_PASS

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

	_update_placed_state()
	_update_highlight()
	_update_body_look()
	_update_pulse_processing()

func _notification(what: int) -> void:
	if not _is_built:
		return
	if what == NOTIFICATION_THEME_CHANGED:
		_apply_theme_colors()
		return
	if what != NOTIFICATION_RESIZED:
		return
	_sync_pivots()
	_apply_plus_scale()
	if tape_bottom_right:
		tape_bottom_right.position = Vector2(size.x - 36.0, size.y - 24.0)

func _exit_tree() -> void:
	if not _is_built:
		return
	Juice.stop(self, CHANNEL_HIGHLIGHT)
	# A half-run tween must not leave the slot stuck between the two shapes if it re-enters
	# the tree later.
	_kill_shape_tweens()
	_set_extent(_expanded_size() if _shape_expanded else COLLAPSED_SIZE)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if is_active and not _is_placed:
			_on_button_pressed()

func _on_button_pressed() -> void:
	if not is_active or _is_placed:
		return

	if Engine.has_singleton("SoundManager") or has_node("/root/SoundManager"):
		SoundManager.play_chip_clack()

	# Scale around the middle, not the top-left corner, or the slot slides across
	# the table while it shrinks.
	pivot_offset = size * 0.5
	var fx: SlotJuice = _fx()
	var punch_tween: Tween = Juice.begin(self, CHANNEL_CLICK)
	fx.click_dip.tween_property(punch_tween, self, ^"scale", Vector2.ONE * fx.click_dip_scale)
	fx.click_settle.tween_property(punch_tween, self, ^"scale", Vector2.ONE)

	slot_clicked.emit(slot_index)

func setup(index: int, active: bool = true, bet_info: Variant = null) -> void:
	slot_index = index
	set_active(active)
	if bet_info != null and (
		(bet_info is Dictionary and not bet_info.is_empty()) or
		(bet_info is String and not (bet_info as String).is_empty())
	):
		set_bet(bet_info)
	else:
		clear_challenge()
	# A slot of a freshly built row appears in its final shape instead of animating into it.
	_refresh_shape(false)

## Enables or disables the slot after it was built (TimelineView does it when its
## `is_interactive` flips). A disabled slot is a dimmed, static square.
func set_active(active: bool) -> void:
	is_active = active
	if not active:
		_expand_requested = false
		_is_hovered = false
		if _is_highlighted:
			_is_highlighted = false
			if current_state == State.HIGHLIGHTED:
				current_state = State.IDLE
			_update_highlight()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_active else Control.CURSOR_ARROW
	_update_body_look()
	_refresh_shape(true)

## Opens the slot to full size (or folds it back to the small square). A disabled slot
## stays folded and a slot with a bet stays open, whatever is asked here.
func set_expanded(expanded: bool, animate: bool = true) -> void:
	_expand_requested = expanded
	_refresh_shape(animate)

func is_expanded() -> bool:
	if has_bet:
		return true
	return is_active and _expand_requested

## Width the slot has once every animation has settled and the mouse is elsewhere.
## TimelineView uses it to predict the row layout without depending on animation state.
func get_rest_width() -> float:
	return _expanded_size().x if has_bet else COLLAPSED_SIZE.x

func set_highlight(active: bool) -> void:
	_is_highlighted = active
	if not is_inside_tree() or has_bet or not is_active or _is_placed:
		return
	current_state = State.HIGHLIGHTED if active else State.IDLE
	_update_highlight()

func set_placed(active: bool) -> void:
	_is_placed = active
	if active:
		current_state = State.PLACED
	else:
		if current_state == State.PLACED:
			current_state = State.IDLE
	_update_placed_state()

func _update_placed_state() -> void:
	if placed_preview:
		placed_preview.visible = _is_placed
	if plus_icon:
		plus_icon.visible = (not _is_placed) and (not has_bet)
	if outline:
		outline.visible = not _is_placed
	if _is_placed:
		_is_highlighted = false
		current_bg_alpha = 0.0
		if outline:
			outline.queue_redraw()

func set_challenge(challenger_name: String, color_int: int = 0, seq_num: int = 0, face: AvatarDef = null) -> void:
	has_bet = true
	current_state = State.CHALLENGED
	if bet_token:
		# The colour is the one this player chose: data, not design. The token's shape, plate and
		# lines are the look of `BetToken`. A bet with no colour (0) gets the theme's neutral one.
		bet_token.show_bet(challenger_name, Color.hex(color_int | 0xFF) if color_int != 0 else Color(0.0, 0.0, 0.0, 0.0), seq_num, face)

	if plus_icon:
		plus_icon.visible = false
	_update_highlight()
	_update_body_look()
	_refresh_shape(true)

func clear_challenge() -> void:
	has_bet = false
	if current_state == State.CHALLENGED:
		current_state = State.IDLE
	if bet_token:
		bet_token.hide_bet()
	if plus_icon and not _is_placed:
		plus_icon.visible = true
	_update_highlight()
	_update_body_look()
	_refresh_shape(true)

func set_bet(bet_data: Variant) -> void:
	var badge_name: String = ""
	var seq_num: int = 0
	var color_int: int = 0
	var face: AvatarDef = null

	if bet_data is Dictionary:
		badge_name = str(bet_data.get("name", bet_data.get("peer_id", "P?")))
		seq_num = int(bet_data.get("seq", 0))
		color_int = int(bet_data.get("color", 0))
		# The bettor's avatar face goes on the token's plate.
		if bet_data.has("peer_id") and not Engine.is_editor_hint():
			face = Avatars.def_for_peer(int(bet_data["peer_id"]))
	elif bet_data is String:
		var text_str: String = bet_data as String
		if "#" in text_str:
			var parts: PackedStringArray = text_str.split("#")
			badge_name = parts[0].strip_edges()
			seq_num = int(parts[1])
		else:
			badge_name = text_str
			seq_num = 0

	set_challenge(badge_name, color_int, seq_num, face)

func clear_bet() -> void:
	clear_challenge()

func set_magnetic_highlight(active: bool) -> void:
	set_highlight(active)

# --- Shape (collapsed square <-> card-sized slot) ---

## Moves the slot to the shape is_expanded() asks for. Does nothing when it is already
## there or heading there, so a flickering request never stacks tweens.
func _refresh_shape(animate: bool) -> void:
	var expanded: bool = is_expanded()
	if animate and is_inside_tree() and expanded == _shape_expanded:
		return
	_shape_expanded = expanded
	_kill_shape_tweens()
	var target: Vector2 = _expanded_size() if expanded else COLLAPSED_SIZE
	if animate and is_inside_tree():
		var fx: SlotJuice = _fx()
		_tween_extent(CHANNEL_WIDTH, _set_extent_width, custom_minimum_size.x, target.x, fx.expand_width if expanded else null)
		_tween_extent(CHANNEL_HEIGHT, _set_extent_height, custom_minimum_size.y, target.y, fx.expand_height if expanded else null)
	else:
		_set_extent(target)
	_update_pulse_processing()

## Opening follows `spec`; folding (`spec` null) uses the slot's own soft undershoot curve.
func _tween_extent(channel: StringName, setter: Callable, from: float, to: float, spec: TweenSpec) -> Tween:
	var tween: Tween = Juice.begin(self, channel)
	if spec == null:
		# Tween.TRANS_BACK overshoots by a fixed ~10 % of the distance, far too much for a
		# fold-away; this curve overshoots only a few percent.
		var fx: SlotJuice = _fx()
		var undershoot: float = fx.collapse_undershoot
		tween.tween_method(func(t: float) -> void:
			setter.call(lerpf(from, to, _ease_out_back(t, undershoot)))
		, 0.0, 1.0, fx.collapse_duration)
	else:
		tween.set_trans(spec.transition).set_ease(spec.easing)
		tween.tween_method(setter, from, to, spec.duration).set_delay(spec.delay)
	return tween

static func _ease_out_back(t: float, overshoot: float) -> float:
	var shifted: float = t - 1.0
	return 1.0 + (overshoot + 1.0) * shifted * shifted * shifted + overshoot * shifted * shifted

func _kill_shape_tweens() -> void:
	Juice.stop(self, CHANNEL_WIDTH)
	Juice.stop(self, CHANNEL_HEIGHT)

## The size the slot opens to: its own `full_size`, else the table card of the layout profile.
func _expanded_size() -> Vector2:
	return full_size if full_size != Vector2.ZERO else LayoutProfile.get_default().table_card_size()

## The row (an HBoxContainer) lays the slot out from its minimum size, so animating the
## minimum size is what pushes the neighbouring cards apart.
func _set_extent(extent: Vector2) -> void:
	custom_minimum_size = extent
	# Outside a container nothing resizes the control, so do it here.
	if not get_parent() is Container:
		size = extent
	_apply_plus_scale()

func _set_extent_width(width: float) -> void:
	_set_extent(Vector2(maxf(width, MIN_EXTENT), custom_minimum_size.y))

func _set_extent_height(height: float) -> void:
	_set_extent(Vector2(custom_minimum_size.x, maxf(height, MIN_EXTENT)))

## 0 for the small square, 1 for the full slot, measured on the slower axis.
func _open_progress() -> float:
	var width_progress: float = inverse_lerp(COLLAPSED_SIZE.x, _expanded_size().x, custom_minimum_size.x)
	var height_progress: float = inverse_lerp(COLLAPSED_SIZE.y, _expanded_size().y, custom_minimum_size.y)
	return clampf(minf(width_progress, height_progress), 0.0, 1.0)

## Pivots must follow the size or scale effects grow out of the top-left corner.
func _sync_pivots() -> void:
	pivot_offset = size * 0.5
	if body:
		body.pivot_offset = size * 0.5
	if plus_icon:
		plus_icon.pivot_offset = size * 0.5

func _apply_plus_scale() -> void:
	if plus_icon == null:
		return
	var fit_scale: float = lerpf(_fx().collapsed_plus_scale, 1.0, _open_progress())
	plus_icon.scale = Vector2.ONE * (fit_scale * _plus_highlight_scale)

## A disabled slot is dimmed; one that carries a bet is a live part of the table, not disabled.
func _update_body_look() -> void:
	if body == null:
		return
	body.modulate.a = 1.0 if (is_active or has_bet) else DISABLED_ALPHA

# --- Pulse (rest state of an interactive collapsed slot) ---

func _update_pulse_processing() -> void:
	set_process((is_active and not has_bet and not _shape_expanded) or _pulse_weight > 0.0)

## Scale is driven from here rather than a looping tween so the phase comes from the clock
## and slot index: a rebuilt row keeps beating where it left off instead of restarting.
func _process(delta: float) -> void:
	if not _is_built:
		return
	var fx: SlotJuice = _fx()
	var wants_pulse: bool = is_active and not has_bet and _open_progress() <= fx.pulse_resume_progress
	_pulse_weight = move_toward(_pulse_weight, 1.0 if wants_pulse else 0.0, delta * fx.pulse_blend_speed)
	if body == null:
		return
	if _pulse_weight <= 0.0:
		body.scale = Vector2.ONE
		_update_pulse_processing()
		return
	var seconds: float = float(Time.get_ticks_msec()) / 1000.0
	var cycle: float = fposmod(seconds / fx.pulse_period + float(slot_index) * fx.pulse_phase_step, 1.0)
	body.scale = Vector2.ONE * lerpf(1.0, _pulse_scale_at(fx, cycle), _pulse_weight)

## Bouncy swell (overshoots a little past the max) followed by a soft settle.
static func _pulse_scale_at(fx: SlotJuice, cycle: float) -> float:
	var span: float = fx.pulse_max_scale - fx.pulse_min_scale
	if cycle < fx.pulse_rise_share:
		return Tween.interpolate_value(fx.pulse_min_scale, span, cycle / fx.pulse_rise_share, 1.0, fx.pulse_rise_transition, fx.pulse_rise_easing)
	var fall_progress: float = (cycle - fx.pulse_rise_share) / (1.0 - fx.pulse_rise_share)
	return Tween.interpolate_value(fx.pulse_max_scale, -span, fall_progress, 1.0, fx.pulse_fall_transition, fx.pulse_fall_easing)

# --- Hover highlight ---

func _update_highlight() -> void:
	if not is_inside_tree():
		return

	var fx: SlotJuice = _fx()
	var spec: TweenSpec = fx.highlight_in if _is_highlighted else fx.highlight_out
	var highlight_tween: Tween = Juice.begin(self, CHANNEL_HIGHLIGHT).set_parallel(true) \
		.set_trans(spec.transition).set_ease(spec.easing)
	if spec.delay > 0.0:
		highlight_tween.tween_interval(spec.delay)
		highlight_tween.chain()

	var target_border: Color = _get_color_highlight() if _is_highlighted else _get_color_resting()
	var target_plus: Color = _get_plus_highlight_color() if _is_highlighted else _get_plus_rest_color()
	var target_alpha: float = HIGHLIGHT_BG_ALPHA if _is_highlighted else 0.0
	var target_plus_scale: float = fx.plus_highlight_scale if _is_highlighted else 1.0

	highlight_tween.tween_method(func(a: float) -> void:
		current_bg_alpha = a
		if outline:
			outline.queue_redraw()
	, current_bg_alpha, target_alpha, spec.duration)

	highlight_tween.tween_method(func(c: Color) -> void:
		current_border_color = c
		if outline:
			outline.queue_redraw()
	, current_border_color, target_border, spec.duration)

	if plus_icon:
		highlight_tween.tween_method(_set_plus_highlight_scale, _plus_highlight_scale, target_plus_scale, spec.duration)
		highlight_tween.tween_property(plus_icon, "modulate", target_plus, spec.duration)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _is_highlighted else Control.CURSOR_ARROW

## The [+] scale is the product of the size fit and the highlight pop, so neither tween
## may write plus_icon.scale directly.
func _set_plus_highlight_scale(value: float) -> void:
	_plus_highlight_scale = value
	_apply_plus_scale()

func _on_outline_draw() -> void:
	if not outline:
		return

	var w: float = outline.size.x
	var h: float = outline.size.y
	# The slot is "a card goes here": it takes the card's corner radius (38/500 of its width).
	var radius: float = clampf(w * CARD_RADIUS_RATIO, MIN_CORNER_RADIUS, minf(w, h) * 0.5)

	if current_bg_alpha > 0.001:
		outline.draw_colored_polygon(_rounded_rect_points(w, h, radius), _get_fill_color(current_bg_alpha))

	# Dashed straight edges, solid corner arcs.
	var c: Color = current_border_color
	outline.draw_dashed_line(Vector2(radius, 0), Vector2(w - radius, 0), c, STROKE_WIDTH, DASH_LEN, true)
	outline.draw_dashed_line(Vector2(w, radius), Vector2(w, h - radius), c, STROKE_WIDTH, DASH_LEN, true)
	outline.draw_dashed_line(Vector2(w - radius, h), Vector2(radius, h), c, STROKE_WIDTH, DASH_LEN, true)
	outline.draw_dashed_line(Vector2(0, h - radius), Vector2(0, radius), c, STROKE_WIDTH, DASH_LEN, true)
	outline.draw_arc(Vector2(radius, radius), radius, PI, PI * 1.5, CORNER_SEGMENTS, c, STROKE_WIDTH, true)
	outline.draw_arc(Vector2(w - radius, radius), radius, PI * 1.5, TAU, CORNER_SEGMENTS, c, STROKE_WIDTH, true)
	outline.draw_arc(Vector2(w - radius, h - radius), radius, 0.0, PI * 0.5, CORNER_SEGMENTS, c, STROKE_WIDTH, true)
	outline.draw_arc(Vector2(radius, h - radius), radius, PI * 0.5, PI, CORNER_SEGMENTS, c, STROKE_WIDTH, true)

## Outline of a w x h rectangle with rounded corners, for the highlight fill.
func _rounded_rect_points(w: float, h: float, radius: float) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var corners: Array[Vector2] = [
		Vector2(w - radius, radius), Vector2(w - radius, h - radius),
		Vector2(radius, h - radius), Vector2(radius, radius),
	]
	var starts: Array[float] = [PI * 1.5, 0.0, PI * 0.5, PI]
	for i: int in 4:
		for step: int in CORNER_SEGMENTS + 1:
			var angle: float = starts[i] + (PI * 0.5) * float(step) / float(CORNER_SEGMENTS)
			points.append(corners[i] + Vector2.from_angle(angle) * radius)
	return points

func _on_mouse_entered() -> void:
	if not is_active or _is_placed:
		return
	_is_hovered = true
	slot_hovered.emit(self)
	set_highlight(true)

func _on_mouse_exited() -> void:
	if not is_active or _is_placed:
		return
	_is_hovered = false
	slot_unhovered.emit(self)
	set_highlight(false)

func is_point_inside(global_pt: Vector2) -> bool:
	return get_global_rect().has_point(global_pt)

func check_drag_overlap(card: Control, mouse_pos: Vector2) -> bool:
	var inside: bool = is_point_inside(mouse_pos) or get_global_rect().intersects(card.get_global_rect())
	if inside != _is_highlighted:
		set_highlight(inside)
		if inside:
			card_hovered.emit(self, card)
		else:
			card_unhovered.emit(self, card)
	return inside

func snap_card(card: Control) -> void:
	current_card = card
	set_highlight(false)
	if card.has_method("animate_to_position"):
		card.animate_to_position(global_position)
	else:
		card.global_position = global_position
	card_placed.emit(self, card)

func _fx() -> SlotJuice:
	return JuiceProfile.resolve(juice).slot

# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_expanded, preview_highlighted, preview_active, preview_index,
		preview_bet_name, preview_bet_color, preview_bet_seq]

## Drives the slot through its public API, exactly as TimelineView does.
func _apply_preview() -> void:
	_build()
	slot_index = preview_index
	set_active(preview_active)
	if preview_bet_name.is_empty():
		if has_bet:
			clear_challenge()
	else:
		set_challenge(preview_bet_name, preview_bet_color.to_rgba32(), preview_bet_seq)
	set_expanded(preview_expanded)
	set_highlight(preview_highlighted)

func _preview_toggle_open() -> void:
	if not _preview.allows_action():
		return
	preview_expanded = not preview_expanded
	_preview.refresh()

func _preview_toggle_highlight() -> void:
	if not _preview.allows_action():
		return
	preview_highlighted = not preview_highlighted
	_preview.refresh()

## The click feedback without the click (the mouse never reaches the editor viewport).
## `slot_clicked` is emitted too, as in the game.
func _preview_click() -> void:
	if _preview.allows_action():
		_on_button_pressed()
