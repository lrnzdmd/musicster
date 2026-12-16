@tool
class_name SeatJuice
extends Resource

## Juice of PlayerSeat: pips, token and point punches, status chip, active-turn grow, breath.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

@export_group("Progress pips")
## A newly filled pip pops from tiny, past its size and back.
@export var pip_pop: PopSpec = PopSpec.make(Vector2(0.05, 0.05), TweenSpec.make(0.12, Tween.TRANS_QUAD), 1.3, TweenSpec.make(0.14))
## Delay between two pips filled by the same change, in seconds.
@export_range(0.0, 0.5, 0.005, "or_greater", "suffix:s") var pip_stagger: float = 0.07

@export_group("Tokens")
## The token counter on a gain.
@export var token_gain_punch: PunchSpec = PunchSpec.make(1.5, TweenSpec.make(0.4, Tween.TRANS_ELASTIC))
## The flash that goes with the gain punch.
@export var token_gain_flash: FlashSpec = FlashSpec.make(Color(2.4, 2.4, 2.4, 1.0), TweenSpec.make(0.35, Tween.TRANS_QUAD))
## The token counter on a loss: a smaller punch, a red flash and a wobble.
@export var token_loss_punch: PunchSpec = PunchSpec.make(1.25, TweenSpec.make(0.4, Tween.TRANS_ELASTIC))
## The red flash that goes with the loss punch.
@export var token_loss_flash: FlashSpec = FlashSpec.make(Color(1.0, 0.35, 0.35, 1.0), TweenSpec.make(0.35, Tween.TRANS_QUAD))
## Widest swing of the loss wobble (it fades out linearly).
@export_range(0.0, 45.0, 0.1, "radians_as_degrees") var token_loss_wobble_angle: float = 0.14
## Back-and-forth swings of the loss wobble.
@export_range(0.0, 10.0, 0.5, "or_greater") var token_loss_wobble_cycles: float = 3.0
## Length of the loss wobble, in seconds.
@export_range(0.0, 2.0, 0.01, "or_greater", "suffix:s") var token_loss_wobble_time: float = 0.4

@export_group("Points")
## The "N POINTS" label when the points go up (Musicabanda).
@export var points_punch: PunchSpec = PunchSpec.make(1.5, TweenSpec.make(0.4, Tween.TRANS_ELASTIC))
## The flash that goes with the points punch.
@export var points_flash: FlashSpec = FlashSpec.make(Color(2.4, 2.4, 2.4, 1.0), TweenSpec.make(0.35, Tween.TRANS_QUAD))

@export_group("Status chip")
## A new status pops the chip from small, past its size and back.
@export var chip_pop: PopSpec = PopSpec.make(Vector2(0.6, 0.6), TweenSpec.make(0.12, Tween.TRANS_QUAD), 1.15, TweenSpec.make(0.13))
## Breath of the GUESSING chip ("someone is thinking right now").
@export var chip_pulse: PulseSpec = PulseSpec.make(1.06, 0.7, 0.45)

@export_group("Active turn")
## The plate growing to its active size.
@export var activate_grow: TweenSpec = TweenSpec.make(0.35)
## Bump of the plate when the turn starts: up to this scale ...
@export_range(1.0, 2.0, 0.005, "or_greater") var activate_bump_scale: float = 1.07
## ... with this step ...
@export var activate_bump: TweenSpec = TweenSpec.make(0.15, Tween.TRANS_QUAD)
## ... then back to rest with this one (starts when the bump ends).
@export var activate_settle: TweenSpec = TweenSpec.make(0.25)
## The turn tag drops in from this scale ...
@export_range(1.0, 4.0, 0.05, "or_greater") var tag_drop_scale: float = 1.9
## ... with this curve ...
@export var tag_drop: TweenSpec = TweenSpec.make(0.55, Tween.TRANS_BOUNCE)
## ... while fading in with this one.
@export var tag_fade_in: TweenSpec = TweenSpec.make(0.12, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## The plate shrinking back when the turn ends.
@export var deactivate_shrink: TweenSpec = TweenSpec.make(0.25, Tween.TRANS_CUBIC)
## The plate's scale returning to rest when the turn ends.
@export var deactivate_settle: TweenSpec = TweenSpec.make(0.25)
## The turn tag fading out (and its scale resetting) when the turn ends.
@export var tag_fade_out: TweenSpec = TweenSpec.make(0.15, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)
## Idle breath of the active plate. `alpha` is unused: the corner wedges brighten instead.
@export var breath: PulseSpec = PulseSpec.make(1.02, 1.0, 0.6)
## How much the corner wedges lighten at the top of the breath (0 = not at all, 1 = white).
@export_range(0.0, 1.0, 0.01) var breath_marks_lighten: float = 0.4

@export_group("Avatar sticker")
## How crooked the avatar sticker sits (`AvatarSticker`, seats and lobby); negative leans left.
@export_range(-45.0, 45.0, 0.1, "radians_as_degrees") var sticker_tilt: float = -0.12
## Position offset for the sticker sprite relative to its box center; negative X shifts left, away from the score.
@export var sticker_offset: Vector2 = Vector2(-18.0, 0.0)
## The sticker pops when its character changes pose (the turn starts, a win).
@export var sticker_pose_pop: PopSpec = PopSpec.make(Vector2(0.8, 0.8), TweenSpec.make(0.12, Tween.TRANS_QUAD), 1.12, TweenSpec.make(0.16))
## How long a reaction pose (a right or wrong card, a theft, a power) stays before the seat's own pose
## comes back.
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:s") var sticker_react_hold: float = 1.6
## The sad sticker leans this much further (on top of `sticker_tilt`) ...
@export_range(-45.0, 45.0, 0.1, "radians_as_degrees") var sticker_sad_tilt: float = 0.28
## ... and is tinted with this (multiplied, so white = no change).
@export var sticker_sad_tint: Color = Color(0.62, 0.62, 0.7, 1.0)
