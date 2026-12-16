@tool
class_name HoverSpec
extends Resource

## Hover feedback: grow to `scale` on enter, back to rest on exit.
##
## `lift` and `shadow_offset` are for components that also raise the node or push its shadow;
## a component that has neither ignores them.

## Size on hover, relative to rest.
@export_range(0.5, 2.0, 0.005, "or_greater") var scale: float = 1.05
## Pixels the node rises on hover (negative y). 0 = no lift.
@export var lift: float = 0.0
## Drop-shadow offset on hover, for components that draw one.
@export var shadow_offset: Vector2 = Vector2.ZERO
## Rest → hover.
@export var enter: TweenSpec = TweenSpec.make(0.18)
## Hover → rest.
@export var exit: TweenSpec = TweenSpec.make(0.14)

static func make(p_scale: float, p_enter: TweenSpec, p_exit: TweenSpec) -> HoverSpec:
	var spec := HoverSpec.new()
	spec.scale = p_scale
	spec.enter = p_enter
	spec.exit = p_exit
	return spec
