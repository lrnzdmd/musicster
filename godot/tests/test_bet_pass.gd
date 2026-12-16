extends Node

## NON SCOMMETTO: the betting window closes early once every opponent has bet, passed or
## has no tokens, and is skipped when nobody can bet at all.
## Run with: godot --headless --path godot res://tests/test_bet_pass.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _ready() -> void:
	_run()

## A game scene with the local peer 1 as an OPPONENT of peer 2, who has placed a card.
func _table(tokens: Dictionary, order: Array) -> Control:
	var gs: Control = load("res://scenes/app/GameScene.tscn").instantiate() as Control
	add_child(gs)
	gs.active_peer_id = 2
	gs.viewing_peer_id = 2
	gs.peer_order = order
	gs.peer_tokens = tokens
	var anchor := PlacedCard.create(Card.from_dict({"title": "A", "artist": "A", "year": 1980}), 2, true)
	var second := PlacedCard.create(Card.from_dict({"title": "C", "artist": "C", "year": 2010}), 2, false)
	gs.peer_timelines = {1: [], 2: [anchor, second], 3: []}
	gs.server_live_card = Card.from_dict({"title": "Live", "artist": "B", "year": 1995})
	# Slots 0..2; the active card sits in slot 1, so 0 and 2 are free for bets.
	gs.submitted_placement_slot = 1
	return gs

