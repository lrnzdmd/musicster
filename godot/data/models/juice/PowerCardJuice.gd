@tool
class_name PowerCardJuice
extends Resource

## Juice of PowerCard: hover, punch, ready pop, flash.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

## Hover on a READY card. `lift` and `shadow_offset` are unused: the card grows from its
## bottom edge instead.
@export var hover: HoverSpec = HoverSpec.make(1.06, TweenSpec.make(0.18), TweenSpec.make(0.14, Tween.TRANS_QUAD))
## The power was used (by anyone). `scale` is absolute, not relative to the hover size; the
## card settles back on whatever it rests at.
@export var punch: PunchSpec = PunchSpec.make(1.14, TweenSpec.make(0.34))
## Recharged while visible: a small nudge says "usable again". Absolute scale, like `punch`.
@export var ready_pop: PunchSpec = PunchSpec.make(1.1, TweenSpec.make(0.34))
## Brightness flash that goes with `punch`.
@export var flash: FlashSpec = FlashSpec.make(Color(1.8, 1.8, 1.8, 1.0), TweenSpec.make(0.3, Tween.TRANS_QUAD))
