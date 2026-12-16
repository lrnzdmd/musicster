class_name Juice
extends RefCounted

## Static juice helpers: one place that turns a spec (`PunchSpec`, `PopSpec`, …) into a tween.
##
## Not an autoload, so it works in `@tool` previews too. Every helper:
##  - returns the `Tween` it built (await it, chain it, or keep it to check `is_running()`);
##  - binds the tween to the animated node, so freeing the node stops it;
##  - kills the previous tween of the same *channel* on that node first. Two effects on the
##    same property never fight (the bug behind the old DeckView zoom flicker); effects on
##    different channels (a punch on `scale` and a flash on `modulate`) run together.
##
## A channel defaults to the property the helper animates; pass another one when a node runs
## two independent tweens on the same property.
##
## The numbers live in `JuiceProfile` (`data/juice/default.tres`); callers pass the spec, never
## a literal duration.

# Running tweens by "<instance id>:<channel>". Static, not node metadata, because metadata is
# saved with the scene and these helpers also run inside the editor.
static var _running: Dictionary = {}

## Tweens `property` from `from` to `to` with `spec`, killing the previous tween on `channel`.
static func tween_from(node: Node, property: NodePath, from: Variant, to: Variant, spec: TweenSpec, channel: StringName = &"") -> Tween:
	var tween: Tween = begin(node, channel if channel != &"" else StringName(property))
	node.set_indexed(property, from)
	spec.tween_property(tween, node, property, to)
	return tween

## Tweens `property` from its current value to `to`.
static func tween_to(node: Node, property: NodePath, to: Variant, spec: TweenSpec, channel: StringName = &"") -> Tween:
	var tween: Tween = begin(node, channel if channel != &"" else StringName(property))
	spec.tween_property(tween, node, property, to)
	return tween

## Scale jumps to `rest * spec.scale` and eases back to `rest`.
static func punch(node: CanvasItem, spec: PunchSpec, rest: Vector2 = Vector2.ONE, channel: StringName = &"scale") -> Tween:
	return tween_from(node, ^"scale", rest * spec.scale, rest, spec.tween, channel)

## Scale grows from `spec.from_scale` (relative to rest) to `rest`, through the overshoot peak
## when the spec has one.
static func pop(node: CanvasItem, spec: PopSpec, rest: Vector2 = Vector2.ONE, channel: StringName = &"scale") -> Tween:
	var tween: Tween = begin(node, channel)
	node.set(&"scale", rest * spec.from_scale)
	if spec.overshoot > 1.0:
		spec.tween.tween_property(tween, node, ^"scale", rest * spec.overshoot)
		spec.settle.tween_property(tween, node, ^"scale", rest)
	else:
		spec.tween.tween_property(tween, node, ^"scale", rest)
	return tween

## `modulate` jumps to `spec.color` and fades back to `rest`.
static func flash(node: CanvasItem, spec: FlashSpec, rest: Color = Color.WHITE, channel: StringName = &"modulate") -> Tween:
	return tween_from(node, ^"modulate", spec.color, rest, spec.tween, channel)

## Steps `property` (a float, e.g. `position:x`) through `rest + offset * amplitude` for every
## offset of the spec, ending exactly on `rest`.
static func shake(node: Node, spec: ShakeSpec, rest: float, property: NodePath = ^"position:x", channel: StringName = &"") -> Tween:
	var tween: Tween = begin(node, channel if channel != &"" else StringName(property))
	for offset: float in spec.offsets:
		tween.tween_property(node, property, rest + offset * spec.amplitude, spec.step_time)
	tween.tween_property(node, property, rest, spec.step_time)
	return tween

## Scale grows to `rest * spec.scale` with the enter curve.
static func hover_in(node: CanvasItem, spec: HoverSpec, rest: Vector2 = Vector2.ONE, channel: StringName = &"scale") -> Tween:
	return tween_to(node, ^"scale", rest * spec.scale, spec.enter, channel)

## Scale returns to `rest` with the exit curve.
static func hover_out(node: CanvasItem, spec: HoverSpec, rest: Vector2 = Vector2.ONE, channel: StringName = &"scale") -> Tween:
	return tween_to(node, ^"scale", rest, spec.exit, channel)

## Looping breath on scale and/or `modulate:a`. Kill it with `stop(node, channel)`.
static func pulse(node: CanvasItem, spec: PulseSpec, rest: Vector2 = Vector2.ONE, channel: StringName = &"pulse") -> Tween:
	var tween: Tween = begin(node, channel).set_loops()
	tween.set_trans(spec.transition).set_ease(spec.easing)
	var scales: bool = not is_equal_approx(spec.scale, 1.0)
	var fades: bool = spec.alpha < 1.0
	if scales:
		tween.tween_property(node, ^"scale", rest * spec.scale, spec.half_period)
	if fades:
		(tween.parallel() if scales else tween).tween_property(node, ^"modulate:a", spec.alpha, spec.half_period)
	if scales:
		tween.tween_property(node, ^"scale", rest, spec.half_period)
	if fades:
		(tween.parallel() if scales else tween).tween_property(node, ^"modulate:a", 1.0, spec.half_period)
	if not scales and not fades:
		tween.tween_interval(spec.half_period * 2.0)  # a loop with no step would spin forever
	return tween

## Kills the previous tween on `channel` and returns a fresh one bound to `node`, registered on
## that channel. Use it to build a bespoke tween that still never fights another helper.
static func begin(node: Node, channel: StringName) -> Tween:
	stop(node, channel)
	var tween: Tween = node.create_tween()
	_running[_key(node, channel)] = tween
	if _running.size() > 512:
		_prune()
	return tween

## Kills the tween running on `channel`, if any. Safe to call when nothing runs.
static func stop(node: Node, channel: StringName) -> void:
	var key: String = _key(node, channel)
	var tween: Tween = _running.get(key) as Tween
	if tween != null and tween.is_valid():
		tween.kill()
	_running.erase(key)

## The tween running on `channel`, or null.
static func running(node: Node, channel: StringName) -> Tween:
	var tween: Tween = _running.get(_key(node, channel)) as Tween
	return tween if tween != null and tween.is_valid() and tween.is_running() else null

static func _key(node: Node, channel: StringName) -> String:
	return "%d:%s" % [node.get_instance_id(), channel]

# Finished or freed tweens leave their entry behind; drop them in bulk once in a while.
static func _prune() -> void:
	for key: String in _running.keys():
		var tween: Tween = _running[key] as Tween
		if tween == null or not tween.is_valid() or not tween.is_running():
			_running.erase(key)
