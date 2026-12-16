extends Node

## The parts `GameScene` is split into (docs/REFACTOR_PLAN.md, Phase 6), exercised on a real
## single-player match: the scene owns the turn flow, the parts own the gestures and the flights.
##
## 1. The stage card can be picked up, dropped on a slot, cancelled and re-picked after it
##    was placed (`CardDragController`), and every flight ends with the card where it belongs
##    (`CardFlightAnimator`).
## 2. The scene script keeps none of that code: it only wires the parts.
##
## Run: godot --headless --path godot res://tests/test_game_scene_parts.tscn

const SCENE_SCRIPT: String = "res://scenes/app/GameScene.gd"
## Code that moved into a part and must not be defined in the scene again.
const MOVED_FUNCS: Array[String] = [
	"_start_card_drag", "_finish_card_drag", "_cancel_card_drag", "_enter_top_level",
	"_exit_top_level", "_animate_card_flight_to_slot", "_animate_card_flight_back",
	"_reset_mystery_card_visuals", "_mystery_card_rest_pos", "_can_drag_stage_card",
	"_update_hud", "_update_phase_banner", "_update_actionbar_states", "_update_action_hint",
	"_update_clock", "_update_claim_badge", "_update_reveal_affordances", "_sync_flip_hints",
	"_betting_subtitle", "_set_action_button_state", "_tip",
	"_server_start_betting", "_on_withdraw_bet_pressed", "_evaluate_bot_challenge_bet",
	"_on_pass_bet_pressed", "_can_pass_bet", "_on_confirm_bet_pressed", "_can_confirm_bet",
	"_server_close_betting_if_done", "_are_all_current_bets_confirmed", "_are_all_betting_slots_occupied",
	"_on_guess_pressed", "_request_naming_pause", "_on_naming_submitted",
]
## RPC entry points whose logic lives in a part, by the part's member name on the scene. The scene
## keeps the declaration (so the wire protocol is untouched) and nothing else: one line that
## delegates.
const DELEGATED_RPCS: Dictionary = {
	"betting": [
		"_client_enter_betting", "_server_place_bet", "_broadcast_bet_placed", "_server_move_bet",
		"_client_bets_moved", "_server_withdraw_bet", "_client_withdraw_bet", "_server_pass_bet",
		"_client_bet_passed", "_server_confirm_bet", "_client_bet_confirmed",
	],
	"naming": ["_server_set_naming_pause", "_client_naming_pause", "_server_claim_naming"],
}
## The scene may not grow past this many lines (blank ones included). Each extraction of the
## split lowers it. It went up once, on purpose: removing a player who leaves (turn flow, which is
## the scene's job) added 55 lines. Moved code must never bring it back up. The naming dialog,
## pause and claim moved to `NamingController` (2026-10-19).
const MAX_SCENE_LINES: int = 1500

var gs: GameScene
var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _wait_until(pred: Callable, timeout: float) -> bool:
	var elapsed: float = 0.0
	while elapsed < timeout:
		if pred.call():
			return true
		await get_tree().create_timer(0.1).timeout
		elapsed += 0.1
	return pred.call()


