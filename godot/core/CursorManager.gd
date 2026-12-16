extends Node

## The game's mouse pointers: six SVGs in `assets/cursors/`, rasterised at the size the screen
## needs and installed over the system shapes.
##
## | Pointer          | Shape                    | Shown on                                   |
## | ---------------- | ------------------------ | ------------------------------------------ |
## | arrow            | `CURSOR_ARROW`           | everything that is not interactive         |
## | point (index)    | `CURSOR_POINTING_HAND`   | things you press: buttons, slots, tiles    |
## | grab (open hand) | `GRAB` (= `CURSOR_MOVE`) | things you can pick up and drag            |
## | grabbing         | `CURSOR_DRAG`            | while a drag is in progress                |
## | forbidden        | `CURSOR_FORBIDDEN`       | a disabled button                          |
## | text (I-beam)    | `CURSOR_IBEAM`           | text fields (Godot sets it on its own)     |
##
## Godot has no "open hand" shape, so `GRAB` borrows `CURSOR_MOVE`, which nothing else in the
## game uses. A draggable Control sets `mouse_default_cursor_shape = CursorManager.GRAB`.
##
## Every button gets the index finger without asking: a button entering the tree with the
## default arrow is switched to `CURSOR_POINTING_HAND`, and on hover it shows `CURSOR_FORBIDDEN`
## while disabled. A button a script deliberately set to the arrow is left alone.
##
## The SVGs are imported with "Keep File" so the export ships them as they are: they are
## rasterised here, at runtime, because the pointer does not follow the canvas stretch and a
## 32 px cursor would look tiny on a 4K screen.

## The open hand. See the table above for why it is `CURSOR_MOVE`.
const GRAB: Control.CursorShape = Control.CURSOR_MOVE

const CURSOR_DIR: String = "res://assets/cursors/"
## Side of the SVG canvas: every pointer is drawn on the same 32x32 grid.
const DESIGN_SIZE: float = 32.0
## Screen height at which a pointer is drawn at its design size.
const DESIGN_SCREEN_HEIGHT: float = 1080.0
## The scale grows in these steps, so a resize does not re-rasterise for every pixel.
const SCALE_STEP: float = 0.5
## 4x = 128 px: larger pointers are clipped by some systems.
const MAX_SCALE: float = 4.0

## Shape -> [file name, hotspot on the 32x32 design grid]. The hotspot is the pixel that clicks.
const POINTERS: Dictionary = {
	Input.CURSOR_ARROW: ["cursor_arrow", Vector2(8, 4)],
	Input.CURSOR_POINTING_HAND: ["cursor_point", Vector2(10, 3)],
	Input.CURSOR_MOVE: ["cursor_grab", Vector2(16, 16)],
	Input.CURSOR_DRAG: ["cursor_grabbing", Vector2(16, 16)],
	Input.CURSOR_FORBIDDEN: ["cursor_forbidden", Vector2(16, 16)],
	Input.CURSOR_IBEAM: ["cursor_text", Vector2(16, 16)],
}

## Scale the pointers are currently installed at; 0 = not installed yet.
var _installed_scale: float = 0.0


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	# A headless run (tests, exports) has no pointer to draw.
	if DisplayServer.get_name() == "headless":
		return
	get_tree().root.size_changed.connect(_install)
	_install()


## Scale for the screen the window is on: 1x at 1080p, 2x at 2160p.
func pointer_scale() -> float:
	var screen_height: float = float(DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()).y)
	var raw: float = maxf(1.0, screen_height / DESIGN_SCREEN_HEIGHT)
	return clampf(snappedf(raw, SCALE_STEP), 1.0, MAX_SCALE)


## Rasterises a pointer at `scale`. Returns null when the SVG is missing or does not parse.
static func rasterise(file_name: String, scale: float) -> Image:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(CURSOR_DIR + file_name + ".svg")
	if bytes.is_empty():
		return null
	var image := Image.new()
	if image.load_svg_from_buffer(bytes, scale) != OK:
		return null
	return image


func _install() -> void:
	var scale: float = pointer_scale()
	if is_equal_approx(scale, _installed_scale):
		return
	_installed_scale = scale
	for shape: Input.CursorShape in POINTERS:
		var entry: Array = POINTERS[shape]
		var image: Image = rasterise(entry[0], scale)
		if image == null:
			push_warning("CursorManager: cannot load %s%s.svg" % [CURSOR_DIR, entry[0]])
			continue
		var hotspot: Vector2 = (entry[1] as Vector2) * scale
		Input.set_custom_mouse_cursor(image, shape, hotspot)


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button == null or button.mouse_default_cursor_shape != Control.CURSOR_ARROW:
		return
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_entered.connect(_on_button_hovered.bind(button))


## A disabled button shows the forbidden sign, an enabled one the index finger. Decided on hover
## because a button has no signal for "disabled changed". A shape a script set on purpose (the
## arrow, say) is not one of the two, so it is left as it is.
func _on_button_hovered(button: BaseButton) -> void:
	var shape: Control.CursorShape = button.mouse_default_cursor_shape
	if shape != Control.CURSOR_POINTING_HAND and shape != Control.CURSOR_FORBIDDEN:
		return
	button.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if button.disabled else Control.CURSOR_POINTING_HAND
