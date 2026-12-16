class_name MatchClock
extends Node

## Presenter between a mode and its `TurnClock` (docs/REFACTOR_PLAN.md, Phase 5).
##
## Every frame a mode works out the clock's mode, caption and seconds. `TurnClock.set_mode`
## replays an animation, so it must only be called when the mode or the caption actually
## changes; this node keeps that cache, which each scene used to copy.

## The clock of the top bar.
@export var clock: TurnClock
## While its tape is held the clock waits, full and breathing, under "PRONTI"; the drop switches
## it back to the mode's own look, and that switch is the clock's pop.
@export var tape_drop: TapeDrop

var _mode: TurnClock.Mode = TurnClock.Mode.IDLE
var _caption: String = ""
## True when the next `show_state` must set the mode again whatever it is (`invalidate`).
var _stale: bool = false


## Shows the state; safe to call every frame. `max_duration` scales the arc (-1 keeps the
## clock's own default).
func show_state(mode: TurnClock.Mode, caption: String, seconds: float, max_duration: float = -1.0) -> void:
	if clock == null:
		return
	if tape_drop != null and tape_drop.is_holding() and mode != TurnClock.Mode.IDLE:
		mode = TurnClock.Mode.PAUSED
		if caption != tr("MB_CLOCK_LOADING") and caption != tr("CLOCK_PAUSED"):
			caption = tr("CLOCK_READY")
	if _stale or mode != _mode or caption != _caption:
		_stale = false
		_mode = mode
		_caption = caption
		clock.set_mode(mode, caption, max_duration)
	clock.set_seconds(seconds, max_duration)


## The mode currently shown.
func current_mode() -> TurnClock.Mode:
	return _mode


## Forces the next `show_state` to set the mode again (after the clock was rebuilt).
func invalidate() -> void:
	# A flag, not an impossible caption: a NUL character in a string literal makes Godot print a
	# Unicode parsing error every time the script is compiled.
	_stale = true
