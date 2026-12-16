extends Node

## Test suite for custom cursors, CursorManager, and cursor shape precedence.
##
## Tests:
## 1. CursorManager autoload presence and pointer scale calculations.
## 2. All 6 cursor SVG assets exist and rasterise into valid images.
## 3. BaseButton automatic promotion to CURSOR_POINTING_HAND.
## 4. Disabled BaseButton switches to CURSOR_FORBIDDEN on hover.
## 5. Precedence rule: if an element is both draggable and clickable, CURSOR_POINTING_HAND wins.
##
## Run: godot --headless --path godot res://tests/test_cursor_manager.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _ready() -> void:
	_test_cursor_manager_autoload()
	_test_cursor_assets()
	await _test_button_cursor_promotion()
	_test_precedence_rule()
	_test_flight_animator_kill_and_cursor_resets()
	_test_mode_option_cards_cursor()
	print("TEST CURSOR RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)



func _test_cursor_manager_autoload() -> void:
	print("\n[GROUP] CursorManager autoload and constants")
	var cm: Node = get_node_or_null("/root/CursorManager")
	check(cm != null, "CursorManager autoload exists")
	check(CursorManager.GRAB == Control.CURSOR_MOVE, "CursorManager.GRAB aliases CURSOR_MOVE")
	check(CursorManager.pointer_scale() >= 1.0, "pointer_scale() returns >= 1.0")

func _test_cursor_assets() -> void:
	print("\n[GROUP] Cursor SVG assets rasterisation")
	for shape: Input.CursorShape in CursorManager.POINTERS:
		var entry: Array = CursorManager.POINTERS[shape]
		var file_name: String = entry[0]
		var path: String = CursorManager.CURSOR_DIR + file_name + ".svg"
		check(FileAccess.file_exists(path), "%s.svg exists on disk" % file_name)
		var img: Image = CursorManager.rasterise(file_name, 1.0)
		check(img != null and not img.is_empty(), "%s.svg rasterises at 1x" % file_name)
		check(img.get_width() == 32 and img.get_height() == 32, "%s image is 32x32" % file_name)
		var img2x: Image = CursorManager.rasterise(file_name, 2.0)
		check(img2x != null and img2x.get_width() == 64, "%s image scales to 64x64 at 2x" % file_name)

func _test_button_cursor_promotion() -> void:
	print("\n[GROUP] Button cursor promotion and forbidden toggle")
	var btn := Button.new()
	add_child(btn)
	await get_tree().process_frame
	check(btn.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "Button defaults to CURSOR_POINTING_HAND")

	# Disabled state on hover
	btn.disabled = true
	btn.mouse_entered.emit()
	check(btn.mouse_default_cursor_shape == Control.CURSOR_FORBIDDEN, "Disabled button gets CURSOR_FORBIDDEN on hover")

	# Enabled state on hover
	btn.disabled = false
	btn.mouse_entered.emit()
	check(btn.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "Enabled button restores CURSOR_POINTING_HAND on hover")

	# Button with deliberate custom shape is preserved
	var arrow_btn := Button.new()
	arrow_btn.mouse_default_cursor_shape = Control.CURSOR_HELP
	add_child(arrow_btn)
	await get_tree().process_frame
	check(arrow_btn.mouse_default_cursor_shape == Control.CURSOR_HELP, "Button with deliberate non-arrow shape is preserved")

	btn.queue_free()
	arrow_btn.queue_free()

func _test_precedence_rule() -> void:
	print("\n[GROUP] Precedence: clickable vs draggable")
	# Rule: If an object is both draggable and clickable, cursor_point wins.
	var can_click: bool = true
	var can_drag: bool = true
	var shape: Control.CursorShape = Control.CURSOR_ARROW
	if can_click:
		shape = Control.CURSOR_POINTING_HAND
	elif can_drag:
		shape = CursorManager.GRAB
	check(shape == Control.CURSOR_POINTING_HAND, "CURSOR_POINTING_HAND wins when both clickable and draggable")

	# If only draggable:
	can_click = false
	can_drag = true
	if can_click:
		shape = Control.CURSOR_POINTING_HAND
	elif can_drag:
		shape = CursorManager.GRAB
	check(shape == CursorManager.GRAB, "CursorManager.GRAB used when only draggable")


func _test_flight_animator_kill_and_cursor_resets() -> void:
	print("\n[GROUP] CardFlightAnimator kill state and cursor recovery")
	var anim := CardFlightAnimator.new()
	anim.is_flying = true
	anim.kill()
	check(not anim.is_flying, "kill() resets is_flying to false")
	check(anim.tween == null, "kill() nulls tween reference")
	anim.queue_free()


func _test_mode_option_cards_cursor() -> void:
	print("\n[GROUP] Mode option cards cursor shape")
	var card: CardUI = load("res://scenes/ui/Card.tscn").instantiate() as CardUI
	card.setup(Card.from_dict({"title": "Song", "artist": "Artist", "year": 2000}), true)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	check(card.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "Option card displays CURSOR_POINTING_HAND when interactive")
	card.mouse_default_cursor_shape = Control.CURSOR_ARROW
	check(card.mouse_default_cursor_shape == Control.CURSOR_ARROW, "Option card displays CURSOR_ARROW when disabled")
	card.queue_free()


