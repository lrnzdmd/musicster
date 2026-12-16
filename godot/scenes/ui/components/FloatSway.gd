@tool
class_name FloatSway
extends Node

## A gentle, endless sway for a node: it tilts and drifts around its place, like a sticker on a
## moving surface (docs/REFACTOR_PLAN.md, Phase 7). Drop it under any Control or Node2D, or point
## `target` at one, and tune the three channels in the inspector.
##
## Each channel is `offset + amplitude * sin(time * speed + phase)`. A cosine is a sine with a
## phase of 1.5708 (PI / 2). The rotation is absolute (`offset` is the angle the node rests at);
## the position channels are offsets from where the node was when the sway started.
##
## In the editor it stays off until `preview_enabled` is turned on, so opening a scene never
## moves anything; turning it off (or saving, or closing) puts the node back where it was.

const QUARTER_TURN: float = PI * 0.5

## The node to sway; empty = this node's parent.
@export var target: NodePath

@export_group("Rotation")
## Largest swing from `offset`, in degrees. 0 = no rotation sway.
@export_range(0.0, 45.0, 0.05, "suffix:°") var rotation_amplitude: float = 0.0
## How fast the rotation swings (radians per second; one full swing takes 2 * PI / speed seconds).
@export_range(0.0, 20.0, 0.01) var rotation_speed: float = 1.0
## Where in the swing the rotation starts, in radians.
@export_range(-3.1416, 3.1416, 0.01) var rotation_phase: float = 0.0
## The angle the node rests at, in degrees. Only used when `rotation_amplitude` or this is not 0.
@export_range(-180.0, 180.0, 0.05, "suffix:°") var rotation_offset: float = 0.0

@export_group("Horizontal drift")
## Largest drift left and right, in pixels. 0 = none.
@export_range(0.0, 100.0, 0.05, "suffix:px") var x_amplitude: float = 0.0
@export_range(0.0, 20.0, 0.01) var x_speed: float = 1.0
@export_range(-3.1416, 3.1416, 0.01) var x_phase: float = 0.0

@export_group("Vertical drift")
## Largest drift up and down, in pixels. 0 = none.
@export_range(0.0, 100.0, 0.05, "suffix:px") var y_amplitude: float = 0.0
@export_range(0.0, 20.0, 0.01) var y_speed: float = 1.0
@export_range(-3.1416, 3.1416, 0.01) var y_phase: float = 0.0

@export_group("Editor Preview")
## Makes the sway run in the editor so it can be tuned by eye. Off by default; turn it off before
## saving (saving does it for you).
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		if not is_inside_tree():
			return
		if value:
			_begin()
		else:
			_end()

## Seconds since the sway started.
var time: float = 0.0

var _node: Node = null
## Where the node was when the sway started, which the position channels move away from.
var rest_position: Vector2 = Vector2.ZERO
var _rest_rotation: float = 0.0
var _running: bool = false


func _ready() -> void:
	if not Engine.is_editor_hint():
		_begin()
	elif preview_enabled:
		_begin()


func _exit_tree() -> void:
	_end()


func _notification(what: int) -> void:
	# The editor saves the scene as it is: put the node back for the save, sway again after.
	if what == NOTIFICATION_EDITOR_PRE_SAVE and _running:
		_restore()
	elif what == NOTIFICATION_EDITOR_POST_SAVE and _running:
		apply(time)


func _process(delta: float) -> void:
	if not _running:
		return
	time += delta
	apply(time)


## The node being swayed (the target, or the parent).
func swayed() -> Node:
	if _node != null and is_instance_valid(_node):
		return _node
	return get_node_or_null(target) if not target.is_empty() else get_parent()


## Starts the sway from the node's current place. Safe to call again.
func _begin() -> void:
	if _running:
		return
	_node = swayed()
	if _node == null or not ("rotation_degrees" in _node) or not ("position" in _node):
		return
	rest_position = _node.position
	_rest_rotation = _node.rotation_degrees
	time = 0.0
	_running = true
	apply(0.0)


## Stops the sway and puts the node back where it was.
func _end() -> void:
	if not _running:
		return
	_restore()
	_running = false
	_node = null


func _restore() -> void:
	if _node != null and is_instance_valid(_node):
		_node.position = rest_position
		_node.rotation_degrees = _rest_rotation


## Places the node as the sway has it at second `t`. Public so a test (or a tool) can scrub.
func apply(t: float) -> void:
	if _node == null or not is_instance_valid(_node):
		return
	if rotation_amplitude != 0.0 or rotation_offset != 0.0:
		_node.rotation_degrees = rotation_offset + rotation_amplitude * sin(t * rotation_speed + rotation_phase)
	if x_amplitude != 0.0 or y_amplitude != 0.0:
		var drift := Vector2(
			x_amplitude * sin(t * x_speed + x_phase),
			y_amplitude * sin(t * y_speed + y_phase))
		_node.position = rest_position + drift
