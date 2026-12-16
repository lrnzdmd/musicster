@tool
class_name CardJuice
extends Resource

## Juice of Card: hover scale, the hard drop shadow, the flip and the verdict pop.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.
##
## Hover never translates the card (the parent container owns its position): it scales, pushes
## the shadow and, on the retro look, lights the rim. `hover.shadow_offset` is the shadow while
## hovered; the rim glow follows the hover enter/exit durations.

## Hover scale, enter/exit curves and the hovered shadow offset.
@export var hover: HoverSpec = _default_hover()

@export_group("Shadow")
## Shadow offset at rest, in pixels.
@export var shadow_rest: Vector2 = Vector2(5.0, 5.0)
## Shadow offset while the card is lifted by a drag, in pixels.
@export var shadow_drag: Vector2 = Vector2(12.0, 14.0)
## Shadow move when the hover starts.
@export var shadow_enter: TweenSpec = TweenSpec.make(0.12, Tween.TRANS_CUBIC)
## Shadow move when the hover ends.
@export var shadow_exit: TweenSpec = TweenSpec.make(0.14, Tween.TRANS_CUBIC)
## Shadow move when a drag lifts or drops the card.
@export var shadow_lift: TweenSpec = TweenSpec.make(0.10, Tween.TRANS_CUBIC)

@export_group("Flip & verdict")
## First half of the flip: the card narrows to nothing on X, as if turning away.
@export var flip_squash: TweenSpec = TweenSpec.make(0.13, Tween.TRANS_QUAD, Tween.EASE_IN)
## Second half: the new face opens past its rest size (`flip_open_scale`)...
@export var flip_open: TweenSpec = TweenSpec.make(0.14)
## ...to this multiple of the rest scale, X and Y apart (taller than wide reads as a "pop").
@export var flip_open_scale: Vector2 = Vector2(1.08, 1.12)
## ...and settles back to rest.
@export var flip_settle: TweenSpec = TweenSpec.make(0.08, Tween.TRANS_QUAD, Tween.EASE_IN_OUT)
## The year banner popping when the verdict is known.
@export var verdict_pop: TweenSpec = TweenSpec.make(0.35, Tween.TRANS_ELASTIC)
## Scale the banner pops from (1 = no pop).
@export_range(0.0, 1.5, 0.01) var verdict_from_scale: float = 0.6
## Wait before the pop when the verdict lands mid-flip, so the face is open first, in seconds.
@export_range(0.0, 1.0, 0.01, "suffix:s") var verdict_flip_wait: float = 0.27
## The retro look's verdict tint fading in.
@export var verdict_blend: TweenSpec = TweenSpec.make(0.35, Tween.TRANS_LINEAR)

@export_group("Quiz options")
## A Quiz option card growing to (or shrinking from) its emphasis size when picked or voted.
@export var option_emphasis: TweenSpec = TweenSpec.make(0.25)
## A Quiz option card dimming or lighting back up as choices are ruled out.
@export var option_dim: TweenSpec = TweenSpec.make(0.25, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## Size of the right card on the reveal (1 = no emphasis).
@export_range(1.0, 1.5, 0.005) var option_chosen_scale: float = 1.08
## Size of the card a guesser answered with.
@export_range(1.0, 1.5, 0.005) var option_answered_scale: float = 1.05
## Opacity of the wrong cards on the reveal.
@export_range(0.0, 1.0, 0.01) var option_dimmed_alpha: float = 0.35
## Opacity of the wrong card you picked yourself (a bit brighter than the others).
@export_range(0.0, 1.0, 0.01) var option_wrong_pick_alpha: float = 0.7
## A voter's name tag fading in under the card they voted for.
@export var option_vote_tag_fade: TweenSpec = TweenSpec.make(0.2, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## Delay between one voter tag and the next, in seconds.
@export_range(0.0, 0.5, 0.005, "or_greater", "suffix:s") var option_vote_tag_stagger: float = 0.08
## The option cards pop in from this scale when a round starts ...
@export_range(0.0, 1.0, 0.01) var option_enter_from_scale: float = 0.9
## ... with this curve ...
@export var option_enter: TweenSpec = TweenSpec.make(0.24)
## ... one after the other, this many seconds apart.
@export_range(0.0, 0.5, 0.005, "or_greater", "suffix:s") var option_enter_stagger: float = 0.025
## A pressed card or button dips to this scale ...
@export_range(0.5, 1.0, 0.005) var option_press_from_scale: float = 0.96
## ... springs up to this one ...
@export_range(1.0, 1.5, 0.005) var option_press_peak_scale: float = 1.025
## ... with this curve ...
@export var option_press_up: TweenSpec = TweenSpec.make(0.1, Tween.TRANS_QUAD)
## ... and settles back to rest with this one.
@export var option_press_settle: TweenSpec = TweenSpec.make(0.18, Tween.TRANS_QUAD, Tween.EASE_IN_OUT)

@export_group("Score beat")
## Musicabanda / MusicQuiz: the coloured ring around each scored card grows to this scale ...
@export_range(1.0, 2.0, 0.01) var score_ring_scale: float = 1.24
## ... with this curve ...
@export var score_ring_grow: TweenSpec = TweenSpec.make(0.55, Tween.TRANS_QUAD)
## ... while it fades out with this one.
@export var score_ring_fade: TweenSpec = TweenSpec.make(0.55, Tween.TRANS_QUAD, Tween.EASE_IN)
## The "+N" label pops from this scale ...
@export_range(0.0, 1.0, 0.01) var score_points_from_scale: float = 0.55
## ... past its size to this one ...
@export_range(1.0, 2.0, 0.01) var score_points_peak_scale: float = 1.12
## ... with this curve ...
@export var score_points_pop: TweenSpec = TweenSpec.make(0.18)
## ... settles back to rest with this one ...
@export var score_points_settle: TweenSpec = TweenSpec.make(0.12, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## ... stays this long, in seconds ...
@export_range(0.0, 3.0, 0.01, "or_greater", "suffix:s") var score_points_hold: float = 0.3
## ... and fades out with this one.
@export var score_points_fade: TweenSpec = TweenSpec.make(0.25, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)

@export_group("Foil")
## How strongly card velocity sweeps the foil light and diffraction phase.
@export_range(0.0, 3.0, 0.05) var foil_motion_reactivity: float = 1.0
## How strongly card tilt (tabletop tilt, flight angle) rotates foil reflection.
@export_range(0.0, 3.0, 0.05) var foil_tilt_reactivity: float = 1.0
## How fast the foil light tracks target focus (higher = crisper).
@export_range(1.0, 20.0, 0.5) var foil_light_follow_speed: float = 6.0
## Speed of the gentle ambient idle shimmer when the card is resting.
@export_range(0.0, 2.0, 0.05) var foil_idle_shimmer_speed: float = 0.35
## Speed of the moving light sweep across the card surface.
@export_range(0.05, 2.0, 0.05) var foil_light_speed: float = 0.30
## Multiplier for extra foil light & shimmer movement when the card is moved or dragged.
@export_range(0.0, 5.0, 0.1) var foil_drag_boost: float = 1.6

static func _default_hover() -> HoverSpec:
	var spec := HoverSpec.make(1.035, TweenSpec.make(0.12), TweenSpec.make(0.14, Tween.TRANS_QUAD))
	spec.shadow_offset = Vector2(9.0, 9.0)
	return spec
