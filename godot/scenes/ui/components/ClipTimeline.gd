@tool
class_name ClipTimeline
extends Control

## The clip of one of the player's own MP3s, on a bar as long as the song (docs/LOCAL_MUSIC_PLAN.md,
## Phase 4): the window a match plays is a block the player drags, snapped to whole seconds; the
## range its random offset can reach is shaded on both sides; a playhead shows where an
## audition is. It decides nothing: the owner (`ClipEditModal`) reads `window_moved`.
##
## Every colour is a theme item of the `ClipTimeline` type, declared in both shipped themes.
## Previewable in the editor ("Editor Preview" group, see EditorPreview); inert until then.

## The player moved the window (while dragging, or with the arrow keys); `start_ms` is snapped.
signal window_moved(start_ms: int)

const THEME_TYPE: StringName = &"ClipTimeline"
## The window moves in whole seconds.
const SNAP_MS: int = 1000
## A tick on the bar every minute of the song.
const TICK_MS: int = 60000
const BORDER_WIDTH: float = 2.0
const PLAYHEAD_WIDTH: float = 3.0
## Share of the bar's height a minute tick takes, from the bottom.
const TICK_HEIGHT_RATIO: float = 0.3

@export_group("Editor Preview")
## Draws a song with a clip in the editor so the look can be tuned without a deck. The game
## never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export_range(30.0, 600.0, 1.0, "suffix:s") var preview_song_seconds: float = 240.0
@export_range(0.0, 600.0, 1.0, "suffix:s") var preview_start_seconds: float = 105.0
@export_range(30.0, 45.0, 1.0, "suffix:s") var preview_clip_seconds: float = 30.0
@export_range(0.0, 30.0, 1.0, "suffix:s") var preview_jitter_seconds: float = 20.0
## Where the playhead sits; negative hides it.
@export_range(-1.0, 600.0, 1.0, "suffix:s") var preview_playhead_seconds: float = 112.0
@export_tool_button("Window +10 s", "MoveRight") var _preview_nudge_button: Callable = _preview_nudge
@export_tool_button("Playhead on/off", "Play") var _preview_playhead_button: Callable = _preview_toggle_playhead

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

var _duration_ms: int = 0
var _start_ms: int = 0
var _length_ms: int = 0
var _jitter_ms: int = 0
var _playhead_ms: int = -1
## While dragging: how far from the window start the bar was grabbed.
var _grab_ms: int = -1


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_preview.sync(preview_enabled)


## Shows a song of `duration_ms` with a window of `length_ms` from `start_ms`, whose random offset
## reaches `jitter_ms` either way. The playhead is hidden.
func setup(duration_ms: int, start_ms: int, length_ms: int, jitter_ms: int) -> void:
	_duration_ms = maxi(duration_ms, 0)
	_length_ms = clampi(length_ms, 0, _duration_ms)
	_jitter_ms = maxi(jitter_ms, 0)
	_playhead_ms = -1
	_start_ms = clamp_start(start_ms)
	queue_redraw()


## Moves the window (snapped, kept inside the song) without emitting `window_moved`.
func set_window_start(start_ms: int) -> void:
	_start_ms = clamp_start(start_ms)
	queue_redraw()


func get_window_start() -> int:
	return _start_ms


## The playhead at `position_ms`; -1 hides it.
func set_playhead(position_ms: int) -> void:
	if position_ms != _playhead_ms:
		_playhead_ms = position_ms
		queue_redraw()


## `start_ms` snapped to whole seconds and kept so the window stays inside the song.
func clamp_start(start_ms: int) -> int:
	var snapped_ms: int = roundi(float(start_ms) / SNAP_MS) * SNAP_MS
	return clampi(snapped_ms, 0, maxi(_duration_ms - _length_ms, 0))


## The song time under the local x coordinate `x`.
func time_at(x: float) -> int:
	if size.x <= 0.0:
		return 0
	return roundi(clampf(x / size.x, 0.0, 1.0) * _duration_ms)


