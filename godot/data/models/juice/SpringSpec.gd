@tool
class_name SpringSpec
extends Resource

## Frame-rate independent follow: each frame the value closes the same fraction of the gap to
## its target (`b + (a - b) * exp(-decay * dt)`). Higher `decay` = snappier, lower = floatier.

## How fast the gap closes, per second. Around 10 feels floaty, 25 snappy.
@export_range(0.0, 60.0, 0.1, "or_greater") var decay: float = 18.0

static func make(p_decay: float) -> SpringSpec:
	var spec := SpringSpec.new()
	spec.decay = p_decay
	return spec

## One frame of the follow for a float.
func step_f(current: float, target: float, dt: float) -> float:
	return target + (current - target) * exp(-decay * dt)

## One frame of the follow for a Vector2.
func step_v2(current: Vector2, target: Vector2, dt: float) -> Vector2:
	return target + (current - target) * exp(-decay * dt)
