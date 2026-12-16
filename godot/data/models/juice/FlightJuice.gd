@tool
class_name FlightJuice
extends Resource

## Juice of the stage card in the classic match: drag follow springs and card flights.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

@export_group("Drag")
## How the dragged card chases the mouse.
@export var drag_follow: SpringSpec = SpringSpec.make(26.0)
## How the dragged card's tilt chases its target tilt.
@export var drag_tilt: SpringSpec = SpringSpec.make(18.0)
## Over a slot, how far the card leans from the mouse towards the slot (0 = none, 1 = snaps).
@export_range(0.0, 1.0, 0.01) var drag_slot_pull: float = 0.38
## Tilt in degrees per pixel/second of horizontal mouse speed.
@export_range(0.0, 0.1, 0.001, "or_greater") var drag_tilt_per_speed: float = 0.012
## Largest tilt while dragging, in degrees.
@export_range(0.0, 45.0, 0.5, "or_greater", "suffix:°") var drag_tilt_max: float = 11.0
## Tilt multiplier while hovering a slot: the card steadies over a target.
@export_range(0.0, 1.0, 0.01) var drag_tilt_over_slot: float = 0.35
## Squash the card takes the instant it is picked up.
@export var drag_lift_squash: Vector2 = Vector2(1.10, 0.92)
## Pick up → squash.
@export var drag_lift_squash_tween: TweenSpec = TweenSpec.make(0.06, Tween.TRANS_QUAD, Tween.EASE_OUT)
## Size the card is held at while dragged.
@export var drag_lift_scale: Vector2 = Vector2(1.06, 1.06)
## Squash → held size.
@export var drag_lift_scale_tween: TweenSpec = TweenSpec.make(0.12, Tween.TRANS_BACK, Tween.EASE_OUT)

@export_group("Cancelled drop")
## Offsets (pixels) of the "no" shake when the card is dropped below the stage but not on a
## slot. Played in order before the card flies home; the flight starts from the last offset.
@export var cancel_shake_offsets: PackedFloat32Array = PackedFloat32Array([-10.0, 10.0])
## Time per shake offset, in seconds.
@export_range(0.005, 0.5, 0.005, "or_greater", "suffix:s") var cancel_shake_step: float = 0.035
## Flight back to the stage: position.
@export var cancel_return: TweenSpec = TweenSpec.make(0.24, Tween.TRANS_BACK, Tween.EASE_OUT)
## Flight back to the stage: scale back to 1.
@export var cancel_return_scale: TweenSpec = TweenSpec.make(0.22, Tween.TRANS_BACK, Tween.EASE_OUT)
## Flight back to the stage: tilt back to 0.
@export var cancel_return_rotation: TweenSpec = TweenSpec.make(0.20, Tween.TRANS_QUAD, Tween.EASE_OUT)

@export_group("Placement flight")
## Stage → slot after choosing a slot with a click (position and scale).
@export var place: TweenSpec = TweenSpec.make(0.45, Tween.TRANS_QUAD, Tween.EASE_IN_OUT)
## Stage → slot tilt after a click.
@export var place_rotation: TweenSpec = TweenSpec.make(0.45, Tween.TRANS_QUAD, Tween.EASE_OUT)
## Release point → slot after a drag and drop (position and scale): short, it is already close.
@export var place_from_drag: TweenSpec = TweenSpec.make(0.16, Tween.TRANS_BACK, Tween.EASE_OUT)
## Release point → slot tilt after a drag and drop.
@export var place_from_drag_rotation: TweenSpec = TweenSpec.make(0.16, Tween.TRANS_QUAD, Tween.EASE_OUT)
## Slot → stage when a placement is taken back (position and scale).
@export var recall: TweenSpec = TweenSpec.make(0.28, Tween.TRANS_QUAD, Tween.EASE_IN_OUT)
## Slot → stage tilt back to 0.
@export var recall_rotation: TweenSpec = TweenSpec.make(0.28, Tween.TRANS_QUAD, Tween.EASE_OUT)

@export_group("Wrong verdict")
## Tint the burned card takes before it shakes and fades.
@export var burn_tint: Color = Color(1.0, 0.4, 0.4, 1.0)
## Offsets (pixels) of the burn shake; the card returns to its spot after the last one.
@export var burn_shake_offsets: PackedFloat32Array = PackedFloat32Array([-12.0, 12.0])
## Time per burn shake step, in seconds.
@export_range(0.005, 0.5, 0.005, "or_greater", "suffix:s") var burn_shake_step: float = 0.05
## Fade-out of the burned card.
@export var burn_fade: TweenSpec = TweenSpec.make(0.3, Tween.TRANS_LINEAR, Tween.EASE_IN_OUT)

@export_group("Verdict beat")
## Time the verdict stays on the revealed card before it flies to the timeline or burns, in seconds.
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:s") var verdict_hold: float = 1.2
## Wait after the fly or burn before CONTINUA is offered, so the animation lands first, in seconds.
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:s") var verdict_settle: float = 0.45
## Time a bot's card stays on its timeline before the bot reveals it, so humans see the move.
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:s") var bot_reveal_wait: float = 1.5
