@tool
class_name PopSpec
extends Resource

## A pop-in: the node appears at `from_scale` and grows to its rest size.
##
## With `overshoot` above 1 it grows past rest first (`tween`) and then settles (`settle`);
## with `overshoot` at 1 it goes straight to rest with `tween` and `settle` is unused.

## Size the node starts from, relative to its rest scale.
@export var from_scale: Vector2 = Vector2(0.05, 0.05)
## Peak size before settling, relative to rest. 1 = no separate peak.
@export_range(1.0, 3.0, 0.01, "or_greater") var overshoot: float = 1.0
## The grow step (to the peak, or straight to rest).
@export var tween: TweenSpec = TweenSpec.make(0.45, Tween.TRANS_ELASTIC)
## Peak → rest, used only when `overshoot` is above 1.
@export var settle: TweenSpec = TweenSpec.make(0.14)

static func make(p_from: Vector2, p_tween: TweenSpec, p_overshoot: float = 1.0, p_settle: TweenSpec = null) -> PopSpec:
	var spec := PopSpec.new()
	spec.from_scale = p_from
	spec.tween = p_tween
	spec.overshoot = p_overshoot
	if p_settle != null:
		spec.settle = p_settle
	return spec
