extends Node

## Verification test:
## 1. Flight moves to the clicked slot (e.g. slot 1 to the right of anchor card)
## 2. Card returns to stage ONLY on unplace (RIPRENDI)
## 3. On positive verdict: card stays in timeline, stage card resets in alto without flying back
## 4. On failure: card shakes and fades out from timeline, stage card resets in alto
##
## Run: godot --headless --path godot res://tests/test_mystery_card_verdict_flight.tscn

var gs: Control
var failures: int = 0

func _ready() -> void:
	_watchdog()
	_run()

func _watchdog() -> void:
	await get_tree().create_timer(40.0).timeout
	print("[FAIL] TEST TIMEOUT")
	get_tree().quit(1)

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _wait_until(pred: Callable, timeout: float) -> bool:
	var start: int = Time.get_ticks_msec()
	while (Time.get_ticks_msec() - start) / 1000.0 < timeout:
		if pred.call():
			return true
		await get_tree().process_frame
	return pred.call()

func _run() -> void:
	Engine.time_scale = 5.0
	AudioDirector.music_volume = 0.15
	# A bundled deck, so the match never depends on what the developer's user decks folder holds.
	GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
	var scene: PackedScene = load("res://scenes/app/GameScene.tscn")
	gs = scene.instantiate() as Control
	add_child(gs)

	# 1. Wait for game to start and card to settle in StageArea
	var started: bool = await _wait_until(func() -> bool: return gs.cassette_player.is_playing and not gs.mystery_card.is_flipping, 12.0)
	check(started, "match started and cassette playing")

	var rest_pos: Vector2 = gs.stage_flight.rest_pos()
	check(gs.mystery_card.global_position.distance_to(rest_pos) < 5.0, "mystery card begins at rest position in alto")

	# 2. Test flight to slot 1 (to the right of anchor card)
	var anchor_x: float = gs.timeline_view.get_slot_global_position(0).x
	var slot1_pos: Vector2 = gs.timeline_view.get_slot_global_position(1)
	check(slot1_pos.x > anchor_x + 100.0, "slot 1 position is positioned to the right of anchor card (not left edge)")

	gs._on_slot_chosen(1)
	var landed_slot1: bool = await _wait_until(func() -> bool: return not gs.stage_flight.is_flying and gs.timeline_view.get_placed_card_node() != null, 2.0)
	check(landed_slot1, "card flight to slot 1 completed")

	# 3. Test unplace / recall: card must fly back to StageArea in alto ONLY on user recall
	gs._request_unplace()
	var recalled: bool = await _wait_until(func() -> bool: return not gs.stage_flight.is_flying and gs.submitted_placement_slot == -1 and not gs.is_challenging_phase and not gs.mystery_card.is_flipping, 3.0)
	check(recalled, "card recalled via unplace")
	check(gs.mystery_card.global_position.distance_to(rest_pos) < 5.0, "recalled card returned to StageArea in alto")
	check(not gs.mystery_card.is_set_as_top_level(), "recalled card exited top-level")

	# 4. Place card in slot 0 for valid verdict test
	gs._on_slot_chosen(0)
	var landed_slot0: bool = await _wait_until(func() -> bool: return not gs.stage_flight.is_flying, 2.0)
	check(landed_slot0, "card flight to slot 0 completed")

	# Force valid year for slot 0 (before anchor card)
	var anchor_year: int = (gs.peer_timelines[1][0] as PlacedCard).card.year
	gs.server_live_card.year = anchor_year - 5
	gs._server_reveal_now(1)

	var verdict_done: bool = await _wait_until(func() -> bool:
		return not gs.stage_flight.is_flying and gs.submitted_placement_slot == -1 and gs.is_awaiting_continue and not gs.mystery_card.is_flipping, 5.0)
	check(verdict_done, "positive verdict resolved and awaiting continue")
	check((gs.peer_timelines[1] as Array).size() == 2, "card permanently inserted into timeline")
	check(gs.mystery_card.global_position.distance_to(rest_pos) < 5.0, "stage card reset in alto on positive verdict without flying back")
	check(not gs.mystery_card.visible, "stage card is hidden while awaiting continue on positive verdict")

	# 5. Advance to next turn and test failure shake / fadeout
	gs._server_continue_after_reveal()
	var turn2_started: bool = await _wait_until(func() -> bool: return gs.cassette_player.is_playing and not gs.is_awaiting_continue, 3.0)
	check(turn2_started, "turn 2 started")
	check(gs.mystery_card.visible, "stage card is visible again at start of turn 2")

	# Place in slot 0 with invalid year (should be older than timeline, but give higher year)
	gs._on_slot_chosen(0)
	var landed_t2: bool = await _wait_until(func() -> bool: return not gs.stage_flight.is_flying, 2.0)
	check(landed_t2, "turn 2 card placed in slot 0")

	gs.server_live_card.year = anchor_year + 50 # Invalid for slot 0
	gs._server_reveal_now(1)

	var failure_done: bool = await _wait_until(func() -> bool:
		return gs.submitted_placement_slot == -1 and gs.is_awaiting_continue and not gs.mystery_card.is_flipping, 5.0)
	check(failure_done, "failure verdict resolved and pending placement removed")
	check((gs.peer_timelines[1] as Array).size() == 2, "timeline kept 2 cards (failed card was not added)")
	check(gs.mystery_card.global_position.distance_to(rest_pos) < 5.0, "stage card reset in alto ready for next turn")
	check(not gs.mystery_card.visible, "stage card is hidden while awaiting continue on failure verdict")

	Engine.time_scale = 1.0
	print("MYSTERY CARD FLIGHT TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
