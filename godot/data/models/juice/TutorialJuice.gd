@tool
class_name TutorialJuice
extends Resource

## Juice of the tutorials (`TutorialModal`): the guide walking in, the speech bubble and the page
## turns. One field of `JuiceProfile`; every value has a doc comment and the shipped default.

## The guide slides in from this many pixels to the left of its place ...
@export_range(0.0, 600.0, 1.0, "or_greater", "suffix:px") var guide_slide_distance: float = 260.0
## ... with this tween.
@export var guide_in: TweenSpec = TweenSpec.make(0.5, Tween.TRANS_BACK)
## The speech bubble pops in after the guide, and again at every page.
@export var bubble_pop: PopSpec = PopSpec.make(Vector2(0.85, 0.85), TweenSpec.make(0.3, Tween.TRANS_BACK))
## The bubble's text types in at this many characters per second (0 = all at once).
@export_range(0.0, 400.0, 1.0, "or_greater") var type_chars_per_second: float = 70.0
## The page pip that lights up pops.
@export var pip_pop: PopSpec = PopSpec.make(Vector2(1.5, 1.5), TweenSpec.make(0.25, Tween.TRANS_BACK))
## The pip of a page not shown yet, or already left, is drawn at this opacity.
@export_range(0.0, 1.0, 0.01) var pip_dim_alpha: float = 0.35
## A diorama fades in with this tween when its page opens.
@export var diorama_in: TweenSpec = TweenSpec.make(0.3, Tween.TRANS_QUAD)
## A match tip fades in with this tween.
@export var tip_in: TweenSpec = TweenSpec.make(0.25, Tween.TRANS_QUAD)
## How many seconds a tip stays on screen before fading out.
@export_range(1.0, 10.0, 0.1, "suffix:s") var tip_hold: float = 4.5
## A match tip fades out with this tween.
@export var tip_out: TweenSpec = TweenSpec.make(0.35, Tween.TRANS_QUAD)
