@tool
class_name ProgressionJuice
extends Resource

## Juice of the achievements: the toast that announces an unlock and the rows of the
## Achievements modal. One field of `JuiceProfile`; every value has a doc comment and the shipped default.

## The toast slides in from this many pixels above its rest position ...
@export_range(0.0, 400.0, 1.0, "or_greater") var toast_slide_distance: float = 120.0
## ... with this tween ...
@export var toast_in: TweenSpec = TweenSpec.make(0.45, Tween.TRANS_BACK)
## ... stays this many seconds ...
@export_range(0.5, 30.0, 0.1, "or_greater") var toast_hold_seconds: float = 4.0
## ... and fades out with this one.
@export var toast_out: TweenSpec = TweenSpec.make(0.35, Tween.TRANS_QUAD, Tween.EASE_IN)
## The toast pops once as it lands ...
@export var toast_pop: PopSpec = PopSpec.make(Vector2(0.9, 0.9), TweenSpec.make(0.3, Tween.TRANS_BACK))
## ... and flashes.
@export var toast_flash: FlashSpec = FlashSpec.make(Color(1.7, 1.7, 1.7, 1.0), TweenSpec.make(0.5, Tween.TRANS_QUAD))
## Pause between two toasts waiting in the queue.
@export_range(0.0, 5.0, 0.05, "or_greater") var toast_gap_seconds: float = 0.25
## A toast that unlocks an avatar shows its silhouette first, then reveals it after this many seconds ...
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:s") var toast_avatar_reveal_delay: float = 0.6
## ... with this flash on the sticker.
@export var toast_avatar_flash: FlashSpec = FlashSpec.make(Color(2.2, 2.2, 2.2, 1.0), TweenSpec.make(0.45, Tween.TRANS_QUAD))
## A row the Achievements modal has just shown for the first time pops in.
@export var row_pop: PopSpec = PopSpec.make(Vector2(0.92, 0.92), TweenSpec.make(0.25, Tween.TRANS_BACK))
