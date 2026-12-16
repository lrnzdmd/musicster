extends Node

## Test suite verifying Bot AI difficulty profiles, bag distributions,
## proximity heuristics, and GameScene bot match initialization.

func _ready() -> void:
	_run_tests()

func _run_tests() -> void:
	var failures: int = 0
	print("[TEST] Starting bot AI simulation tests...")

	# 1. Test profile factory
	for lvl in [BotDifficultyProfile.DifficultyLevel.FACILE, BotDifficultyProfile.DifficultyLevel.MEDIO, BotDifficultyProfile.DifficultyLevel.DIFFICILE, BotDifficultyProfile.DifficultyLevel.ESPERTO]:
		var prof: BotDifficultyProfile = BotDifficultyProfile.create_profile(lvl)
		if prof == null:
			print("[FAIL] Failed to create profile for level ", lvl)
			failures += 1
		else:
			print("[OK] Profile created for %s: accuracy=%.0f%%, max_error=%d" % [prof.display_name, prof.placement_accuracy * 100.0, prof.max_slot_error])
			if prof.think_time_min < 5.0 or prof.think_time_max < prof.think_time_min:
				print("[FAIL] Bot reaction leaves too little time for humans")
				failures += 1

	# 2. Test statistical bag convergence over 100 iterations
	var bot_facile: BotPlayer = BotPlayer.new()
	bot_facile.setup(2, "TestFacile", BotDifficultyProfile.DifficultyLevel.FACILE)

	var bot_esperto: BotPlayer = BotPlayer.new()
	bot_esperto.setup(3, "TestEsperto", BotDifficultyProfile.DifficultyLevel.ESPERTO)

	var facile_trues: int = 0
	var esperto_trues: int = 0
	for i in range(100):
		if bot_facile.pull_placement_decision():
			facile_trues += 1
		if bot_esperto.pull_placement_decision():
			esperto_trues += 1

	print("[INFO] 100 rolls -> Facile trues: %d/100, Esperto trues: %d/100" % [facile_trues, esperto_trues])
	if facile_trues < 30 or facile_trues > 50:
		print("[FAIL] Facile accuracy out of bounds: ", facile_trues)
		failures += 1
	if esperto_trues < 80:
		print("[FAIL] Esperto accuracy out of bounds: ", esperto_trues)
		failures += 1

	# 3. Test placement slot proximity
	# Timeline with cards at 1960, 1980, 2000
	var mock_timeline: Array[PlacedCard] = [
		PlacedCard.create(Card.from_dict({"title": "Track1", "artist": "Artist1", "year": 1960}), 2, false),
		PlacedCard.create(Card.from_dict({"title": "Track2", "artist": "Artist2", "year": 1980}), 2, false),
		PlacedCard.create(Card.from_dict({"title": "Track3", "artist": "Artist3", "year": 2000}), 2, false)
	]

	# Target card: 1985 (valid slot index is 2, between 1980 and 2000)
	var chosen_slot: int = bot_esperto.calculate_placement_slot(mock_timeline, 1985)
	if chosen_slot < 0 or chosen_slot > mock_timeline.size():
		print("[FAIL] Bot chose out-of-bounds slot: ", chosen_slot)
		failures += 1
	else:
		print("[OK] Bot placed card 1985 at slot: ", chosen_slot)

	# 4. Test GameScene with 1 human + 2 bots
	GameSession.reset_session()
	GameSession.is_single_player = false
	GameSession.bots_roster = [
		{"peer_id": 2, "name": "CassetteBot", "difficulty": BotDifficultyProfile.DifficultyLevel.MEDIO},
		{"peer_id": 3, "name": "VinylVibe", "difficulty": BotDifficultyProfile.DifficultyLevel.ESPERTO}
	]

	NetworkManager.players.clear()
	NetworkManager.players[1] = {"name": "Human", "ready": true, "tokens": 2, "is_host": true, "is_bot": false}
	NetworkManager.players[2] = {"name": "CassetteBot", "ready": true, "tokens": 2, "is_host": false, "is_bot": true, "difficulty": BotDifficultyProfile.DifficultyLevel.MEDIO}
	NetworkManager.players[3] = {"name": "VinylVibe", "ready": true, "tokens": 2, "is_host": false, "is_bot": true, "difficulty": BotDifficultyProfile.DifficultyLevel.ESPERTO}

	var game_scene_packed: PackedScene = preload("res://scenes/app/GameScene.tscn")
	var fixture_path: String = "user://bot_simulation_%d.json" % OS.get_process_id()
	var fixture_cards: Array = []
	for index: int in range(12):
		fixture_cards.append({"title": "Track %d" % index, "artist": "Test artist", "year": 1970 + index, "url": ""})
	var fixture: FileAccess = FileAccess.open(fixture_path, FileAccess.WRITE)
	fixture.store_string(JSON.stringify({"name": "Bot verification", "cards": fixture_cards}))
	fixture.close()
	GameSession.selected_deck_path = fixture_path
	var game_scene: Node = game_scene_packed.instantiate()
	add_child(game_scene)
	await get_tree().process_frame
	await get_tree().process_frame
	# Challenge decisions must not consume tokens in the same frame as placement.
	if game_scene.bot_players.size() == 2:
		game_scene._server_place_card(0)
		game_scene.betting.server_start_betting()
		if not game_scene.current_bets.is_empty():
			print("[FAIL] Bots bet before their reaction delay")
			failures += 1

	if game_scene.bot_players.size() != 2:
		print("[FAIL] GameScene did not initialize 2 bot instances: ", game_scene.bot_players.size())
		failures += 1
	else:
		print("[OK] GameScene initialized with 2 bot instances successfully")

	game_scene.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path))

	# 5. Test WaitingRoomScene bot addition and roster sync
	NetworkManager.players.clear()
	NetworkManager.players[1] = {"name": "Host", "ready": true, "tokens": 2, "is_host": true, "is_bot": false}
	var waiting_room_packed: PackedScene = preload("res://scenes/app/WaitingRoomScene.tscn")
	var waiting_room: Node = waiting_room_packed.instantiate()
	add_child(waiting_room)
	await get_tree().process_frame

	if waiting_room.has_method("_on_add_bot_pressed"):
		# Test adding bot
		var initial_count: int = NetworkManager.players.size()
		# Direct call simulation if is_server
		var bot_id: int = waiting_room._get_next_bot_id()
		NetworkManager.players[bot_id] = {
			"name": "LobbyBot",
			"ready": true,
			"tokens": 2,
			"is_host": false,
			"is_bot": true,
			"difficulty": BotDifficultyProfile.DifficultyLevel.MEDIO
		}
		waiting_room._refresh_roster()
		waiting_room._update_host_controls()
		if NetworkManager.players.size() != initial_count + 1:
			print("[FAIL] Bot was not added to NetworkManager.players")
			failures += 1
		else:
			print("[OK] WaitingRoomScene bot added successfully, players count: ", NetworkManager.players.size())

		var start_btn: Button = waiting_room.get_node_or_null("%StartGameButton")
		if start_btn and start_btn.disabled:
			print("[FAIL] Start button is disabled after adding a bot!")
			failures += 1
		else:
			print("[OK] Start button is enabled immediately when bot enters the room!")

	waiting_room.queue_free()
	await get_tree().process_frame

	print("BOT SIMULATION RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
