extends Node

## Test suite verifying that stolen cards are inserted into the player's timeline in chronological order.
## Run with: godot --headless --path godot res://tests/test_theft_chronological.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _ready() -> void:
	_run()

func _run() -> void:
	# -------------------------------------------------------------
	# 1. Test GameRules.find_correct_index on various timelines
	# -------------------------------------------------------------
	print("--- Part 1: find_correct_index Unit Tests ---")
	var c1970 := PlacedCard.create(Card.from_dict({"title": "A", "artist": "A", "year": 1970}), 1)
	var c1990 := PlacedCard.create(Card.from_dict({"title": "B", "artist": "B", "year": 1990}), 1)
	var c2005 := PlacedCard.create(Card.from_dict({"title": "C", "artist": "C", "year": 2005}), 1)

	var empty_board: Array[PlacedCard] = []
	check(GameRules.find_correct_index(empty_board, 1980) == 0, "empty timeline returns slot 0")

	var board2: Array[PlacedCard] = [c1970, c2005]
	check(GameRules.find_correct_index(board2, 1960) == 0, "card 1960 before 1970 inserted at slot 0")
	check(GameRules.find_correct_index(board2, 1985) == 1, "card 1985 between 1970 and 2005 inserted at slot 1")
	check(GameRules.find_correct_index(board2, 2020) == 2, "card 2020 after 2005 inserted at slot 2")

	# Same year: either adjacent slot is valid
	var same_year_slot: int = GameRules.find_correct_index(board2, 1970)
	check(same_year_slot == 0 or same_year_slot == 1, "same year 1970 inserted at valid slot (was %d)" % same_year_slot)

	# -------------------------------------------------------------
	# 2. Test GameRules.resolve_theft with multi-slot same-year rule
	# -------------------------------------------------------------
	print("\n--- Part 2: resolve_theft Unit Tests ---")
	var board_same_year: Array[PlacedCard] = [c1970, c1990]
	# Card is 1990: both slot 1 (between 1970 and 1990) and slot 2 (after 1990) are valid!
	var bets: Array = [
		{"peer_id": 2, "bet_index": 2, "seq": 5},
		{"peer_id": 3, "bet_index": 1, "seq": 2} # Bet earlier on slot 1
	]
	var winner: Dictionary = GameRules.resolve_theft(board_same_year, 1990, bets)
	check(not winner.is_empty(), "winning bet found")
	check(winner.get("peer_id", 0) == 3, "earlier shout (seq 2) won over seq 5 on same-year slot")

	# -------------------------------------------------------------
	# 3. Test GameScene full theft chronological insertion flow
	# -------------------------------------------------------------
	print("\n--- Part 3: GameScene Stolen Card Chronological Placement ---")
	AudioDirector.music_volume = 0.0
	var scene: PackedScene = load("res://scenes/app/GameScene.tscn")
	check(scene != null, "GameScene.tscn loads successfully")

	var gs = scene.instantiate()
	add_child(gs)
	await get_tree().process_frame

	# Set up 2 players
	var p1_anchor := PlacedCard.create(Card.from_dict({"title": "P1 Start", "artist": "P1", "year": 1975}), 1, true)
	var p2_c1 := PlacedCard.create(Card.from_dict({"title": "P2 Older", "artist": "P2", "year": 1960}), 2, true)
	var p2_c2 := PlacedCard.create(Card.from_dict({"title": "P2 Newer", "artist": "P2", "year": 2000}), 2, false)

	gs.peer_timelines[1] = [p1_anchor]
	gs.peer_timelines[2] = [p2_c1, p2_c2]
	gs.active_peer_id = 1
	gs.submitted_placement_slot = 0 # Active player P1 places at slot 0 (before 1975)

	# Live card is 1985 (so slot 0 is WRONG for P1: 1985 is not before 1975!)
	gs.server_live_card = Card.from_dict({"title": "Stolen Song", "artist": "Artist", "year": 1985})

	# Challenger P2 bets on slot 1 of P1's timeline (CORRECT for P1's board: after 1975!)
	gs.current_bets = [
		{"peer_id": 2, "bet_index": 1, "seq": 1}
	]

	# Execute resolve turn
	gs._server_resolve_turn()

	# Give verdict tween a tick to apply
	await get_tree().create_timer(1.4).timeout

	# Check P2's timeline
	var p2_timeline: Array = gs.peer_timelines[2]
	check(p2_timeline.size() == 3, "P2 timeline has 3 cards after theft")

	var years: Array[int] = []
	for pc in p2_timeline:
		years.append(pc.year)

	print("P2 timeline years after theft: ", years)
	check(years == [1960, 1985, 2000], "stolen card 1985 inserted in chronological order between 1960 and 2000")

	# Now steal another card that is OLDER than all cards in P2's timeline (1940)
	gs.server_live_card = Card.from_dict({"title": "Ancient Song", "artist": "Artist", "year": 1940})
	gs.submitted_placement_slot = 1 # P1 places at slot 1 (after 1975) -> WRONG for 1940
	gs.current_bets = [
		{"peer_id": 2, "bet_index": 0, "seq": 1} # P2 bets slot 0 of P1 (before 1975) -> CORRECT
	]

	gs._server_resolve_turn()
	await get_tree().create_timer(1.4).timeout

	years.clear()
	for pc in gs.peer_timelines[2]:
		years.append(pc.year)

	print("P2 timeline years after second theft (1940): ", years)
	check(years == [1940, 1960, 1985, 2000], "stolen card 1940 inserted in chronological order at index 0")

	# Now steal another card that is NEWER than all cards in P2's timeline (2025)
	gs.server_live_card = Card.from_dict({"title": "Future Song", "artist": "Artist", "year": 2025})
	gs.submitted_placement_slot = 0 # P1 places at slot 0 (before 1975) -> WRONG for 2025
	gs.current_bets = [
		{"peer_id": 2, "bet_index": 1, "seq": 1} # P2 bets slot 1 of P1 (after 1975) -> CORRECT
	]

	gs._server_resolve_turn()
	await get_tree().create_timer(1.4).timeout

	years.clear()
	for pc in gs.peer_timelines[2]:
		years.append(pc.year)

	print("P2 timeline years after third theft (2025): ", years)
	check(years == [1940, 1960, 1985, 2000, 2025], "stolen card 2025 inserted in chronological order at the end")

	# Ensure P1's timeline remained untouched (still only anchor card 1975)
	check((gs.peer_timelines[1] as Array).size() == 1, "P1 timeline untouched by thefts (still only anchor)")
	check(gs.peer_timelines[1][0].year == 1975, "P1 anchor year unchanged")

	# Clean up
	gs.queue_free()

	print("\n--- Theft Chronological Insertion Verification Summary ---")
	if failures == 0:
		print("All theft chronological insertion tests passed successfully!")
	else:
		print("FAILURES: %d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
