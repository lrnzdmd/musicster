@tool
class_name TokenWallet
extends PanelContainer

## The big token purse of the Musicabanda power bar: a caption, the count in big
## yellow digits and one coin dot per slot (filled = owned). Hovering a power
## shows what it would cost: the balance after the spend appears in pink and the
## dots that would be spent turn pink too.
##
## Setters are idempotent: the scene may refresh the wallet every frame and a
## repeated value never replays an animation. Calls made before the node is in
## the tree only record state; _ready() then applies it without animating.
## Every look comes from theme roles; this script picks the role and animates.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

## Dot size limits. Dots shrink to fit the wallet width; they never go below the minimum.
const DOT_SIZE_MAX: float = 18.0
const DOT_SIZE_MIN: float = 7.0
## Largest dot in the two-row layout, to keep the wallet no taller than with one row.
const DOT_SIZE_TWO_ROWS: float = 12.0
## Up to this many slots the dots stay on one row if they can be at least this big.
const ONE_ROW_MIN_DOT_SIZE: float = 12.0
const DOT_SEPARATION: int = 3
## The same limits for the compact header, which has one 280 px strip for the dots.
const COMPACT_DOT_SIZE_MAX: float = 14.0
const COMPACT_ONE_ROW_MIN_DOT_SIZE: float = 10.0
const COMPACT_DOT_SIZE_TWO_ROWS: float = 9.0
const COMPACT_SIZE: Vector2 = Vector2(280, 64)
## Gap between the caption/number row and the dots in the compact header, so the count's
## drop shadow never touches the coins.
const COMPACT_ROW_SEPARATION: int = 5

const ROLE_COUNT: StringName = &"WalletCount"
const ROLE_COUNT_COMPACT: StringName = &"WalletCountCompact"
const ROLE_COUNT_LOSS: StringName = &"WalletCountLoss"
const ROLE_COUNT_LOSS_COMPACT: StringName = &"WalletCountLossCompact"
const ROLE_DOT: StringName = &"PowerCoin"
const ROLE_DOT_SPEND: StringName = &"PowerCoinSpend"
const ROLE_DOT_EMPTY: StringName = &"PowerCoinOff"

## Compact header strip, the wallet that sits on top of `CassettePlayer` in every mode:
## caption and count on one row, the dots on the full width below. Read once, in `_build()`.
@export var compact_header: bool = false

@export_group("Juice override (this node only)")
## Local juice for this wallet only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the wallet to life in the editor so its animations can be tuned without a match.
## The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export_range(0, 20) var preview_tokens: int = 3
@export_range(1, 20) var preview_max_tokens: int = 5
## Price being hovered: the dots and the balance it would spend turn pink. 0 = no hover.
@export_range(0, 20) var preview_spend_cost: int = 0
@export_tool_button("Token +1", "Add") var _preview_gain_button: Callable = _preview_gain
@export_tool_button("Token -1", "Remove") var _preview_loss_button: Callable = _preview_loss
@export_tool_button("Toggle spend preview", "Play") var _preview_spend_button: Callable = _preview_toggle_spend

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

var _tokens: int = -1
var _slots: int = 0
## Cost being previewed; 0 means no preview.
var _preview_cost: int = 0
var _is_built: bool = false
var _is_inactive: bool = false
var _dots: Array[Panel] = []

@onready var _count_label: Label = %Count
@onready var _preview_label: Label = %Preview
@onready var _dots_box: GridContainer = %Dots


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_build()
	_preview.sync(preview_enabled)


func _role_count() -> StringName:
	return ROLE_COUNT_COMPACT if compact_header else ROLE_COUNT


func _role_count_loss() -> StringName:
	return ROLE_COUNT_LOSS_COMPACT if compact_header else ROLE_COUNT_LOSS


func _build() -> void:
	if _is_built:
		return
	if compact_header:
		theme_type_variation = &"TokenWalletHeader"
		custom_minimum_size = COMPACT_SIZE
		var column: VBoxContainer = get_node("Column") as VBoxContainer
		column.add_theme_constant_override("separation", COMPACT_ROW_SEPARATION)
		var caption: Label = get_node("Column/Caption") as Label
		var number_row: HBoxContainer = get_node("Column/NumberRow") as HBoxContainer
		var lead: Control = get_node("Column/NumberRow/Lead") as Control
		var dots_center: Control = get_node("Column/DotsCenter") as Control
		caption.theme_type_variation = &"WalletCaptionCompact"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.remove_child(caption)
		number_row.add_child(caption)
		number_row.move_child(caption, 0)
		lead.visible = false
		dots_center.remove_child(_dots_box)
		dots_center.visible = false
		column.add_child(_dots_box)
		_dots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_count_label.theme_type_variation = _role_count()
		_preview_label.theme_type_variation = &"WalletPreviewCompact"
		_preview_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_count_label.resized.connect(_update_pivots)
	_preview_label.resized.connect(_update_pivots)
	_update_pivots()
	_is_built = true
	_rebuild_dots()
	_refresh_count()
	_refresh_dots(0, false)
	_refresh_preview(false)


