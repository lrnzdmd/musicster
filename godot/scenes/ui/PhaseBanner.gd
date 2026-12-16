@tool
class_name PhaseBanner
extends CenterContainer

## The one central banner of the Classic game screen: tells every player what is
## happening and what to do. A wide plate with a big title, a subtitle and,
## optionally, a big countdown on the right.
##
## Add it to the tree before calling it (calls made earlier wait for `ready`).
## The root is a layout container: anchor it horizontally across the screen and
## it keeps the plate centred. It starts hidden; `show_phase` reveals it.
## Everything here is animation only. How a role looks lives in the theme.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

enum Accent { CYAN, GOLD, PURPLE, KO, OK }

## The banner has one fixed width, so it never jumps between phases. Longer text is ellipsised.
const MAX_WIDTH: float = 1240.0

const PANEL_ROLES: Array[StringName] = [
	&"BannerCyan", &"BannerGold", &"BannerPurple", &"BannerKo", &"BannerOk",
]
## The title sits on a plate in the phase colour, like the year on the card's banner.
const PLATE_ROLES: Array[StringName] = [
	&"PhasePlateCyan", &"PhasePlate", &"PhasePlatePurple", &"PhasePlateKo", &"PhasePlateOk",
]
## Ink text on the light plates, cream on the dark ones.
const TITLE_ROLES: Array[StringName] = [
	&"PhaseTitle", &"PhaseTitle", &"PhaseTitleLight", &"PhaseTitleLight", &"PhaseTitle",
]
const TITLE_ROLES_SMALL: Array[StringName] = [
	&"PhaseTitleSmall", &"PhaseTitleSmall", &"PhaseTitleLightSmall", &"PhaseTitleLightSmall", &"PhaseTitleSmall",
]
const TITLE_ROLES_TINY: Array[StringName] = [
	&"PhaseTitleTiny", &"PhaseTitleTiny", &"PhaseTitleLightTiny", &"PhaseTitleLightTiny", &"PhaseTitleTiny",
]
const PILL_MIN_WIDTH: float = 160.0
const PILL_MAX_WIDTH: float = 420.0
const PILL_PADDING: float = 56.0
## The corner wedges follow the phase colour.
const MARKS_ROLES: Array[StringName] = [
	&"CornerMarks", &"CornerMarksMoment", &"CornerMarksPause", &"CornerMarksAlert", &"CornerMarksOk",
]

## From this many seconds left the countdown punches harder and shakes the plate.
const URGENT_FROM_SECONDS: int = 3

# Juice channels. The phase tweens animate several children at once, so they are bound to the
# banner itself; the countdown punch is bound to the countdown label.
const CHANNEL_SQUASH: StringName = &"banner_squash"
const CHANNEL_ENTER: StringName = &"banner_enter"
const CHANNEL_SUBTITLE: StringName = &"banner_subtitle"
const CHANNEL_WIDTH: StringName = &"banner_width"
const CHANNEL_SHAKE: StringName = &"banner_shake"

## Compact pill for the top bar: title only, width follows the text. Read once, on ready.
@export var pill_mode: bool = false

@export_group("Juice override (this node only)")
## Overrides the project juice profile for this banner; empty uses `data/juice/default.tres`.
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the banner to life in the editor so its phases and animations can be tuned without
## a match. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_title: String = "TOCCA A TE!"
@export var preview_subtitle: String = "Ascolta il brano e piazza la carta"
@export var preview_accent: Accent = Accent.CYAN
## Big countdown on the right; -1 hides it.
@export_range(-1, 99) var preview_countdown: int = -1
@export_tool_button("Next phase", "Play") var _preview_phase_button: Callable = _preview_next_phase
@export_tool_button("Replay entrance", "Reload") var _preview_entrance_button: Callable = _preview_replay_entrance
@export_tool_button("Countdown tick", "Timer") var _preview_tick_button: Callable = _preview_countdown_tick

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
var _is_built: bool = false

@onready var _panel: PanelContainer = $Panel
@onready var _marks: Control = $Panel/Marks
@onready var _pad: MarginContainer = $Panel/Pad
@onready var _texts: VBoxContainer = $Panel/Pad/Row/Texts
@onready var _title_plate: PanelContainer = $Panel/Pad/Row/Texts/TitlePlate
@onready var _title: Label = $Panel/Pad/Row/Texts/TitlePlate/Title
@onready var _subtitle: Label = $Panel/Pad/Row/Texts/Subtitle
@onready var _countdown: Label = $Panel/Pad/Row/Countdown
## Mirrors the countdown on the left so the texts stay centred on the plate.
@onready var _spacer: Control = $Panel/Pad/Row/Spacer

