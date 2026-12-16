@tool
class_name TurnClock
extends Control

## The big turn timer in the centre of the top bar: functions as an integrated
## physical progress bar chassis that empties from right to left, vibrates and
## turns red when time is running out (<=10s listening, <=3s betting).
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview): the preview
## countdown really ticks, so the drain, the urgent switch and the shake can be watched.

enum Mode { IDLE, LISTENING, BETTING, PAUSED }

## Remaining seconds at or below which a phase turns urgent (pink/red, punching, vibrating).
const LISTENING_URGENT_SECONDS: int = 10
const BETTING_URGENT_SECONDS: int = 3

const DIGIT_ROLES: Dictionary[Mode, StringName] = {
	Mode.IDLE: &"ClockDigitsPaused",
	Mode.LISTENING: &"ClockDigits",
	Mode.BETTING: &"ClockDigitsBetting",
	Mode.PAUSED: &"ClockDigitsPaused",
}
const CAPTION_ROLES: Dictionary[Mode, StringName] = {
	Mode.IDLE: &"ClockCaptionPaused",
	Mode.LISTENING: &"ClockCaption",
	Mode.BETTING: &"ClockCaptionBetting",
	Mode.PAUSED: &"ClockCaptionPaused",
}
const DIGIT_ROLE_URGENT: StringName = &"ClockDigitsUrgent"
const CAPTION_ROLE_URGENT: StringName = &"ClockCaptionUrgent"

const IDLE_TEXT: String = "—"
## Widest text the digits label may ever show, used to reserve its width.
const WIDEST_DIGITS: String = "888"
const MAX_LISTENING_SECONDS: int = 999
const MAX_BETTING_SECONDS: int = 99

# Juice channels on the digits: the tick punch and the mode pop are separate tweens on scale.
## Theme type holding the drawn colours (chassis, fill per mode, border), declared in both
## shipped themes.
const THEME_TYPE: StringName = &"TurnClock"

const CHANNEL_TICK: StringName = &"clock_tick"
const CHANNEL_POP: StringName = &"clock_pop"
const CHANNEL_BREATH: StringName = &"clock_breath"

@export_group("Juice override (this node only)")
## Overrides the project juice profile for this clock; empty uses `data/juice/default.tres`.
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the clock to life in the editor so its modes and animations can be tuned without
## a match. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_mode: Mode = Mode.LISTENING
@export var preview_caption: String = "TEMPO"
## Length of the phase the bar drains over.
@export_range(1.0, 120.0, 1.0, "suffix:s") var preview_max_seconds: float = 30.0
## Where the preview countdown starts.
@export_range(0.0, 120.0, 0.1, "suffix:s") var preview_seconds: float = 30.0
## Counts down in real time and starts over at zero.
@export var preview_running: bool = true
@export_tool_button("Restart countdown", "Reload") var _preview_restart_button: Callable = _preview_restart
@export_tool_button("Jump to urgent", "StatusWarning") var _preview_urgent_button: Callable = _preview_jump_to_urgent
@export_tool_button("Next mode", "Play") var _preview_mode_button: Callable = _preview_next_mode

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview, _preview_replay)
## Seconds left on the preview countdown; kept apart from the export so ticking never
## rewrites a value the scene would save.
var _preview_left: float = 0.0
var _is_built: bool = false

@onready var _caption: Label = $Caption
@onready var _digits: Label = $Digits

var _mode: Mode = Mode.IDLE
var _caption_text: String = ""
var _seconds_shown: int = -1
var _is_urgent: bool = false
var _max_seconds: float = -1.0
var _visual_fill_ratio: float = 0.0
var _target_fill_ratio: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _shake_time: float = 0.0

var _bg_style: StyleBoxFlat
var _fill_style: StyleBoxFlat
var _border_style: StyleBoxFlat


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
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_init_styles()
	_reserve_digits_width()
	_center_pivot(_digits)
	resized.connect(_on_resized)
	_digits.resized.connect(_on_label_resized)
	_caption.resized.connect(_on_label_resized)
	_refresh()
	_position_content()
	set_process(true)


func _init_styles() -> void:
	# Geometry only: every colour comes from the `TurnClock` theme type at draw time.
	_bg_style = StyleBoxFlat.new()
	_bg_style.corner_radius_top_left = 10
	_bg_style.corner_radius_top_right = 10
	_bg_style.corner_radius_bottom_right = 10
	_bg_style.corner_radius_bottom_left = 10
	_bg_style.shadow_size = 1
	_bg_style.shadow_offset = Vector2(4, 5)

	_fill_style = StyleBoxFlat.new()
	_fill_style.corner_radius_top_left = 7
	_fill_style.corner_radius_top_right = 7
	_fill_style.corner_radius_bottom_right = 7
	_fill_style.corner_radius_bottom_left = 7

	_border_style = StyleBoxFlat.new()
	_border_style.draw_center = false
	_border_style.border_width_left = 3
	_border_style.border_width_top = 3
	_border_style.border_width_right = 3
	_border_style.border_width_bottom = 3
	_border_style.corner_radius_top_left = 10
	_border_style.corner_radius_top_right = 10
	_border_style.corner_radius_bottom_right = 10
	_border_style.corner_radius_bottom_left = 10


