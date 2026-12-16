extends Node

var failures: int = 0

func check(condition: bool, message: String) -> void:
	if condition:
		print("[ok] ", message)
	else:
		failures += 1
		print("[FAIL] ", message)

func _ready() -> void:
	_run()

func _run() -> void:
	print("--- Running test_drag_drop_toggle ---")

	# Start from the declared defaults and write nothing, whatever the developer saved.
	SettingsManager.persistence_enabled = false
	SettingsManager.reset_to_defaults()

	# 1. Check default value
	check(SettingsManager.drag_drop_enabled == true, "SettingsManager.drag_drop_enabled defaults to true")

	# 2. Check SettingsModal instantiation and binding
	var modal_scene: PackedScene = preload("res://scenes/overlays/SettingsModal.tscn")
	var modal: SettingsModal = modal_scene.instantiate() as SettingsModal
	add_child(modal)

	check(modal.drag_drop_check != null, "SettingsModal found DragDropCheck button")
	check(modal.drag_drop_check.button_pressed == true, "DragDropCheck starts checked when setting is true")

	# 3. Toggle off
	modal.drag_drop_check.button_pressed = false
	check(SettingsManager.drag_drop_enabled == false, "Toggling DragDropCheck off updates SettingsManager.drag_drop_enabled")

	# 4. Cancel reverts change
	modal._on_cancel_pressed()
	check(SettingsManager.drag_drop_enabled == true, "Cancel reverts SettingsManager.drag_drop_enabled to initial state")

	# 5. Check GameScene drag guards
	var game_scene_res: PackedScene = preload("res://scenes/app/GameScene.tscn")
	var game: Node = game_scene_res.instantiate()
	add_child(game)

	# When drag_drop_enabled is false, stage and placed card dragging must return false
	SettingsManager.drag_drop_enabled = false
	check(game.stage_drag.can_drag_stage() == false, "CardDragController.can_drag_stage() returns false when drag_drop_enabled is false")
	check(game.stage_drag.can_drag_placed() == false, "CardDragController.can_drag_placed() returns false when drag_drop_enabled is false")

	# Restore setting
	SettingsManager.drag_drop_enabled = true
	check(SettingsManager.drag_drop_enabled == true, "Restored SettingsManager.drag_drop_enabled to true")

	modal.queue_free()
	game.queue_free()

	if failures == 0:
		print("--- ALL DRAG DROP TOGGLE TESTS PASSED ---")
		get_tree().quit(0)
	else:
		printerr("--- ", failures, " TESTS FAILED ---")
		get_tree().quit(1)
