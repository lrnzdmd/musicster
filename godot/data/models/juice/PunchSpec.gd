@tool
class_name PunchSpec
extends Resource

## A punch: the node jumps to `scale` times its rest size and eases back to rest.
##
## Above 1 it is a hit (a tick, a gained token), below 1 a dip (a pause). The curve of the way
## back decides the feel: BACK for a snap, ELASTIC for a wobble.

## Size the node jumps to, relative to its rest scale.
@export_range(0.0, 3.0, 0.01, "or_greater") var scale: float = 1.2
## The way back to rest.
@export var tween: TweenSpec = TweenSpec.make(0.3)

static func make(p_scale: float, p_tween: TweenSpec) -> PunchSpec:
	var spec := PunchSpec.new()
	spec.scale = p_scale
	spec.tween = p_tween
	return spec
