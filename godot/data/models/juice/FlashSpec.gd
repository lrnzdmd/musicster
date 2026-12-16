@tool
class_name FlashSpec
extends Resource

## A flash: the node's `modulate` jumps to `color` and fades back to its rest colour.
##
## Values above 1 over-brighten (a gain), a red tint reads as a loss.

## Colour the node flashes to. Components above 1 are allowed and glow.
@export var color: Color = Color(1.8, 1.8, 1.8, 1.0)
## The fade back to rest.
@export var tween: TweenSpec = TweenSpec.make(0.3, Tween.TRANS_QUAD)

static func make(p_color: Color, p_tween: TweenSpec) -> FlashSpec:
	var spec := FlashSpec.new()
	spec.color = p_color
	spec.tween = p_tween
	return spec
