@tool
class_name ShakeSpec
extends Resource

## A shake: the node steps through `offsets` (pixels from rest, in order) and ends at rest.
##
## Writing the offsets out, instead of a random noise, keeps the shake identical every time and
## lets an artist draw its decay by hand.

## Offsets from the rest position, in pixels, visited in order.
@export var offsets: PackedFloat32Array = PackedFloat32Array([-10.0, 9.0, -7.0, 5.0, -2.0, 0.0])
## Multiplies every offset: one knob for a stronger or softer shake.
@export_range(0.0, 4.0, 0.05, "or_greater") var amplitude: float = 1.0
## Time spent reaching each offset, in seconds.
@export_range(0.005, 0.5, 0.005, "or_greater", "suffix:s") var step_time: float = 0.035

static func make(p_offsets: PackedFloat32Array, p_step_time: float, p_amplitude: float = 1.0) -> ShakeSpec:
	var spec := ShakeSpec.new()
	spec.offsets = p_offsets
	spec.step_time = p_step_time
	spec.amplitude = p_amplitude
	return spec
