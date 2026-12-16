@tool
class_name WalletJuice
extends Resource

## Juice of TokenWallet: count punch and flash, dot pops, spend preview pop.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

@export_group("Count")
## The big count on a gain.
@export var gain_punch: PunchSpec = PunchSpec.make(1.5, TweenSpec.make(0.4, Tween.TRANS_ELASTIC))
## The flash that goes with the gain punch.
@export var gain_flash: FlashSpec = FlashSpec.make(Color(2.4, 2.4, 2.4, 1.0), TweenSpec.make(0.35, Tween.TRANS_QUAD))
## The big count on a loss (the digits turn pink through the theme, no flash).
@export var loss_punch: PunchSpec = PunchSpec.make(1.25, TweenSpec.make(0.4, Tween.TRANS_ELASTIC))
## Widest swing of the loss wobble (it fades out linearly).
@export_range(0.0, 45.0, 0.1, "radians_as_degrees") var loss_wobble_angle: float = 0.14
## Back-and-forth swings of the loss wobble.
@export_range(0.0, 10.0, 0.5, "or_greater") var loss_wobble_cycles: float = 3.0
## Length of the loss wobble, in seconds.
@export_range(0.0, 2.0, 0.01, "or_greater", "suffix:s") var loss_wobble_time: float = 0.4

@export_group("Dots")
## A newly filled coin dot pops in.
@export var dot_pop: PopSpec = PopSpec.make(Vector2(0.05, 0.05), TweenSpec.make(0.26))
## Delay between two dots filled by the same change, in seconds.
@export_range(0.0, 0.5, 0.005, "or_greater", "suffix:s") var dot_stagger: float = 0.06

@export_group("Spend preview")
## The "→ N" balance punching in when a power is hovered.
@export var preview_punch: PunchSpec = PunchSpec.make(1.3, TweenSpec.make(0.22))
