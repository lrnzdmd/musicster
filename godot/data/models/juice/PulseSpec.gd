@tool
class_name PulseSpec
extends Resource

## A looping breath: the node swells to `scale` and dims to `alpha`, then comes back, forever.
##
## Leave `scale` at 1 for an alpha-only breath, `alpha` at 1 for a scale-only one.

## Size at the top of the breath, relative to rest.
@export_range(0.5, 2.0, 0.005, "or_greater") var scale: float = 1.06
## `modulate.a` at the top of the breath.
@export_range(0.0, 1.0, 0.01) var alpha: float = 1.0
## Time for one half of the breath (rest → peak), in seconds.
@export_range(0.05, 5.0, 0.01, "or_greater", "suffix:s") var half_period: float = 0.45
## Curve of each half.
@export var transition: Tween.TransitionType = Tween.TRANS_SINE
## Easing of each half (in, out or both).
@export var easing: Tween.EaseType = Tween.EASE_IN_OUT

static func make(p_scale: float, p_alpha: float, p_half_period: float) -> PulseSpec:
	var spec := PulseSpec.new()
	spec.scale = p_scale
	spec.alpha = p_alpha
	spec.half_period = p_half_period
	return spec