## Tokens owned out of `max_tokens` slots. Changing the count after the first call
## punches the number: bright and big on a gain, pink and wobbling on a loss.
func set_tokens(count: int, max_tokens: int) -> void:
	_is_inactive = false
	var slots: int = maxi(max_tokens, 0)
	var shown: int = clampi(count, 0, slots)
	if shown == _tokens and slots == _slots:
		return
	var previous: int = _tokens
	var slots_changed: bool = slots != _slots
	_tokens = shown
	_slots = slots
	if not _is_built:
		return
	if slots_changed:
		_rebuild_dots()
	_refresh_count()
	_refresh_dots(previous if previous >= 0 and not slots_changed else _tokens, true)
	_refresh_preview(false)
	if previous >= 0 and shown != previous:
		_punch_count(shown > previous)


## Marks the wallet as inactive (for modes that do not use tokens, e.g. MusicQuiz),
## keeping the exact same header footprint with "—" and 5 unlit slots.
func set_inactive() -> void:
	if _is_inactive:
		return
	_is_inactive = true
	_tokens = 0
	_slots = 5
	_preview_cost = 0
	if not _is_built:
		return
	_rebuild_dots()
	_refresh_count()
	_refresh_dots(0, false)
	_refresh_preview(false)


## Shows what spending `cost` would leave ("→ N" in pink) and turns the last `cost`
## owned dots pink. A cost of zero or less clears the preview.
func preview_spend(cost: int) -> void:
	if cost <= 0:
		clear_preview()
		return
	if cost == _preview_cost:
		return
	var was_previewing: bool = _preview_cost > 0
	_preview_cost = cost
	if not _is_built:
		return
	_refresh_dots(_tokens, false)
	_refresh_preview(not was_previewing)


## Removes the spend preview.
func clear_preview() -> void:
	if _preview_cost == 0:
		return
	_preview_cost = 0
	if not _is_built:
		return
	_refresh_dots(_tokens, false)
	_refresh_preview(false)


func _refresh_count() -> void:
	_count_label.text = "—" if _is_inactive else str(maxi(_tokens, 0))


## `animate_from` is the first dot index that pops in (the dots a gain just filled).
func _refresh_dots(animate_from: int, animate: bool) -> void:
	for dot: Panel in _dots:
		Juice.stop(dot, &"scale")
	var owned: int = maxi(_tokens, 0)
	var spend_from: int = maxi(owned - _preview_cost, 0) if _preview_cost > 0 else owned
	for index: int in _dots.size():
		var dot: Panel = _dots[index]
		dot.scale = Vector2.ONE
		if index >= owned:
			dot.theme_type_variation = ROLE_DOT_EMPTY
		elif index >= spend_from:
			dot.theme_type_variation = ROLE_DOT_SPEND
		else:
			dot.theme_type_variation = ROLE_DOT
	if not animate or owned <= animate_from:
		return
	var fx: WalletJuice = _fx()
	for index: int in range(animate_from, mini(owned, _dots.size())):
		var dot: Panel = _dots[index]
		dot.pivot_offset = dot.size * 0.5
		# The dot waits small for its turn in the stagger, then pops.
		var tween: Tween = Juice.begin(dot, &"scale")
		dot.scale = fx.dot_pop.from_scale
		var delay: float = (index - animate_from) * fx.dot_stagger
		if delay > 0.0:
			tween.tween_interval(delay)
		var spec: PopSpec = fx.dot_pop
		if spec.overshoot > 1.0:
			spec.tween.tween_property(tween, dot, ^"scale", Vector2.ONE * spec.overshoot)
			spec.settle.tween_property(tween, dot, ^"scale", Vector2.ONE)
		else:
			spec.tween.tween_property(tween, dot, ^"scale", Vector2.ONE)


func _refresh_preview(animate: bool) -> void:
	Juice.stop(_preview_label, &"scale")
	_preview_label.scale = Vector2.ONE
	# An empty label, not a hidden one: it keeps its expanding slot, so the count stays centred.
	if _preview_cost <= 0:
		_preview_label.text = ""
		return
	_preview_label.text = "→ %d" % maxi(_tokens - _preview_cost, 0)
	if not animate:
		return
	Juice.punch(_preview_label, _fx().preview_punch)


