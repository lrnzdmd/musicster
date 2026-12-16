@tool
class_name ButtonJuice
extends Node

## Drop under any BaseButton: hover and press feedback read from `JuiceProfile.buttons`.
##
## It finds its parent button and connects hover/press itself, so a scene only adds the node
## (or calls `ButtonJuice.attach(button)` for buttons built in code). The scale tweens around
## the button's centre: the node keeps `pivot_offset` centred as the button resizes.
##
## Inert in the editor until its "Editor Preview" is on: nothing is connected and nothing
## animates, so a scene that holds one is never dirtied by opening it.

enum Style {
	## Match HUD and action bars.
	GAME,
	## Main menu: a smaller give, a click on hover.
	LOBBY,
}

## Profile to read from; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile = null
## Which look of `JuiceProfile.buttons` this button wears.
@export var style: Style = Style.GAME
## Plays the chip clack when the mouse enters the button.
@export var hover_sound: bool = false

@export_group("Editor Preview")
## Plays the button's hover, press and punch in the editor with the buttons below, re-applied
## when a number of the juice profile changes. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export_tool_button("Hover in / out", "Play") var _preview_hover_button: Callable = _preview_toggle_hover
@export_tool_button("Press", "Play") var _preview_press_button: Callable = _preview_press
@export_tool_button("Punch", "Play") var _preview_punch_button: Callable = _preview_punch

var _button: BaseButton = null
var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
## Preview only: the pointer is (pretend) over the button.
var _preview_hovered: bool = false

## Adds a ButtonJuice under `button`, or returns the one already there. For buttons built in
## code; a scene can add the node instead. Added as an internal child, so it never shifts the
## button's own child indices.
static func attach(button: BaseButton, profile: JuiceProfile = null, p_style: Style = Style.GAME, p_hover_sound: bool = false) -> ButtonJuice:
	if button == null:
		return null
	for child: Node in button.get_children(true):
		if child is ButtonJuice:
			return child as ButtonJuice
	var node := ButtonJuice.new()
	node.name = &"ButtonJuice"
	node.juice = profile
	node.style = p_style
	node.hover_sound = p_hover_sound
	button.add_child(node, false, Node.INTERNAL_MODE_BACK)
	return node

func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_button = get_parent() as BaseButton
	if _button == null:
		push_warning("ButtonJuice needs a BaseButton parent, got %s" % get_parent())
		return
	_button.resized.connect(_center_pivot)
	_center_pivot()
	_button.mouse_entered.connect(_on_hovered)
	_button.mouse_exited.connect(_on_unhovered)
	_button.button_down.connect(_on_down)
	_button.button_up.connect(_on_up)
	_preview.sync(preview_enabled)


## The button's scale is saved with the scene: a preview puts it back to rest for the save.
func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE and preview_enabled and _button != null:
		Juice.stop(_button, &"scale")
		_button.scale = Vector2.ONE
		_preview_hovered = false

## Grow to the hover size and back to rest: the "it worked" punch a menu entry plays when it
## opens its modal.
func punch() -> void:
	if _button == null:
		return
	_center_pivot()
	var spec: HoverSpec = _buttons().lobby_punch
	var tween: Tween = Juice.begin(_button, &"scale")
	spec.enter.tween_property(tween, _button, ^"scale", Vector2.ONE * spec.scale)
	spec.exit.tween_property(tween, _button, ^"scale", Vector2.ONE)

func _buttons() -> ButtonsJuice:
	return JuiceProfile.resolve(juice).buttons

func _hover_spec() -> HoverSpec:
	return _buttons().lobby_hover if style == Style.LOBBY else _buttons().hover

func _press_spec() -> HoverSpec:
	return _buttons().lobby_press if style == Style.LOBBY else _buttons().press

func _center_pivot() -> void:
	_button.pivot_offset = _button.size * 0.5

func _on_hovered() -> void:
	if _button.disabled:
		return
	if hover_sound:
		var sound: Node = get_node_or_null(^"/root/SoundManager")
		if sound != null:
			sound.call(&"play_chip_clack")
	_center_pivot()
	Juice.hover_in(_button, _hover_spec())

func _on_unhovered() -> void:
	_center_pivot()
	Juice.hover_out(_button, _hover_spec())

func _on_down() -> void:
	if _button.disabled:
		return
	_center_pivot()
	Juice.hover_in(_button, _press_spec())

func _on_up() -> void:
	_release(_button.is_hovered() and not _button.disabled)

## Back from the press: to the hover size while the pointer is still over the button.
func _release(hovered: bool) -> void:
	_center_pivot()
	var target: Vector2 = Vector2.ONE * _hover_spec().scale if hovered else Vector2.ONE
	Juice.tween_to(_button, ^"scale", target, _press_spec().exit, &"scale")


# --- Editor preview ---

func _preview_values() -> Array:
	return [style]


func _apply_preview() -> void:
	if _button == null:
		return
	_center_pivot()
	Juice.stop(_button, &"scale")
	_button.scale = Vector2.ONE * _hover_spec().scale if _preview_hovered else Vector2.ONE


func _preview_toggle_hover() -> void:
	if not _preview.allows_action() or _button == null:
		return
	_preview_hovered = not _preview_hovered
	if _preview_hovered:
		_on_hovered()
	else:
		_on_unhovered()


## Down, then up once the press has landed. `_on_up` reads the real pointer, so the preview
## releases to its own pretend hover.
func _preview_press() -> void:
	if not _preview.allows_action() or _button == null:
		return
	_on_down()
	var wait: float = _press_spec().enter.duration + _press_spec().enter.delay
	get_tree().create_timer(wait).timeout.connect(func() -> void:
		if is_instance_valid(_button):
			_release(_preview_hovered)
	)


func _preview_punch() -> void:
	if not _preview.allows_action():
		return
	punch()
