@tool
class_name BannerJuice
extends Resource

## Juice of PhaseBanner: squash out, entrance, wobble, countdown punch, shake.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

@export_group("Phase change")
## Leaving phase: the plate squashes vertically and fades out before the new one enters.
@export var squash: TweenSpec = TweenSpec.make(0.08, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## Vertical scale the plate squashes to.
@export_range(0.0, 1.0, 0.01) var squash_scale_y: float = 0.7

@export_group("Entrance")
## Plate and title start at this size, relative to rest.
@export_range(0.0, 2.0, 0.01) var enter_start_scale: float = 0.85
## The plate overshoots to this size before settling.
@export_range(1.0, 2.0, 0.01, "or_greater") var enter_peak_scale: float = 1.06
## Start → peak (the plate also fades in over this duration, linearly).
@export var enter_rise: TweenSpec = TweenSpec.make(0.12, Tween.TRANS_QUAD)
## Peak → rest, starting when the rise ends. The wobble unwinds with this curve over rise + settle.
@export var enter_settle: TweenSpec = TweenSpec.make(0.3, Tween.TRANS_ELASTIC)
## Tilt the plate enters with, in degrees; alternates sides on every phase.
@export_range(0.0, 15.0, 0.1, "or_greater") var wobble_degrees: float = 1.5
## Title fade-in (its delay is the beat after the plate).
@export var title_fade: TweenSpec = TweenSpec.make(0.1, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT, 0.05)
## Title grow from the start scale to rest.
@export var title_pop: TweenSpec = TweenSpec.make(0.3, Tween.TRANS_BACK, Tween.EASE_OUT, 0.05)
## Wait before the subtitle fades in during the entrance, in seconds.
@export_range(0.0, 1.0, 0.01, "or_greater", "suffix:s") var subtitle_enter_delay: float = 0.12

@export_group("Subtitle")
## Subtitle-only update: fade out of the old text.
@export var subtitle_fade_out: TweenSpec = TweenSpec.make(0.08, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## Fade in of the new text (also used by the entrance).
@export var subtitle_fade_in: TweenSpec = TweenSpec.make(0.14, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)

@export_group("Pill")
## Compact top-bar pill: the plate enters from this size.
@export_range(0.0, 2.0, 0.01) var pill_start_scale: float = 0.92
## Pill fade-in.
@export var pill_fade: TweenSpec = TweenSpec.make(0.1, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## Pill grow to rest.
@export var pill_pop: TweenSpec = TweenSpec.make(0.22)
## Pill width following a new title.
@export var pill_width: TweenSpec = TweenSpec.make(0.22, Tween.TRANS_QUAD)

@export_group("Countdown")
## Every new second of the big countdown.
@export var countdown_punch: PunchSpec = PunchSpec.make(1.35, TweenSpec.make(0.35))
## The last seconds: a harder punch.
@export var urgent_countdown_punch: PunchSpec = PunchSpec.make(1.7, TweenSpec.make(0.35))
## The last seconds: the plate shakes sideways with decaying swings (ends on the last offset).
@export var urgent_shake: ShakeSpec = ShakeSpec.make(PackedFloat32Array([-10.0, 9.0, -7.0, 5.0, -2.0, 0.0]), 0.035)