func _x_of(time_ms: int) -> float:
	return 0.0 if _duration_ms <= 0 else size.x * clampf(float(time_ms) / _duration_ms, 0.0, 1.0)


func _draw() -> void:
	if EditorPreview.is_inert(preview_enabled) or _duration_ms <= 0:
		return
	var h: float = size.y
	draw_rect(Rect2(Vector2.ZERO, size), _colour(&"track"))
	var tick: Color = _colour(&"tick")
	for at in range(TICK_MS, _duration_ms, TICK_MS):
		var x: float = _x_of(at)
		draw_line(Vector2(x, h * (1.0 - TICK_HEIGHT_RATIO)), Vector2(x, h), tick, 1.0)
	if _jitter_ms > 0:
		var reach_from: float = _x_of(_start_ms - _jitter_ms)
		var reach_to: float = _x_of(_start_ms + _length_ms + _jitter_ms)
		draw_rect(Rect2(reach_from, 0.0, reach_to - reach_from, h), _colour(&"jitter"))
	var window: Rect2 = Rect2(_x_of(_start_ms), 0.0, _x_of(_start_ms + _length_ms) - _x_of(_start_ms), h)
	draw_rect(window, _colour(&"window"))
	draw_rect(window, _colour(&"window_border"), false, BORDER_WIDTH)
	if _playhead_ms >= 0:
		var px: float = _x_of(_playhead_ms)
		draw_line(Vector2(px, 0.0), Vector2(px, h), _colour(&"playhead"), PLAYHEAD_WIDTH)


func _colour(item: StringName) -> Color:
	return get_theme_color(item, THEME_TYPE)


func _gui_input(event: InputEvent) -> void:
	if EditorPreview.is_inert(preview_enabled) or _duration_ms <= 0:
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			var at: int = time_at(button.position.x)
			# Grabbing the window keeps the grab point under the mouse; elsewhere the window jumps
			# to be centred there.
			var inside: bool = at >= _start_ms and at <= _start_ms + _length_ms
			_grab_ms = at - _start_ms if inside else _length_ms / 2
			_drag_to(at)
			grab_focus()
		else:
			_grab_ms = -1
		accept_event()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _grab_ms >= 0:
		_drag_to(time_at(motion.position.x))
		accept_event()
		return
	if event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"ui_right"):
		var step: int = SNAP_MS if event.is_action_pressed(&"ui_right") else -SNAP_MS
		_move_to(_start_ms + step)
		accept_event()


func _drag_to(at_ms: int) -> void:
	_move_to(at_ms - _grab_ms)


func _move_to(start_ms: int) -> void:
	var placed: int = clamp_start(start_ms)
	if placed == _start_ms:
		return
	_start_ms = placed
	queue_redraw()
	window_moved.emit(_start_ms)


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_song_seconds, preview_start_seconds, preview_clip_seconds, preview_jitter_seconds, preview_playhead_seconds]


## Drives the timeline through its public API, exactly as the clip modal does.
func _apply_preview() -> void:
	setup(roundi(preview_song_seconds * 1000.0), roundi(preview_start_seconds * 1000.0),
		roundi(preview_clip_seconds * 1000.0), roundi(preview_jitter_seconds * 1000.0))
	set_playhead(roundi(preview_playhead_seconds * 1000.0) if preview_playhead_seconds >= 0.0 else -1)


func _preview_nudge() -> void:
	if not _preview.allows_action():
		return
	preview_start_seconds = fmod(preview_start_seconds + 10.0, maxf(preview_song_seconds - preview_clip_seconds, 1.0))
	_preview.refresh()


func _preview_toggle_playhead() -> void:
	if not _preview.allows_action():
		return
	preview_playhead_seconds = -1.0 if preview_playhead_seconds >= 0.0 else preview_start_seconds + 5.0
	_preview.refresh()
