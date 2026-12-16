@tool
class_name TweenSpec
extends Resource

## The building block of every juice effect: how long one tween step lasts and how it eases.
##
## Every other spec (`PunchSpec`, `PopSpec`, `FlashSpec`, …) holds one or more of these, so an
## artist tunes timing the same way everywhere. `Juice` applies it to a `PropertyTweener`.

## Length of the step, in seconds.
@export_range(0.0, 3.0, 0.01, "or_greater", "suffix:s") var duration: float = 0.3
## Curve shape. BACK overshoots once, ELASTIC wobbles, QUAD/CUBIC are plain, SINE is soft.
@export var transition: Tween.TransitionType = Tween.TRANS_BACK
## Which end of the curve the shape applies to. EASE_OUT is the usual "snap then settle".
@export var easing: Tween.EaseType = Tween.EASE_OUT
## Wait before the step starts, in seconds.
@export_range(0.0, 3.0, 0.01, "or_greater", "suffix:s") var delay: float = 0.0

## Builds a spec in one line, for script defaults.
static func make(p_duration: float, p_transition: Tween.TransitionType = Tween.TRANS_BACK, p_easing: Tween.EaseType = Tween.EASE_OUT, p_delay: float = 0.0) -> TweenSpec:
	var spec := TweenSpec.new()
	spec.duration = p_duration
	spec.transition = p_transition
	spec.easing = p_easing
	spec.delay = p_delay
	return spec

## Applies transition, easing and delay to a tweener built with this spec's `duration`.
func apply(tweener: PropertyTweener) -> PropertyTweener:
	tweener.set_trans(transition).set_ease(easing)
	if delay > 0.0:
		tweener.set_delay(delay)
	return tweener

## Adds `property` → `final_value` to `tween` with this spec.
func tween_property(tween: Tween, target: Object, property: NodePath, final_value: Variant) -> PropertyTweener:
	return apply(tween.tween_property(target, property, final_value, duration))
