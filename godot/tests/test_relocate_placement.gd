extends Node

## Classic turn: the active player places, moves and recalls the card while listening (the
## clock keeps running), a title guess freezes the turn, and the reveal locks the card and
## opens a betting window where only opponents act.
## Run with: godot --headless --path godot res://tests/test_relocate_placement.tscn

var failures: int = 0
var gs: Control = null

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _ready() -> void:
	_watchdog()
	_run()

func _watchdog() -> void:
	await get_tree().create_timer(30.0).timeout
	print("[FAIL] TEST TIMEOUT")
	get_tree().quit(1)

func _run() -> void:
	print("--- Test Relocate Placed Card and Refund Bets ---")
	var scene: PackedScene = load("res://scenes/app/GameScene.tscn")
	check(scene != null, "GameScene.tscn loaded")
	gs = scene.instantiate() as Control
	add_child(gs)

	# Setup a mock game state with P1 (active) and P2 (opponent)
	var p1_id: int = 1
	var p2_id: int = 2
	gs.active_peer_id = p1_id
	gs.viewing_peer_id = p1_id
	gs.peer_tokens = { p1_id: 2, p2_id: 2, 4: 2 }
	# Seat 4 has tokens and never acts, so the betting window stays open for the whole
	# suite instead of closing early once everyone else has bet or passed.
	gs.peer_order = [p1_id, p2_id, 3, 4]

	var card_1970 := PlacedCard.create(Card.from_dict({"title": "Track 1970", "artist": "A", "year": 1970}), p1_id, true)
	var card_2010 := PlacedCard.create(Card.from_dict({"title": "Track 2010", "artist": "B", "year": 2010}), p1_id, false)
	gs.peer_timelines = {
		p1_id: [card_1970, card_2010],
		p2_id: [card_1970]
	}
	gs.server_live_card = Card.from_dict({"title": "Live 1995", "artist": "C", "year": 1995})

	# Step 1: P1 places the card while listening. The track and the clock keep running.
	gs.is_challenging_phase = false
	gs.submitted_placement_slot = -1
	gs.cassette_player.start_playback(120.0, "")
	gs._server_place_card(0)
	check(gs.submitted_placement_slot == 0, "Step 1: Placement at slot 0")
	check(not gs.is_challenging_phase, "Step 1: Placing does not open the betting phase")
	check(gs.cassette_player.is_playing, "Step 1: Placing does not stop the clock")
	check(gs.timeline_view.placed_slot == 0, "Step 1: TimelineView placed_slot is 0")

	# Step 2: No bets while the active player can still move the card.
	gs._server_place_bet(p2_id, 1)
	check(gs.current_bets.is_empty() and gs.peer_tokens[p2_id] == 2, "Step 2: Bet refused before the reveal")

	# Step 3: The card lands, and the timeline is clickable again so it can be moved.
	await get_tree().create_timer(0.7).timeout
	check(gs.timeline_view.is_interactive, "Step 3: Timeline interactive after the card lands")
	gs._on_slot_chosen(2)
	check(gs.submitted_placement_slot == 2, "Step 3: Clicking another slot moves the card")
	gs._on_slot_chosen(2)
	check(gs.submitted_placement_slot == 2, "Step 3: Clicking the same slot does nothing")
	gs._server_place_card(1)
	check(gs.submitted_placement_slot == 1, "Step 3: A late place request moves the card")

	# Step 4: Recalling the card keeps the clock where it was.
	gs.cassette_player.time_left = 77.0
	gs._server_unplace_card(p1_id)
	check(gs.submitted_placement_slot == -1, "Step 4: Card recalled")
	check(gs.cassette_player.time_left <= 77.0 and gs.cassette_player.time_left > 70.0, "Step 4: Recall does not reset the clock")
	await get_tree().create_timer(0.5).timeout
	gs._server_place_card(1)
	await get_tree().create_timer(0.7).timeout

	# Step 5: Guessing the title freezes clock and track, even with the card down.
	gs.hud.update_action_bar()
	check(not gs.guess_btn.disabled, "Step 5: INDOVINA available with the card placed")
	gs._server_set_naming_pause(true)
	var frozen: float = gs.cassette_player.time_left
	check(gs.is_naming_paused and not gs.cassette_player.is_playing, "Step 5: Naming pauses the clock")
	await get_tree().create_timer(0.5).timeout
	check(gs.cassette_player.time_left == frozen, "Step 5: The clock does not move while typing")
	gs._server_reveal_now(p1_id)
	check(not gs.is_challenging_phase, "Step 5: No reveal while the guess dialog is open")
	gs._server_set_naming_pause(false)
	check(not gs.is_naming_paused and gs.cassette_player.is_playing, "Step 5: Closing the dialog resumes the clock")

	# Step 6: The reveal opens a betting window of vote_window_seconds; the card is final.
	gs._server_reveal_now(p1_id)
	check(gs.is_challenging_phase, "Step 6: Reveal opens the betting phase")
	check(is_equal_approx(gs.cassette_player.time_left, GameRules.active_mode.vote_window_seconds), "Step 6: Betting window timed on the cassette")
	check(not gs.timeline_view.is_interactive, "Step 6: Active timeline locked")
	gs._server_relocate_placement(p1_id, 0)
	gs._server_place_card(0)
	check(gs.submitted_placement_slot == 1, "Step 6: Card cannot move after the reveal")
	gs._server_unplace_card(p1_id)
	check(gs.submitted_placement_slot == 1, "Step 6: Card cannot be recalled after the reveal")
	gs._server_set_naming_pause(true)
	check(not gs.is_naming_paused, "Step 6: No title guess during the betting window")

	# Step 7: Opponents bet during the window; withdrawing refunds.
	var p3_id: int = 3
	gs.peer_tokens[p3_id] = 2
	gs._server_place_bet(p2_id, 0)
	gs._server_place_bet(p3_id, 2)
	check(gs.current_bets.size() == 2 and gs.peer_tokens[p2_id] == 1 and gs.peer_tokens[p3_id] == 1, "Step 7: Two bets registered, tokens charged")
	gs._server_place_bet(p3_id, 1)
	check(gs.current_bets.size() == 2, "Step 7: No bet on the active player's slot")
	gs._server_withdraw_bet(p2_id)
	check(gs.current_bets.size() == 1 and gs.peer_tokens[p2_id] == 2, "Step 7: P2 withdrew and was refunded")

	# Step 8: Withdraw button for an opponent with an active bet.
	gs.active_peer_id = p2_id # local peer 1 is now an opponent
	gs._server_place_bet(1, 0)
	gs.hud.update_action_bar()
	check(gs.withdraw_bet_btn.visible == true, "Step 8: WithdrawBetButton is visible for opponent with active bet")
	gs.betting.on_withdraw_pressed()
	check(gs.withdraw_bet_btn.visible == false and gs.peer_tokens[1] == 2, "Step 8: Bet withdrawn and refunded")

	print("\n--- Relocate Placement & Bet Cancellation Verification Summary ---")
	if failures == 0:
		print("All relocation and bet refund tests passed successfully!")
		get_tree().quit(0)
	else:
		print("FAILED with %d errors!" % failures)
		get_tree().quit(1)
