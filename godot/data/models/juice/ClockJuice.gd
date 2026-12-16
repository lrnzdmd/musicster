@tool
class_name ClockJuice
extends Resource

## Juice of TurnClock: tick punch and flash, mode pop, pause dip, urgent breath.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

@export_group("Digits")
## Each second while urgent: the digits kick up and settle.
@export var tick_punch: PunchSpec = PunchSpec.make(1.25, TweenSpec.make(0.28))
## Each second while urgent: a brief over-bright flash of the digits.
@export var tick_flash: FlashSpec = FlashSpec.make(Color(1.8, 1.8, 1.8, 1.0), TweenSpec.make(0.25, Tween.TRANS_QUAD))
## A new mode, or the switch to urgent: the digits pop from this size back to rest.
@export var mode_pop: PunchSpec = PunchSpec.make(1.14, TweenSpec.make(0.34))
## Pausing: the digits sink a little and settle, as if the clock let go.
@export var pause_dip: PunchSpec = PunchSpec.make(0.9, TweenSpec.make(0.4, Tween.TRANS_ELASTIC))
## While paused: the digits fade in and out (alpha only).
@export var pause_breath: PulseSpec = PulseSpec.make(1.0, 0.55, 1.2)

@export_group("Chassis")
## How fast the bar follows the remaining time, in fill ratio per second.
@export_range(0.1, 20.0, 0.1, "or_greater") var drain_speed: float = 2.5
## Urgent vibration of the whole clock: angular speed of the horizontal wobble.
@export_range(0.0, 200.0, 0.5, "or_greater") var urgent_shake_frequency: float = 52.0
## Urgent vibration: horizontal amplitude in pixels (vertical is 55% of it).
@export_range(0.0, 20.0, 0.1, "or_greater") var urgent_shake_amplitude: float = 2.4
## Urgent border: angular speed of the red/pink pulse.
@export_range(0.0, 100.0, 0.5, "or_greater") var urgent_border_pulse: float = 16.0