## The labels inside the banner, for scenes and tests that read what it says.
var title_label: Label:
	get:
		return _title
var subtitle_label: Label:
	get:
		return _subtitle
var countdown_label: Label:
	get:
		return _countdown

var _title_text: String = ""
var _subtitle_text: String = ""
var _accent: Accent = Accent.GOLD
var _is_shown: bool = false
## True between the start of the squash and the moment the new content is applied.
var _is_squashing: bool = false
var _countdown_value: int = -1
var _wobble_direction: float = 1.0
var _shake_rest_x: float = 0.0


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_build()
	_preview.sync(preview_enabled)


func _build() -> void:
	if _is_built:
		return
	_is_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_countdown_visible(false)
	visible = false
	if pill_mode:
		custom_minimum_size.y = 56.0
		_panel.custom_minimum_size = Vector2(0, 56.0)
		_panel.self_modulate.a = 0.0
		_marks.visible = false
		_subtitle.visible = false
		($Panel/Pad/Row as HBoxContainer).add_theme_constant_override("separation", 0)
		_pad.add_theme_constant_override("margin_left", 0)
		_pad.add_theme_constant_override("margin_top", 0)
		_pad.add_theme_constant_override("margin_right", 0)
		_pad.add_theme_constant_override("margin_bottom", 0)
		_texts.add_theme_constant_override("separation", 0)
		_title_plate.custom_minimum_size = Vector2(0, 56.0)
		_title_plate.size_flags_vertical = Control.SIZE_FILL
		_title_plate.size_flags_horizontal = Control.SIZE_FILL
		_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Sizes change with every text, so pivots follow the size instead of being fixed.
	for control: Control in [_panel, _title_plate, _title, _subtitle, _countdown]:
		control.resized.connect(_center_pivot.bind(control))
		_center_pivot(control)


## Shows a phase. If title and accent are unchanged, only the subtitle changes
## (soft crossfade, no pop). Otherwise the full entrance transition plays.
func show_phase(title: String, subtitle: String, accent: Accent) -> void:
	if not is_node_ready():
		await ready
	var is_same_phase: bool = _is_shown and title == _title_text and accent == _accent
	if is_same_phase:
		_change_subtitle(subtitle)
		return
	_title_text = title
	_subtitle_text = subtitle
	_accent = accent
	_kill_phase_tweens()
	if _is_shown:
		_squash_then_enter()
		return
	_is_shown = true
	visible = true
	_enter()


## Shows or updates the big countdown on the right (whole seconds). Punches on
## every change of value, harder (plus a panel shake) for the last seconds.
func set_countdown(seconds: int) -> void:
	if not is_node_ready():
		await ready
	if pill_mode:
		_countdown_value = seconds
		_countdown.text = str(seconds)
		_set_countdown_visible(false)
		return
	if _countdown.visible and seconds == _countdown_value:
		return
	_countdown_value = seconds
	_countdown.text = str(seconds)
	_set_countdown_visible(true)
	var is_urgent: bool = seconds <= URGENT_FROM_SECONDS
	var fx: BannerJuice = _fx()
	Juice.punch(_countdown, fx.urgent_countdown_punch if is_urgent else fx.countdown_punch)
	if is_urgent and _is_shown:
		_shake_panel()


func hide_countdown() -> void:
	if not is_node_ready():
		await ready
	Juice.stop(_countdown, &"scale")
	_countdown.scale = Vector2.ONE
	_set_countdown_visible(false)
	_countdown_value = -1


## Hides the whole banner. `show_phase` makes it visible again.
func hide_banner() -> void:
	if not is_node_ready():
		await ready
	_kill_phase_tweens()
	Juice.stop(_countdown, &"scale")
	Juice.stop(self, CHANNEL_SHAKE)
	_is_shown = false
	_is_squashing = false
	_title_text = ""
	_subtitle_text = ""
	_reset_visual_state()
	visible = false


func _set_countdown_visible(should_show: bool) -> void:
	if pill_mode:
		_countdown.visible = false
		_spacer.visible = false
		return
	_countdown.visible = should_show
	_spacer.visible = should_show


func _squash_then_enter() -> void:
	_is_squashing = true
	var fx: BannerJuice = _fx()
	var squashed: Control = _title_plate if pill_mode else _panel
	var tween: Tween = Juice.begin(self, CHANNEL_SQUASH).set_parallel(true)
	fx.squash.tween_property(tween, squashed, ^"scale:y", fx.squash_scale_y)
	fx.squash.tween_property(tween, squashed, ^"modulate:a", 0.0)
	tween.chain().tween_callback(_enter)