func _on_resized() -> void:
	_position_content()
	queue_redraw()


func _on_label_resized() -> void:
	_center_pivot(_digits)
	_position_content()


func _process(delta: float) -> void:
	if not _is_built:
		return
	if preview_enabled and preview_running:
		_tick_preview(delta)
	# Smooth progress bar interpolation
	var target_r: float = _target_fill_ratio if _mode != Mode.IDLE else 0.0
	var fx: ClockJuice = _fx()
	_visual_fill_ratio = move_toward(_visual_fill_ratio, target_r, delta * fx.drain_speed)

	# Panic vibration / shake when urgent and match running
	if _is_urgent and _mode != Mode.PAUSED and _mode != Mode.IDLE:
		_shake_time += delta
		var freq: float = fx.urgent_shake_frequency
		var amp: float = fx.urgent_shake_amplitude
		_shake_offset = Vector2(
			sin(_shake_time * freq) * amp,
			cos(_shake_time * (freq * 0.75)) * (amp * 0.55)
		)
	else:
		_shake_offset = Vector2.ZERO

	_position_content()
	queue_redraw()


func _draw() -> void:
	if not _is_built or size.x <= 0 or size.y <= 0:
		return

	var box_rect: Rect2 = Rect2(_shake_offset, size)

	# 1. Background chassis plate
	_bg_style.bg_color = get_theme_color(&"chassis", THEME_TYPE)
	_bg_style.shadow_color = get_theme_color(&"chassis_shadow", THEME_TYPE)
	draw_style_box(_bg_style, box_rect)

	# 2. Time progress bar fill (shrinking right-to-left)
	if _mode != Mode.IDLE and _visual_fill_ratio > 0.001:
		var pad: float = 4.0
		var max_fill_w: float = maxf(size.x - (pad * 2.0), 0.0)
		var fill_w: float = max_fill_w * clampf(_visual_fill_ratio, 0.0, 1.0)
		if fill_w > 4.0:
			var fill_rect: Rect2 = Rect2(Vector2(pad, pad) + _shake_offset, Vector2(fill_w, maxf(size.y - (pad * 2.0), 0.0)))
			var fill_item: StringName = &"fill_listening"
			if _is_urgent:
				fill_item = &"fill_urgent"
			elif _mode == Mode.PAUSED:
				fill_item = &"fill_paused"
			elif _mode == Mode.BETTING:
				fill_item = &"fill_betting"
			_fill_style.bg_color = get_theme_color(fill_item, THEME_TYPE)
			draw_style_box(_fill_style, fill_rect)

	# 3. Outer border (turns red and flashes when urgent!)
	if _is_urgent:
		var pulse: float = 0.5 + 0.5 * sin(_shake_time * _fx().urgent_border_pulse)
		_border_style.border_color = get_theme_color(&"border_urgent", THEME_TYPE).lerp(
			get_theme_color(&"border_urgent_flash", THEME_TYPE), pulse)
	else:
		_border_style.border_color = get_theme_color(&"border", THEME_TYPE)
	draw_style_box(_border_style, box_rect)


func _position_content() -> void:
	if _digits == null or _caption == null or not is_inside_tree():
		return
	var gap: float = 12.0
	var cap_size: Vector2 = _caption.get_combined_minimum_size() if _caption.visible else Vector2.ZERO
	var dig_size: Vector2 = _digits.get_combined_minimum_size()
	var total_w: float = (cap_size.x + gap if _caption.visible else 0.0) + dig_size.x
	var start_x: float = (size.x - total_w) * 0.5 + _shake_offset.x
	var center_y: float = size.y * 0.5 + _shake_offset.y

	if _caption.visible:
		_caption.size = cap_size
		_caption.position = Vector2(start_x, center_y - cap_size.y * 0.5)
		_digits.size = dig_size
		_digits.position = Vector2(start_x + cap_size.x + gap, center_y - dig_size.y * 0.5)
	else:
		_digits.size = dig_size
		_digits.position = Vector2(start_x, center_y - dig_size.y * 0.5)


## Mode plus the caption text to show (translated by the caller; empty hides it).
func set_mode(mode: Mode, caption: String, max_duration: float = -1.0) -> void:
	if not is_node_ready():
		await ready
	var is_mode_change: bool = mode != _mode
	_mode = mode
	_caption_text = caption
	if max_duration > 0.0:
		_max_seconds = max_duration
	elif is_mode_change:
		_max_seconds = -1.0
	_is_urgent = _is_urgent_now()
	_refresh()
	queue_redraw()
	if not is_mode_change:
		return
	_stop_breathing()
	if mode == Mode.PAUSED:
		_dip_digits()
		_start_breathing()
		return
	_pop()


