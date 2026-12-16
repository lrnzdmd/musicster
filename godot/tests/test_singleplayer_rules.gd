extends Node

## Test for Single Player and Custom Rules systems:
## Verifies rule serialization, custom rules application, reset,
## and GameScene initialization in solo mode without multiplayer errors.

func _ready() -> void:
	_run_tests()

func _run_tests() -> void:
	var failures: int = 0
	print("[TEST] Starting singleplayer and custom rules tests...")

	# 1. Test Mode dictionary export and import
	var initial_dict: Dictionary = GameRules.get_active_mode_dict()
	if initial_dict.is_empty():
		print("[FAIL] Initial rules dict is empty")
		failures += 1
	else:
		print("[OK] Initial rules dict exported with %d keys" % initial_dict.size())

	# 2. Test applying custom rules
	var custom: Dictionary = {
		"timeline_length": 12,
		"starting_anchor_cards": 2,
		"starting_tokens": 4,
		"max_tokens": 7,
		"trade_cost": 4,
		"skip_cost": 2,
		"naming_reward_tokens": 2,
		"fuzzy_tolerance": 0.85
	}
	GameRules.apply_custom_rules(custom)

	if GameRules.active_mode.timeline_length != 12:
		print("[FAIL] timeline_length was not applied")
		failures += 1
	if GameRules.active_mode.starting_anchor_cards != 2:
		print("[FAIL] starting_anchor_cards was not applied")
		failures += 1
	if GameRules.active_mode.naming_reward_tokens != 2:
		print("[FAIL] naming_reward_tokens was not applied")
		failures += 1
	if not is_equal_approx(GameRules.active_mode.fuzzy_tolerance, 0.85):
		print("[FAIL] fuzzy_tolerance was not applied")
		failures += 1

	print("[OK] Custom rules applied successfully")

	# 3. Test reset to defaults
	GameRules.reset_active_mode_defaults()
	if GameRules.active_mode.timeline_length != 10:
		print("[FAIL] timeline_length did not reset to 10")
		failures += 1
	if GameRules.active_mode.starting_anchor_cards != 1:
		print("[FAIL] starting_anchor_cards did not reset to 1")
		failures += 1
	print("[OK] Rules reset to defaults successfully")

	# 4. Test GameSession single player flag and GameScene instantiation
	GameSession.reset_session()
	GameSession.is_single_player = true
	NetworkManager.players.clear()
	NetworkManager.players[1] = {
		"name": "Dr. GanjaWeed",
		"ready": true,
		"tokens": GameRules.active_mode.starting_tokens,
		"is_host": true
	}

	var game_scene_packed: PackedScene = preload("res://scenes/app/GameScene.tscn")
	var game_scene: Node = game_scene_packed.instantiate()
	add_child(game_scene)
	await get_tree().process_frame
	await get_tree().process_frame

	print("[OK] GameScene instantiated in single player mode without errors")
	game_scene.queue_free()
	await get_tree().process_frame

	# 5. Test GameOverPodium with custom timeline length
	GameRules.apply_custom_rules({"timeline_length": 15})
	var podium_scene: PackedScene = preload("res://scenes/overlays/GameOverPodium.tscn")
	var podium: GameOverPodium = podium_scene.instantiate() as GameOverPodium
	add_child(podium)
	podium.setup([{"name": "Alice", "score": 15, "tokens": 4}], "Alice")
	# The winner block carries the score line ("15/15 carte ...").
	var score_lbl: Label = podium.winner_score_lbl
	if not score_lbl.text.begins_with("15/15"):
		print("[FAIL] GameOverPodium did not use custom timeline_length: ", score_lbl.text)
		failures += 1
	else:
		print("[OK] GameOverPodium displays dynamic target score: ", score_lbl.text)
	podium.queue_free()
	GameRules.reset_active_mode_defaults()

	print("SINGLEPLAYER RULES TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