## Applies the pending content and plays the pop-in: the plate overshoots and
## wobbles, then the title lands a beat later and the subtitle after it.
func _enter() -> void:
	_is_squashing = false
	_apply_content()
	var fx: BannerJuice = _fx()
	if pill_mode:
		_title_plate.scale = Vector2.ONE * fx.pill_start_scale
		_title_plate.modulate.a = 0.0
		var pill_tween: Tween = Juice.begin(self, CHANNEL_ENTER).set_parallel(true)
		fx.pill_fade.tween_property(pill_tween, _title_plate, ^"modulate:a", 1.0)
		fx.pill_pop.tween_property(pill_tween, _title_plate, ^"scale", Vector2.ONE)
		return

	_wobble_direction = -_wobble_direction
	_panel.scale = Vector2.ONE * fx.enter_start_scale
	_panel.rotation_degrees = fx.wobble_degrees * _wobble_direction
	_panel.modulate.a = 0.0
	_title.modulate.a = 0.0
	_title.scale = Vector2.ONE * fx.enter_start_scale
	_subtitle.modulate.a = 0.0

	var rise: TweenSpec = fx.enter_rise
	var settle: TweenSpec = fx.enter_settle
	var peak: Vector2 = Vector2.ONE * fx.enter_peak_scale
	var tween: Tween = Juice.begin(self, CHANNEL_ENTER).set_parallel(true)
	tween.tween_property(_panel, ^"modulate:a", 1.0, rise.duration)
	rise.tween_property(tween, _panel, ^"scale", peak)
	settle.tween_property(tween, _panel, ^"scale", Vector2.ONE) \
		.from(peak).set_delay(rise.delay + rise.duration + settle.delay)
	tween.tween_property(_panel, ^"rotation_degrees", 0.0, rise.duration + settle.duration) \
		.set_trans(settle.transition).set_ease(settle.easing)
	fx.title_fade.tween_property(tween, _title, ^"modulate:a", 1.0)
	fx.title_pop.tween_property(tween, _title, ^"scale", Vector2.ONE)
	fx.subtitle_fade_in.tween_property(tween, _subtitle, ^"modulate:a", 1.0) \
		.set_delay(fx.subtitle_enter_delay + fx.subtitle_fade_in.delay)


## Subtitle-only update: fade out, swap the text, fade back in.
func _change_subtitle(subtitle: String) -> void:
	if subtitle == _subtitle_text:
		return
	_subtitle_text = subtitle
	if pill_mode:
		_subtitle.text = _subtitle_text
		return
	if _is_squashing:
		return # `_enter` will apply the latest text
	if Juice.running(self, CHANNEL_ENTER) != null:
		_apply_subtitle()
		return # the entrance is already fading the subtitle in
	var fx: BannerJuice = _fx()
	var tween: Tween = Juice.begin(self, CHANNEL_SUBTITLE)
	fx.subtitle_fade_out.tween_property(tween, _subtitle, ^"modulate:a", 0.0)
	tween.tween_callback(_apply_subtitle)
	fx.subtitle_fade_in.tween_property(tween, _subtitle, ^"modulate:a", 1.0)


func _apply_subtitle() -> void:
	_subtitle.text = _subtitle_text
	# No empty row: a banner without a subtitle hugs its title.
	_subtitle.visible = not _subtitle_text.is_empty()
	_fit_width()


func _apply_content() -> void:
	if pill_mode:
		_marks.visible = false
		_subtitle.visible = false
		_panel.self_modulate.a = 0.0
		_title_plate.theme_type_variation = PLATE_ROLES[_accent]
		_title.theme_type_variation = TITLE_ROLES[_accent]
		_title.text = _title_text
		_subtitle.text = _subtitle_text
		_update_pill_width()
		return

	_panel.theme_type_variation = PANEL_ROLES[_accent]
	_marks.theme_type_variation = MARKS_ROLES[_accent]
	_title_plate.theme_type_variation = PLATE_ROLES[_accent]
	_title.theme_type_variation = TITLE_ROLES[_accent]
	_title.text = _title_text
	_apply_subtitle()