## Remaining seconds of the current phase. Shown rounded up, so "001" lasts until
## the very end. Cheap to call every frame: it only reacts when the integer changes.
func set_seconds(seconds_left: float, max_duration: float = -1.0) -> void:
	if not is_node_ready():
		await ready
	var seconds: int = ceili(maxf(seconds_left, 0.0))
	if max_duration > 0.0:
		_max_seconds = max_duration
	elif _max_seconds <= 0.0 or seconds_left > _max_seconds:
		_max_seconds = maxf(seconds_left, 1.0)

	if _mode == Mode.IDLE or _max_seconds <= 0.0:
		_target_fill_ratio = 0.0
	else:
		_target_fill_ratio = clampf(seconds_left / _max_seconds, 0.0, 1.0)

	if seconds == _seconds_shown:
		return
	_seconds_shown = seconds
	var was_urgent: bool = _is_urgent
	_is_urgent = _is_urgent_now()
	_refresh()
	queue_redraw()
	if _mode == Mode.IDLE or _mode == Mode.PAUSED:
		return
	if _is_urgent:
		_punch_tick()
		if not was_urgent:
			_pop()


func _is_urgent_now() -> bool:
	if _seconds_shown < 0:
		return false
	match _mode:
		Mode.LISTENING:
			return _seconds_shown <= LISTENING_URGENT_SECONDS
		Mode.BETTING:
			return _seconds_shown <= BETTING_URGENT_SECONDS
	return false


## Pushes the current state into the labels: roles, caption and digits text.
func _refresh() -> void:
	_digits.theme_type_variation = DIGIT_ROLE_URGENT if _is_urgent else DIGIT_ROLES[_mode]
	_caption.theme_type_variation = CAPTION_ROLE_URGENT if _is_urgent else CAPTION_ROLES[_mode]
	_caption.text = _caption_text
	_caption.visible = not _caption_text.is_empty()
	_digits.text = _format_digits()
	_position_content()


func _format_digits() -> String:
	if _mode == Mode.IDLE or _seconds_shown < 0:
		return IDLE_TEXT
	if _mode == Mode.BETTING:
		return "%02d" % mini(_seconds_shown, MAX_BETTING_SECONDS)
	return "%03d" % mini(_seconds_shown, MAX_LISTENING_SECONDS)


## A fixed width for the digits keeps "087" -> "07" from nudging the caption around.
func _reserve_digits_width() -> void:
	var font: Font = _digits.get_theme_font(&"font")
	var font_size: int = _digits.get_theme_font_size(&"font_size")
	if font == null:
		return
	var widest: float = font.get_string_size(WIDEST_DIGITS, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_digits.custom_minimum_size.x = ceilf(widest) + 12.0


## The digits kick up and settle each second while urgent, with a brief flash.
func _punch_tick() -> void:
	var fx: ClockJuice = _fx()
	Juice.punch(_digits, fx.tick_punch, Vector2.ONE, CHANNEL_TICK)
	Juice.flash(_digits, fx.tick_flash)
	SfxCatalog.play_in_game(&"clock_tick")


func _pop() -> void:
	Juice.punch(_digits, _fx().mode_pop, Vector2.ONE, CHANNEL_POP)


## Pausing: the digits sink a little and settle, as if the clock let go.
func _dip_digits() -> void:
	Juice.stop(_digits, &"modulate")
	_digits.modulate = Color.WHITE
	Juice.punch(_digits, _fx().pause_dip, Vector2.ONE, CHANNEL_TICK)


func _start_breathing() -> void:
	Juice.pulse(_digits, _fx().pause_breath, Vector2.ONE, CHANNEL_BREATH)


func _stop_breathing() -> void:
	Juice.stop(_digits, CHANNEL_BREATH)
	_digits.modulate = Color.WHITE


func _fx() -> ClockJuice:
	return JuiceProfile.resolve(juice).clock


static func _center_pivot(control: Control) -> void:
	if control != null:
		control.pivot_offset = control.size * 0.5


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_mode, preview_caption, preview_max_seconds, preview_seconds]


## Drives the clock through its public API, exactly as a game scene does.
func _apply_preview() -> void:
	_build()
	set_process(true)
	_preview_left = minf(preview_seconds, preview_max_seconds)
	set_mode(preview_mode, preview_caption, preview_max_seconds)
	set_seconds(_preview_left, preview_max_seconds)


## The pause breath loops on the numbers it started with; a juice edit restarts it.
func _preview_replay() -> void:
	if _mode == Mode.PAUSED:
		_start_breathing()


func _tick_preview(delta: float) -> void:
	_preview_left -= delta
	if _preview_left <= 0.0:
		_preview_left = preview_max_seconds
	set_seconds(_preview_left, preview_max_seconds)


func _preview_restart() -> void:
	if not _preview.allows_action():
		return
	_preview.refresh()


## Lands just above the urgent threshold of the current mode, so the switch is seen live.
func _preview_jump_to_urgent() -> void:
	if not _preview.allows_action():
		return
	var threshold: int = BETTING_URGENT_SECONDS if preview_mode == Mode.BETTING else LISTENING_URGENT_SECONDS
	_preview_left = minf(threshold + 1.5, preview_max_seconds)
	set_seconds(_preview_left, preview_max_seconds)


func _preview_next_mode() -> void:
	if not _preview.allows_action():
		return
	preview_mode = ((int(preview_mode) + 1) % Mode.size()) as Mode
	_preview.refresh()
