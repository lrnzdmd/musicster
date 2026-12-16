@tool
class_name SlotJuice
extends Resource

## Juice of TimelineSlot: plus highlight, open/fold, idle pulse.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

@export_group("Open / fold")
## Opening: the height snaps first (the card "pops up")…
@export var expand_height: TweenSpec = TweenSpec.make(0.22)
## …and the width follows, so the neighbours are pushed aside a beat later.
@export var expand_width: TweenSpec = TweenSpec.make(0.38)
## Folding back to the small square, both axes, in seconds.
@export_range(0.01, 2.0, 0.01, "or_greater", "suffix:s") var collapse_duration: float = 0.25
## How far the fold dips below the square before settling (ease-out-back strength). A plain
## BACK curve overshoots ~10 %, far too much for a fold-away.
@export_range(0.0, 5.0, 0.05, "or_greater") var collapse_undershoot: float = 1.2

@export_group("Highlight")
## Hover / drag-over on: fill, border colour, [+] pop and tint. Transition and easing apply to all.
@export var highlight_in: TweenSpec = TweenSpec.make(0.15, Tween.TRANS_CUBIC)
## Hover / drag-over off.
@export var highlight_out: TweenSpec = TweenSpec.make(0.18, Tween.TRANS_CUBIC)
## The [+] grows to this while highlighted.
@export_range(0.5, 3.0, 0.01, "or_greater") var plus_highlight_scale: float = 1.25
## The theme sizes the [+] for a card-sized slot; this is its scale inside the small square.
@export_range(0.1, 2.0, 0.01) var collapsed_plus_scale: float = 0.65

@export_group("Click")
## Click: the slot dips to this size…
@export_range(0.5, 1.0, 0.01) var click_dip_scale: float = 0.96
## …in this step…
@export var click_dip: TweenSpec = TweenSpec.make(0.06, Tween.TRANS_QUAD, Tween.EASE_IN_OUT)
## …and comes back to rest with this one.
@export var click_settle: TweenSpec = TweenSpec.make(0.1)

@export_group("Bet token")
## A bet lands on the slot: the token pops in (a little overshoot, then it settles).
@export var bet_token_pop: PopSpec = PopSpec.make(Vector2(0.3, 0.3), TweenSpec.make(0.22, Tween.TRANS_BACK), 1.12, TweenSpec.make(0.12))

@export_group("Idle pulse")
## One beat of the collapsed square, in seconds.
@export_range(0.1, 5.0, 0.01, "or_greater", "suffix:s") var pulse_period: float = 1.1
## Share of the beat spent growing (the bouncy part); the rest is a soft shrink back.
@export_range(0.05, 0.95, 0.01) var pulse_rise_share: float = 0.4
## Smallest size of the beat.
@export_range(0.5, 1.5, 0.005) var pulse_min_scale: float = 0.92
## Largest size of the beat.
@export_range(0.5, 1.5, 0.005) var pulse_max_scale: float = 1.06
## Curve of the growing part.
@export var pulse_rise_transition: Tween.TransitionType = Tween.TRANS_BACK
## Easing of the growing part (in, out or both).
@export var pulse_rise_easing: Tween.EaseType = Tween.EASE_OUT
## Curve of the shrinking part.
@export var pulse_fall_transition: Tween.TransitionType = Tween.TRANS_SINE
## Easing of the shrinking part (in, out or both).
@export var pulse_fall_easing: Tween.EaseType = Tween.EASE_IN_OUT
## Part of a beat each slot index is shifted by, so neighbours never beat together.
@export_range(0.0, 1.0, 0.01) var pulse_phase_step: float = 0.29
## How fast the pulse fades in and out when the slot starts or stops pulsing (weight per second).
@export_range(0.1, 30.0, 0.1, "or_greater") var pulse_blend_speed: float = 6.0
## Below this share of the open size the slot counts as a square again and may pulse.
@export_range(0.0, 1.0, 0.01) var pulse_resume_progress: float = 0.15
