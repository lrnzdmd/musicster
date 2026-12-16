@tool
class_name ScreenJuice
extends Resource

## Juice of the screen frame: the background crossfade between screens and the chat dock.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

## The title and table backgrounds crossfading when the screen changes (menu ↔ table).
@export var background_crossfade: TweenSpec = TweenSpec.make(0.25, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## The chat box growing or shrinking when it opens or closes in its corner.
@export var chat_expand: TweenSpec = TweenSpec.make(0.22)

@export_group("Lobby cameo")
## Now and then an unlocked character walks onto the main menu: the wait between two visits is
## random between these two, in seconds.
@export_range(1.0, 120.0, 0.5, "or_greater", "suffix:s") var cameo_wait_min: float = 9.0
## The longest wait between two visits.
@export_range(1.0, 120.0, 0.5, "or_greater", "suffix:s") var cameo_wait_max: float = 18.0
## The character slides in from the edge with this ...
@export var cameo_in: TweenSpec = TweenSpec.make(0.55, Tween.TRANS_BACK)
## ... strikes a pose for this long ...
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var cameo_hold: float = 1.8
## ... and leaves with this.
@export var cameo_out: TweenSpec = TweenSpec.make(0.4, Tween.TRANS_QUAD, Tween.EASE_IN)
