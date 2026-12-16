@tool
class_name ModalJuice
extends Resource

## Juice of BaseModal open/close, StartCountdown and GameOverPodium.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

@export_group("Open / close")
## Every modal pops in from this scale while it fades in.
@export var open_pop: PopSpec = PopSpec.make(Vector2(0.92, 0.92), TweenSpec.make(0.16))
## Fade-in of the modal, alongside `open_pop`.
@export var open_fade: TweenSpec = TweenSpec.make(0.14, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## Scale the modal shrinks to while it fades out.
@export_range(0.0, 1.5, 0.01) var close_scale: float = 0.94
## Shrink and fade-out of the modal; it is removed when this ends.
@export var close: TweenSpec = TweenSpec.make(0.12, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## The dark veil behind the modals fading in (first modal) and out (last one closed).
@export var dimmer_fade: TweenSpec = TweenSpec.make(0.15, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)

@export_group("Start countdown")
## Each "3", "2", "1", "VIA!" grows from `from_scale` to `overshoot`, then settles to 1.
@export var countdown_pop: PopSpec = PopSpec.make(Vector2(0.2, 0.2), TweenSpec.make(0.22), 1.25, TweenSpec.make(0.18, Tween.TRANS_SINE, Tween.EASE_IN_OUT))
## Fade-in of each step, alongside the first half of `countdown_pop`.
@export var countdown_fade_in: TweenSpec = TweenSpec.make(0.15, Tween.TRANS_SINE)
## Time a number stays on screen after settling, in seconds.
@export_range(0.0, 3.0, 0.01, "or_greater", "suffix:s") var countdown_hold: float = 0.30
## Time "VIA!" stays on screen after settling, in seconds.
@export_range(0.0, 3.0, 0.01, "or_greater", "suffix:s") var countdown_via_hold: float = 0.50
## Scale a number grows to while it fades out (not "VIA!"). It starts with the hold.
@export_range(0.0, 3.0, 0.01, "or_greater") var countdown_exit_scale: float = 1.3
## Growth of a number on its way out.
@export var countdown_exit: TweenSpec = TweenSpec.make(0.15, Tween.TRANS_CUBIC, Tween.EASE_IN)
## Fade of a number on its way out.
@export var countdown_exit_fade: TweenSpec = TweenSpec.make(0.15, Tween.TRANS_SINE, Tween.EASE_IN)
## Fade of the whole overlay after "VIA!".
@export var countdown_dismiss: TweenSpec = TweenSpec.make(0.35, Tween.TRANS_SINE)

@export_group("Game over podium")
## The winner block pops once, a beat after the modal: `tween.delay` is the beat.
@export var podium_pop: PopSpec = PopSpec.make(Vector2(0.6, 0.6), TweenSpec.make(0.16, Tween.TRANS_CUBIC, Tween.EASE_OUT, 0.25), 1.08, TweenSpec.make(0.14))

@export_group("Waiting pips")
## One pip of `PulsePips` (pause overlay, "searching for rooms"): the time it takes to light up,
## and the same again to dim. Linear, like the breath of a status LED.
@export var pip_pulse: TweenSpec = TweenSpec.make(0.45, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## Opacity a pip dims to between pulses (fully lit is 1).
@export_range(0.0, 1.0, 0.01) var pip_dim_alpha: float = 0.25
## Delay between one pip lighting up and the next, in seconds: the pips light in turn.
@export_range(0.0, 1.0, 0.01, "or_greater", "suffix:s") var pip_stagger: float = 0.18
