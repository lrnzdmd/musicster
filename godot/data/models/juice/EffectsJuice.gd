@tool
class_name EffectsJuice
extends Resource

## Juice of ActiveEffectsStrip: chip pop-in, shrink-out, seconds tick punch.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

## A new chip pops in from tiny.
@export var chip_pop: PopSpec = PopSpec.make(Vector2(0.05, 0.05), TweenSpec.make(0.45, Tween.TRANS_ELASTIC))
## An expired chip shrinks to this scale while fading out ...
@export var chip_shrink_to: Vector2 = Vector2(0.05, 0.05)
## ... with this step.
@export var chip_shrink: TweenSpec = TweenSpec.make(0.18, Tween.TRANS_BACK, Tween.EASE_IN)
## The seconds label punches on every tick.
@export var tick_punch: PunchSpec = PunchSpec.make(1.12, TweenSpec.make(0.25))