func _ready() -> void:
	_watchdog()
	await _run()
	print("GAME SCENE PARTS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _watchdog() -> void:
	await get_tree().create_timer(60.0).timeout
	print("[FAIL] TEST TIMEOUT")
	get_tree().quit(1)


func _run() -> void:
	_check_scene_script()
	SettingsManager.drag_drop_enabled = true
	AudioDirector.music_volume = 0.15
	GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
	gs = (load("res://scenes/app/GameScene.tscn") as PackedScene).instantiate() as GameScene
	add_child(gs)
	var started: bool = await _wait_until(func() -> bool: return gs.cassette_player.is_playing and not gs.mystery_card.is_flipping, 12.0)
	check(started, "match started")
	_check_hud()
	await _check_naming_cap()
	await _check_drag_and_flights()
	await _check_player_left()
	gs.queue_free()


func _check_scene_script() -> void:
	print("\n[GROUP] the scene script keeps no copy of what moved")
	var source: String = FileAccess.get_file_as_string(SCENE_SCRIPT)
	var leftovers: Array[String] = []
	for func_name: String in MOVED_FUNCS:
		if source.contains("func %s(" % func_name):
			leftovers.append(func_name)
	check(leftovers.is_empty(), "GameScene.gd defines none of the moved functions %s" % [leftovers])
	var lines: int = source.split("\n").size()
	check(lines <= MAX_SCENE_LINES, "GameScene.gd is %d lines (budget %d)" % [lines, MAX_SCENE_LINES])
	var source_lines: PackedStringArray = source.replace("\r", "").split("\n")
	for part: String in DELEGATED_RPCS:
		for rpc_name: String in DELEGATED_RPCS[part]:
			var at: int = -1
			for i: int in source_lines.size():
				if source_lines[i].begins_with("func %s(" % rpc_name):
					at = i
					break
			var declared: bool = at > 0 and source_lines[at - 1].begins_with("@rpc")
			var delegates: bool = at >= 0 and at + 1 < source_lines.size() and source_lines[at + 1].begins_with("\t%s." % part) \
				and (at + 2 >= source_lines.size() or source_lines[at + 2].strip_edges().is_empty())
			check(declared and delegates, "%s stays an @rpc declaration that only delegates to %s" % [rpc_name, part])


func _check_hud() -> void:
	print("\n[GROUP] HudPresenter")
	var hud: HudPresenter = gs.hud
	hud.update_action_bar()
	check(gs.guess_btn.visible and not gs.guess_btn.disabled, "on the player's own turn the guess button is shown and enabled")
	check(not gs.reveal_btn.visible, "RIVELA stays hidden until a card is placed")
	hud.set_button_state(gs.skip_btn, false)
	check(gs.skip_btn.disabled and gs.skip_btn.modulate == Color.WHITE, "a disabled action keeps full opacity (the theme dims it)")
	# The claim has no badge sitting on the screen: the verdict says what it was worth.
	check(gs.get_node_or_null("%ActiveClaimBadge") == null, "no claim badge stays on the screen")
	var both: Array = hud.claim_announcement({"claimed": true, "title": true, "artist": true}, true)
	check(both[0] == gs.tr("PB_CLAIM_BOTH") and both[2] == TurnStinger.Accent.OK, "a claim with title and artist right says so, in the OK colour")
	var half: Array = hud.claim_announcement({"claimed": true, "title": true, "artist": false}, true)
	check(half[0] == gs.tr("PB_CLAIM_TITLE_ONLY") and half[2] == TurnStinger.Accent.GOLD, "a claim with only the title right says which")
	var none: Array = hud.claim_announcement({"claimed": true, "title": false, "artist": false, "typed_title": "Imagine", "typed_artist": "Abba"}, false)
	check(none[0] == gs.tr("PB_CLAIM_NONE") and none[2] == TurnStinger.Accent.KO, "a wrong claim is called wrong")
	check(none[1] == gs.tr("PB_CLAIM_OTHER") % gs.last_turn_name + ": \"Imagine\" · \"Abba\"", "and shows whose it was and what was written (got %s)" % [none[1]])
	var mine: Array = hud.claim_announcement({"claimed": true, "title": true, "artist": false, "typed_title": "Imagine", "typed_artist": ""}, true)
	check(mine[1] == gs.tr("PB_CLAIM_ME") + ": \"Imagine\"", "a claim with only a title shows just the title, as mine")
	hud.compose_verdict({"year": 1975, "title": "Song", "artist": "Band"}, false, false, false, {"claimed": true, "title": true, "artist": false})
	check(not hud._claim_announcement.is_empty(), "a verdict with a claim keeps its announcement for when the banner lands")
	hud.announce_claim()
	check(hud._claim_announcement.is_empty() and gs.get_node("%TurnStinger").is_showing(), "the announcement plays once, as a stinger")
	hud.compose_verdict({"year": 1975, "title": "Song", "artist": "Band"}, false, false, false, {"claimed": false})
	check(hud._claim_announcement.is_empty(), "no claim, nothing said about one")
	hud.update_clock()
	check(gs.match_clock.current_mode() != TurnClock.Mode.IDLE, "the clock runs while the track plays")


## `NamingController` (audit §2.2): the naming pause freezes the turn for at most its cap; when
## the cap runs out the field closes, what was typed is the claim and the clock runs again.
func _check_naming_cap() -> void:
	print("\n[GROUP] NamingController: the capped naming pause")
	var container: Control = Control.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	OverlayManager.modal_container = container
	var naming: NamingController = gs.naming
	check(naming.can_open() and is_equal_approx(naming.seconds_left, NamingController.cap_seconds()), "a turn starts with the whole naming budget")
	naming.open_dialog()
	await get_tree().process_frame
	var dialog: NamingDialog = naming._dialog
	check(gs.is_naming_paused and not gs.cassette_player.is_playing and is_instance_valid(dialog), "the dialog pauses the clock and the track")
	check(is_instance_valid(dialog) and not dialog.year_input.visible, "Classic does not ask for the year")
	gs.hud.update_clock()
	check(gs.match_clock.current_mode() == TurnClock.Mode.LISTENING, "the clock counts the naming pause down")
	if is_instance_valid(dialog):
		dialog.title_input.text = "Half a title"
	naming._process(NamingController.cap_seconds() + 0.5)
	await get_tree().process_frame
	check(not gs.is_naming_paused and gs.cassette_player.is_playing, "when the cap runs out the clock and the track resume")
	check(str(gs.current_naming_claim.get("title", "")) == "Half a title", "what was typed became the claim (got %s)" % [gs.current_naming_claim])
	check(not is_instance_valid(naming._dialog), "the field closed")
	gs.hud.update_action_bar()
	check(not naming.can_open() and gs.guess_btn.disabled, "the budget is spent: no second pause this turn")
	naming.reset_turn()
	check(naming.can_open() and gs.current_naming_claim.is_empty(), "the next turn starts with a fresh budget and no claim")
	OverlayManager.modal_container = null
	container.queue_free()
	gs.hud.update_action_bar()


## A player who drops out of a Classic match leaves the turn order (it used to only be logged).
## Run on the host of a solo match with two stand-in opponents (101, 102).
func _check_player_left() -> void:
	print("\n[GROUP] a player leaving the table")
	gs.peer_order = [1, 101, 102]
	gs.current_turn_seat = 0
	gs.active_peer_id = 1
	gs.current_bets = [{"peer_id": 102, "bet_index": 1, "seq": 1}]
	gs._player_left(102)
	check(gs.peer_order == [1, 101] and gs.active_peer_id == 1, "an opponent leaving is taken out of the order, the turn goes on")
	check(gs.current_bets.is_empty(), "the bet of the player who left is removed")

	# The active player leaves mid-turn: the next seat plays.
	gs.peer_order = [1, 101, 102]
	gs.current_turn_seat = 1
	gs.active_peer_id = 101
	gs.is_verdict_revealing = false
	gs.is_awaiting_continue = false
	gs.is_turn_transitioning = false
	gs._player_left(101)
	await get_tree().process_frame
	check(gs.peer_order == [1, 102] and gs.active_peer_id == 102, "the turn of a player who left passes to the next seat")

	# Left alone: the match ends. The podium is a modal: give the overlay manager a place to put it,
	# as Main does in the game.
	var stack := Control.new()
	add_child(stack)
	OverlayManager.modal_container = stack
	gs._player_left(102)
	await get_tree().process_frame
	check(gs.peer_order == [1] and gs.match_over, "a table left with one player ends the match")


func _check_drag_and_flights() -> void:
	print("\n[GROUP] CardDragController and CardFlightAnimator")
	var drag: CardDragController = gs.stage_drag
	var flights: CardFlightAnimator = gs.stage_flight
	var card: CardUI = gs.mystery_card
	var rest: Vector2 = flights.rest_pos()
	check(drag.can_drag_stage(), "the stage card can be picked up on the player's turn")

	drag.start()
	check(drag.dragging and card.is_set_as_top_level(), "picking the card up takes it out of its container")
	check(not drag.can_drag_stage() or drag.dragging, "a drag in progress is reported by `dragging`")

	drag.cancel(false)
	check(not drag.dragging and flights.is_flying, "cancelling sends the card home in a flight")
	var home: bool = await _wait_until(func() -> bool: return not flights.is_flying, 3.0)
	check(home and card.global_position.distance_to(rest) < 5.0 and not card.is_set_as_top_level(), "the cancelled card lands on its rest position and rejoins the container")

	# Drop on slot 1: the hovered slot is forced, as the mouse is not moving in a test.
	drag.start()
	drag.hovered_slot = 1
	drag.finish()
	check(gs.submitted_placement_slot == 1, "dropping on a slot asks the scene to place the card there")
	check(not drag.dragging and drag.relocating_from_slot == -1, "the drag is over after the drop")
	var landed: bool = await _wait_until(func() -> bool: return not flights.is_flying and gs.timeline_view.get_placed_card_node() != null, 3.0)
	check(landed, "the card flies to the slot and the timeline shows it")
	check(not drag.was_placed_via_drag, "the drop flag is consumed by the flight")

	# Pick the placed card up again and drop it back where it was.
	var pos: Vector2 = gs.timeline_view.get_slot_global_position(1)
	drag.on_placed_card_drag_started(pos, 1)
	check(drag.dragging and drag.relocating_from_slot == 1 and gs.submitted_placement_slot == -1, "a placed card can be picked up again")
	drag.hovered_slot = -1
	drag.cancel(false)
	check(drag.relocating_from_slot == -1, "cancelling a relocation clears the relocation")

	# Recall: the card flies back to the stage.
	var recalled: bool = await _wait_until(func() -> bool: return not flights.is_flying and gs.submitted_placement_slot == -1, 4.0)
	check(recalled or gs.submitted_placement_slot >= 0, "after the relocation the card is either placed or recalled, never lost")
	drag.reset_stage_card()
	check(not drag.dragging and card.scale == Vector2.ONE and card.rotation_degrees == 0.0, "reset_stage_card restores every transform")