func _update_pill_width() -> void:
	var font: Font = _title.get_theme_font(&"font")
	var roles: Array[StringName] = [
		TITLE_ROLES[_accent],
		TITLE_ROLES_SMALL[_accent],
		TITLE_ROLES_TINY[_accent],
	]
	var text_w: float = 0.0
	for role: StringName in roles:
		_title.theme_type_variation = role
		var font_size: int = _title.get_theme_font_size(&"font_size")
		text_w = font.get_string_size(_title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if text_w + PILL_PADDING <= PILL_MAX_WIDTH:
			break
	var target_w: float = clampf(ceilf(text_w + PILL_PADDING), PILL_MIN_WIDTH, PILL_MAX_WIDTH)

	Juice.stop(self, CHANNEL_WIDTH)
	if not _is_shown:
		custom_minimum_size = Vector2(target_w, 56.0)
		_panel.custom_minimum_size = Vector2(target_w, 56.0)
		_title_plate.custom_minimum_size = Vector2(target_w, 56.0)
	else:
		var spec: TweenSpec = _fx().pill_width
		var tween: Tween = Juice.begin(self, CHANNEL_WIDTH).set_parallel(true)
		for control: Control in [self, _panel, _title_plate]:
			spec.tween_property(tween, control, ^"custom_minimum_size:x", target_w)


## Lets the plate grow with its text up to MAX_WIDTH. Past that the labels
## ellipsise, which needs an explicit width because a trimming label reports none.
func _fit_width() -> void:
	_texts.custom_minimum_size.x = 0.0
	_title.custom_minimum_size.x = 0.0
	for label: Label in [_title, _subtitle]:
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var excess: float = _panel.get_combined_minimum_size().x - MAX_WIDTH
	if excess <= 0.0:
		return
	var budget: float = _texts.get_combined_minimum_size().x - excess
	_texts.custom_minimum_size.x = budget
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# The title keeps its natural width unless the plate itself no longer fits; a trimming label
	# reports no width, which would shrink the plate to its margins.
	var plate_extra: float = _title_plate.get_combined_minimum_size().x - _title.get_combined_minimum_size().x
	if _title_plate.get_combined_minimum_size().x > budget:
		_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_title.custom_minimum_size.x = maxf(budget - plate_extra, 0.0)


## Shakes sideways with decaying swings. The container owns the position, so the
## shake ends on the last offset and asks it to lay the plate out again (not `Juice.shake`,
## which would add a final step of its own).
func _shake_panel() -> void:
	if pill_mode:
		return
	if Juice.running(self, CHANNEL_SHAKE) == null:
		_shake_rest_x = _panel.position.x
	var spec: ShakeSpec = _fx().urgent_shake
	var tween: Tween = Juice.begin(self, CHANNEL_SHAKE)
	for offset: float in spec.offsets:
		tween.tween_property(_panel, ^"position:x", _shake_rest_x + offset * spec.amplitude, spec.step_time)
	tween.tween_callback(queue_sort)


func _kill_phase_tweens() -> void:
	for channel: StringName in [CHANNEL_SQUASH, CHANNEL_ENTER, CHANNEL_SUBTITLE, CHANNEL_WIDTH]:
		Juice.stop(self, channel)


func _reset_visual_state() -> void:
	_panel.scale = Vector2.ONE
	_panel.rotation_degrees = 0.0
	_panel.modulate.a = 1.0
	_title_plate.scale = Vector2.ONE
	_title_plate.modulate.a = 1.0
	_title.scale = Vector2.ONE
	_title.modulate.a = 1.0
	_subtitle.modulate.a = 1.0
	_countdown.scale = Vector2.ONE
	queue_sort()


func _fx() -> BannerJuice:
	return JuiceProfile.resolve(juice).banner


static func _center_pivot(control: Control) -> void:
	control.pivot_offset = control.size * 0.5


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_title, preview_subtitle, preview_accent, preview_countdown]


## Drives the banner through its public API, exactly as a game scene does.
func _apply_preview() -> void:
	_build()
	show_phase(preview_title, preview_subtitle, preview_accent)
	if preview_countdown >= 0:
		set_countdown(preview_countdown)
	else:
		hide_countdown()


## A new accent is a new phase: plays the squash and the entrance.
func _preview_next_phase() -> void:
	if not _preview.allows_action():
		return
	preview_accent = ((int(preview_accent) + 1) % Accent.size()) as Accent
	_preview.refresh()


func _preview_replay_entrance() -> void:
	if not _preview.allows_action():
		return
	hide_banner()
	_preview.refresh()


## Counts down from 5 and starts over; the last seconds punch harder and shake the plate.
func _preview_countdown_tick() -> void:
	if not _preview.allows_action():
		return
	preview_countdown = 5 if preview_countdown <= 0 else preview_countdown - 1
	_preview.refresh()