## Rebuilds the dots for the current slot count. They always fit inside the wallet's own
## width: one row while the dots can stay at least ONE_ROW_MIN_DOT_SIZE wide, else two
## even rows. The wallet never grows wider, whatever `max_tokens` is.
func _rebuild_dots() -> void:
	for old_dot: Panel in _dots:
		_dots_box.remove_child(old_dot)
		old_dot.queue_free()
	_dots.clear()
	var max_one_row: float = COMPACT_DOT_SIZE_MAX if compact_header else DOT_SIZE_MAX
	var min_one_row: float = COMPACT_ONE_ROW_MIN_DOT_SIZE if compact_header else ONE_ROW_MIN_DOT_SIZE
	var max_two_rows: float = COMPACT_DOT_SIZE_TWO_ROWS if compact_header else DOT_SIZE_TWO_ROWS
	var columns: int = maxi(_slots, 1)
	var dot_size: float = _fit_dot_size(columns, max_one_row)
	if dot_size < min_one_row:
		columns = ceili(_slots / 2.0)
		dot_size = _fit_dot_size(columns, max_two_rows)
	_dots_box.columns = columns
	for index: int in _slots:
		var dot: Panel = Panel.new()
		dot.custom_minimum_size = Vector2(dot_size, dot_size)
		if compact_header:
			dot.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dots_box.add_child(dot)
		_dots.append(dot)


## Biggest dot (whole pixels, within the limits) for `columns` dots across the content width.
func _fit_dot_size(columns: int, largest: float) -> float:
	var box: StyleBox = get_theme_stylebox(&"panel")
	var content_width: float = custom_minimum_size.x - box.get_margin(SIDE_LEFT) - box.get_margin(SIDE_RIGHT)
	var fitted: float = floorf((content_width - DOT_SEPARATION * (columns - 1)) / columns)
	return clampf(fitted, DOT_SIZE_MIN, largest)


func _punch_count(gained: bool) -> void:
	var fx: WalletJuice = _fx()
	Juice.stop(_count_label, &"rotation")
	_count_label.rotation = 0.0
	if gained:
		_count_label.theme_type_variation = _role_count()
		Juice.punch(_count_label, fx.gain_punch)
		Juice.flash(_count_label, fx.gain_flash)
		return
	# Losing tokens is a hit, not a reward: smaller punch, pink digits and a quick wobble.
	_count_label.theme_type_variation = _role_count_loss()
	Juice.stop(_count_label, &"modulate")
	_count_label.modulate = Color.WHITE
	var punch: Tween = Juice.punch(_count_label, fx.loss_punch)
	var wobble: Tween = Juice.begin(_count_label, &"rotation")
	wobble.tween_method(_wobble_count, 0.0, 1.0, fx.loss_wobble_time)
	# The pink role lasts as long as the longer of the two, then the digits turn back.
	(wobble if fx.loss_wobble_time >= fx.loss_punch.tween.duration + fx.loss_punch.tween.delay else punch) \
		.tween_callback(_end_loss_look)


## Rotation instead of an x-offset: containers own a child's position. Ends at exactly zero.
func _wobble_count(progress: float) -> void:
	var fx: WalletJuice = _fx()
	_count_label.rotation = sin(progress * TAU * fx.loss_wobble_cycles) * fx.loss_wobble_angle * (1.0 - progress)


func _end_loss_look() -> void:
	_count_label.theme_type_variation = _role_count()


## Scaling must grow from the middle or the digits appear to slide.
func _update_pivots() -> void:
	_count_label.pivot_offset = _count_label.size * 0.5
	_preview_label.pivot_offset = _preview_label.size * 0.5


func _fx() -> WalletJuice:
	return JuiceProfile.resolve(juice).wallet


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_tokens, preview_max_tokens, preview_spend_cost]


## Drives the wallet through its public API, exactly as a game scene does.
func _apply_preview() -> void:
	_build()
	set_tokens(preview_tokens, preview_max_tokens)
	preview_spend(preview_spend_cost)


func _preview_gain() -> void:
	if not _preview.allows_action():
		return
	preview_tokens = mini(preview_tokens + 1, preview_max_tokens)
	_preview.refresh()


func _preview_loss() -> void:
	if not _preview.allows_action():
		return
	preview_tokens = maxi(preview_tokens - 1, 0)
	_preview.refresh()


func _preview_toggle_spend() -> void:
	if not _preview.allows_action():
		return
	preview_spend_cost = 0 if preview_spend_cost > 0 else 2
	_preview.refresh()
