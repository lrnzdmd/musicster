@tool
class_name RecentSongsJuice
extends Resource

## Juice of RecentSongsPanel: the song just revealed pops in at the top of the list and flashes.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

## The newest song grows in from this scale.
@export var row_pop: PopSpec = PopSpec.make(Vector2(0.85, 0.85), TweenSpec.make(0.35, Tween.TRANS_BACK))
## ... and flashes once, so the eye finds it after the verdict.
@export var row_flash: FlashSpec = FlashSpec.make(Color(1.6, 1.6, 1.6, 1.0), TweenSpec.make(0.45, Tween.TRANS_QUAD))