func _run() -> void:
	# 1. Two opponents with tokens: one passes, the other bets and confirms -> window closes at once.
	var gs: Control = _table({1: 2, 2: 2, 3: 2}, [2, 1, 3])
	gs.betting.server_start_betting()
	check(gs.is_challenging_phase, "betting opens while opponents can bet")
	gs.hud.update_action_bar()
	check(gs.pass_bet_btn.visible, "NON SCOMMETTO shown to an opponent with tokens")
	check(not gs.confirm_bet_btn.visible, "CONFERMA SCOMMESSA hidden before placing a bet")
	gs.betting.on_pass_pressed()
	check(gs.betting_passed.has(1), "local pass registered")
	check(not gs.pass_bet_btn.visible, "NON SCOMMETTO hidden after passing")
	check(gs.is_challenging_phase and not gs.is_turn_transitioning, "window still open: peer 3 can bet")
	gs._server_place_bet(3, 0)
	check(gs.is_challenging_phase and not gs.is_turn_transitioning, "window still open: peer 3 bet but has not confirmed yet")
	gs._server_confirm_bet(3)
	check(gs.is_turn_transitioning, "everyone confirmed or passed: the window closed early")
	gs.queue_free()
	await get_tree().process_frame

	# 2. A pass after a bet is refused; confirmation locks the bet; withdrawing reopens the choice.
	gs = _table({1: 2, 2: 2, 3: 2}, [2, 1, 3])
	gs.betting.server_start_betting()
	gs._server_place_bet(1, 0)
	gs.hud.update_action_bar()
	check(gs.confirm_bet_btn.visible, "CONFERMA SCOMMESSA shown after placing a bet")
	check(gs.withdraw_bet_btn.visible, "RITIRA SCOMMESSA shown after placing a bet")
	check(not gs.pass_bet_btn.visible, "NON SCOMMETTO hidden after placing a bet")
	gs._server_pass_bet(1)
	check(not gs.betting_passed.has(1), "cannot pass after betting")
	check(not gs.is_turn_transitioning, "peer 3 still undecided: window open")
	gs.betting.on_confirm_pressed()
	check(gs.betting_confirmed.has(1), "local confirmation registered")
	check(not gs.confirm_bet_btn.visible, "CONFERMA SCOMMESSA hidden after confirmation")
	check(not gs.withdraw_bet_btn.visible, "RITIRA SCOMMESSA hidden after confirmation")
	gs.queue_free()
	await get_tree().process_frame

	# 2b. A bet moves to another free slot by clicking it, like the placed card.
	gs = _table({1: 2, 2: 2, 3: 2}, [2, 1, 3])
	gs.betting.server_start_betting()
	gs._server_place_bet(1, 0)
	gs._on_slot_chosen(2)
	check(gs._bet_slot_of(1) == 2, "clicking another free slot moves my bet")
	check(gs.peer_tokens[1] == 1, "moving a bet costs nothing")
	check(gs.current_bets.size() == 1, "still one bet, not two")
	gs._server_place_bet(3, 0)
	gs._server_move_bet(1, 0)
	check(gs._bet_slot_of(1) == 2, "cannot move onto a slot someone else bet on")
	gs.queue_free()
	await get_tree().process_frame

	# 2c. Confirming a bet locks it in place: moving and withdrawing are refused.
	gs = _table({1: 2, 2: 2, 3: 2}, [2, 1, 3])
	gs.betting.server_start_betting()
	gs._server_place_bet(1, 0)
	gs._server_confirm_bet(1)
	check(gs.betting_confirmed.has(1), "peer 1 confirmed their bet")
	gs._on_slot_chosen(2)
	check(gs._bet_slot_of(1) == 0, "cannot move bet by slot click after confirming")
	gs._server_move_bet(1, 2)
	check(gs._bet_slot_of(1) == 0, "server rejects moving confirmed bet")
	gs._server_withdraw_bet(1)
	check(gs.current_bets.size() == 1 and gs._bet_slot_of(1) == 0, "server rejects withdrawing confirmed bet")
	gs.queue_free()
	await get_tree().process_frame

	# 3. Nobody has tokens: there is no betting window at all.
	gs = _table({1: 0, 2: 2, 3: 0}, [2, 1, 3])
	gs.betting.server_start_betting()
	check(gs.is_turn_transitioning, "no opponent can bet: straight to the verdict")
	gs.queue_free()
	await get_tree().process_frame

	# 4. A pass from someone else is rejected when it arrives over the network as another peer:
	#    locally the sender id is 0, so here only the rules are checked.
	gs = _table({1: 2, 2: 2, 3: 2}, [2, 1, 3])
	gs.betting.server_start_betting()
	gs._server_pass_bet(2)
	check(not gs.betting_passed.has(2), "the active player cannot pass")
	gs.queue_free()
	await get_tree().process_frame

	# 5. All available betting slots are occupied: window closes early once confirmed even if other opponents with tokens haven't bet or passed.
	gs = _table({1: 2, 2: 2, 3: 2, 4: 2}, [2, 1, 3, 4])
	var single_anchor := PlacedCard.create(Card.from_dict({"title": "A", "artist": "A", "year": 1980}), 2, true)
	gs.peer_timelines = {1: [], 2: [single_anchor], 3: [], 4: []}
	gs.submitted_placement_slot = 0
	gs.betting.server_start_betting()
	check(gs.is_challenging_phase and not gs.is_turn_transitioning, "betting opens with 1 available slot and 3 opponents")
	gs._server_place_bet(1, 1)
	check(gs.is_challenging_phase and not gs.is_turn_transitioning, "window stays open while bet on last slot is unconfirmed")
	gs._server_confirm_bet(1)
	check(gs.is_turn_transitioning, "all available betting slots occupied and confirmed: window closes early despite peer 3 and 4 not having bet")
	gs.queue_free()
	await get_tree().process_frame

	# 6. A bet that spent the last token is still being decided: the window waits for it.
	gs = _table({1: 1, 2: 2, 3: 2}, [2, 1, 3])
	gs.betting.server_start_betting()
	gs._server_pass_bet(3)
	gs._server_place_bet(1, 0)
	check(gs.is_challenging_phase and not gs.is_turn_transitioning, "a 1-token bettor can still move or withdraw: the window stays open")
	gs._server_move_bet(1, 2)
	check(gs._bet_slot_of(1) == 2, "the 1-token bettor moves the bet")
	gs._server_confirm_bet(1)
	check(gs.is_turn_transitioning, "confirming it closes the window")
	gs.queue_free()
	await get_tree().process_frame

	# 7. A turn voided by its player leaving pays every bet back.
	gs = _table({1: 2, 2: 2, 3: 2}, [2, 1, 3])
	gs.betting.server_start_betting()
	gs._server_place_bet(1, 0)
	gs._server_place_bet(3, 2)
	check(gs.peer_tokens[1] == 1 and gs.peer_tokens[3] == 1, "two bets placed, a token each")
	gs.betting.server_refund_bets()
	check(gs.peer_tokens[1] == 2 and gs.peer_tokens[3] == 2 and gs.current_bets.is_empty(), "a voided turn refunds every bet")
	gs.queue_free()
	await get_tree().process_frame

	# 8. The bets list beside the table: up with the bets, in steal order, with where and how.
	gs = _table({1: 2, 2: 2, 3: 2, 4: 2}, [2, 1, 3, 4])
	gs.has_turn_started = true
	var ledger: BetLedgerPanel = gs.get_node("%BetLedger") as BetLedgerPanel
	check(not ledger.is_open(), "the bets list is hidden before the bets open")
	gs.betting.server_start_betting()
	check(ledger.is_open() and ledger.get_row_count() == 0, "the bets open: the list shows, still empty")
	gs._server_place_bet(3, 2)
	gs._server_place_bet(1, 0)
	var rows: Array = ledger.get_node("%Rows").get_children()
	check(rows.size() == 2 and (rows[0] as BetLedgerRow).peer == 3 and (rows[1] as BetLedgerRow).peer == 1, "rows in the order the bets would steal")
	check((rows[1] as BetLedgerRow).get_node("%WhereLabel").text == tr("BET_WHERE_BEFORE") % 1980 and (rows[0] as BetLedgerRow).get_node("%WhereLabel").text == tr("BET_WHERE_AFTER") % 2010, "each bet says where it sits by the years around it")
	check((ledger.get_node("%Others") as Label).text.contains(tr("BET_OTHER_THINKING") % gs._name_of(4)), "the opponent without a bet is still thinking")
	gs._server_confirm_bet(1)
	check((rows[1] as BetLedgerRow).state == BetLedgerRow.State.CONFIRMED and (rows[0] as BetLedgerRow).state == BetLedgerRow.State.DECIDING, "a confirmed bet says so, the other can still move")
	gs.queue_free()
	await get_tree().process_frame

	# 9. Everybody passes: the window closes at once, but the list stays up for the turn (the player
	#    on turn included) and says so.
	gs = _table({1: 2, 2: 2, 3: 0}, [2, 1, 3])
	gs.has_turn_started = true
	ledger = gs.get_node("%BetLedger") as BetLedgerPanel
	gs.betting.server_start_betting()
	gs._server_pass_bet(1)
	check(not gs.is_challenging_phase and ledger.is_open(), "a window closed by passes keeps the list up until the next turn")
	var none_line: String = (ledger.get_node("%Empty") as Label).text
	var others_line: String = (ledger.get_node("%Others") as Label).text
	check(none_line == tr("BET_LEDGER_NONE") and others_line.contains(tr("BET_OTHER_PASSED") % gs._name_of(1)) and others_line.contains(tr("BET_OTHER_BROKE") % gs._name_of(3)), "it says nobody bet, who passed and who had no tokens")
	gs.turn_number += 1
	gs.hud.update_action_bar()
	check(not ledger.is_open(), "the next turn closes it")
	gs.queue_free()
	await get_tree().process_frame

	print("BET PASS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
