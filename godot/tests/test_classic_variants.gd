extends Node

## The modes played on the Classic table (docs/GAME_DESIGN_PROPOSALS.md §1.4-1.8, §1.10): each
## runs a real GameScene with its ClassicVariant, and the variant's rules are checked on it.
##
## Run: godot --headless --path godot res://tests/test_classic_variants.tscn

var failures: int = 0
var gs: GameScene = null


func check(cond: bool, label: String) -> void:
	print("[ok]   " if cond else "[FAIL] ", label)
	if not cond:
		failures += 1


func _wait_until(pred: Callable, timeout: float) -> bool:
	var start: int = Time.get_ticks_msec()
	while (Time.get_ticks_msec() - start) / 1000.0 < timeout:
		if pred.call():
			return true
		await get_tree().process_frame
	return pred.call()


func _ready() -> void:
	Engine.time_scale = 5.0
	_watchdog()
	SettingsManager.persistence_enabled = false
	SettingsManager.reset_to_defaults()
	AudioDirector.music_volume = 0.0
	GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
	var container: Control = Control.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	OverlayManager.modal_container = container
	await _check_classic_is_the_base()
	await _check_survival()
	await _check_shared_timeline()
	await _check_time_attack()
	await _check_enemy_choice()
	await _check_teams()
	OverlayManager.modal_container = null
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	Engine.time_scale = 1.0
	print("CLASSIC VARIANTS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _watchdog() -> void:
	await get_tree().create_timer(150.0).timeout
	print("[FAIL] TEST TIMEOUT")
	get_tree().quit(1)


## Starts a GameScene for `mode_type` with the given players and waits for the first turn.
func _start(mode_type: int, players: Dictionary) -> bool:
	GameRules.set_mode(mode_type)
	GameRules.reset_active_mode_defaults()
	NetworkManager.players = players
	gs = (load("res://scenes/app/GameScene.tscn") as PackedScene).instantiate() as GameScene
	add_child(gs)
	return await _wait_until(func() -> bool: return gs.has_turn_started and gs.cassette_player.is_playing, 12.0)


func _stop() -> void:
	gs.on_exit()
	gs.queue_free()
	gs = null
	await get_tree().process_frame


func _solo() -> Dictionary:
	return {1: {"name": "Host", "is_host": true}}


func _with_bots(count: int) -> Dictionary:
	var players: Dictionary = _solo()
	for index: int in count:
		players[2 + index] = {"name": "Bot%d" % (index + 1), "is_bot": true, "difficulty": BotDifficultyProfile.DifficultyLevel.FACILE}
	return players


## Plays the local player's card on its right (or wrong) slot and waits for the next turn.
func _play_turn(right: bool) -> void:
	var board: Array = gs.peer_timelines[gs.active_peer_id]
	var slot: int = GameRules.find_correct_index(board, gs.server_live_card.year)
	if not right:
		slot = board.size() if slot == 0 else 0
		if GameRules.is_placement_valid(board, gs.server_live_card.year, slot):
			slot = -1
	var turn_before: int = gs.turn_sequence
	if slot >= 0:
		gs._server_place_card(slot)
		await _wait_until(func() -> bool: return not gs.stage_flight.is_flying, 3.0)
		gs._server_reveal_now(gs.active_peer_id)
	else:
		gs._server_resolve_turn()
	await _wait_until(func() -> bool: return gs.is_awaiting_continue or gs.turn_sequence > turn_before or gs.match_over, 6.0)
	if gs.is_awaiting_continue:
		gs._server_confirm_reveal(1)
	var advanced: bool = await _wait_until(func() -> bool: return gs.turn_sequence > turn_before or gs.match_over, 4.0)
	if not advanced:
		print("   (turn %d did not advance: slot %d, placed %d, betting %s, awaiting %s, transitioning %s, revealing %s, flying %s)" % [turn_before, slot, gs.submitted_placement_slot, gs.is_challenging_phase, gs.is_awaiting_continue, gs.is_turn_transitioning, gs.is_verdict_revealing, gs.stage_flight.is_flying])


func _check_classic_is_the_base() -> void:
	print("\n[GROUP] Classic plays through the base variant")
	check(await _start(GameRules.GameModeType.CLASSIC, _solo()), "a Classic match starts")
	check(gs.variant.get_script() == ClassicVariant and gs.variant.betting_enabled() and gs.variant.awaits_continue(), "Classic is the base variant: betting, CONTINUA")
	await _play_turn(true)
	check(gs.turn_sequence == 2 and (gs.peer_timelines[1] as Array).size() == 2, "a right card joins the board and the next turn starts")
	await _stop()


func _check_survival() -> void:
	print("\n[GROUP] Sopravvivenza")
	check(await _start(GameRules.GameModeType.SOPRAVVIVENZA, _solo()), "a solo Sopravvivenza starts")
	var survival: SurvivalVariant = gs.variant as SurvivalVariant
	check(survival != null and survival.lives == {1: 3}, "three lives each")
	await _play_turn(false)
	check(survival.lives[1] == 2 and not gs.match_over, "a wrong card costs a life")
	await _play_turn(true)
	check(survival.lives[1] == 2, "a right card costs nothing")
	await _play_turn(false)
	await _play_turn(false)
	check(gs.match_over, "out of lives, the solo match ends (lives %s)" % [survival.lives])
	await _stop()
	check(await _start(GameRules.GameModeType.SOPRAVVIVENZA, _with_bots(2)), "a match with two bots starts")
	survival = gs.variant as SurvivalVariant
	survival.lives[2] = 0
	gs.current_turn_seat = 0
	survival.advance_seat()
	check(gs.peer_order[gs.current_turn_seat] == 3, "an eliminated seat is skipped")
	check(not survival.is_over(), "two players standing: the match goes on")
	survival.lives[3] = 0
	check(survival.is_over(), "one player standing wins")
	var summary: Array = survival.summary()
	check(summary[1] == "Host", "the survivor tops the podium")
	survival.lives = {1: 3, 2: 0, 3: 2}
	gs.active_peer_id = 3
	survival.on_verdict(true, 2)
	check(survival.lives[3] == 1 and survival.lives[2] == 1, "a steal costs the placer a life and gives the thief one back")
	survival.lives[1] = 3
	survival.on_verdict(true, 1)
	check(survival.lives[1] == 3, "a steal never lifts the thief above the starting lives")
	var model: SeatModel = SeatModel.make(3, "Bot", false)
	model.cards = 2
	survival.decorate_seat(model)
	check(model.cards == -1 and model.points == int(survival.lives[3]) and model.points_key == &"SV_SEAT_LIVES", "the seats count lives, not cards out of 99")
	check(not survival.allows_trade(), "no SCAMBIA: a bought card saves no life")
	await _stop()


func _check_shared_timeline() -> void:
	print("\n[GROUP] Timeline Condivisa")
	check(await _start(GameRules.GameModeType.TIMELINE_CONDIVISA, _with_bots(1)), "a match with a bot starts")
	var shared: SharedTimelineVariant = gs.variant as SharedTimelineVariant
	check(gs.peer_timelines[1] == gs.peer_timelines[2] and is_same(gs.peer_timelines[1], gs.peer_timelines[2]), "everybody plays on the same board")
	check((gs.peer_timelines[1] as Array).size() == 1, "one anchor for the whole table")
	check(shared.betting_enabled(), "betting enabled for points on shared board")
	check(not shared.bets_steal(), "bets award points instead of stealing cards")
	check(not shared.can_bet(1) and shared.can_bet(2), "opponents can bet, active player cannot")
	gs.active_peer_id = 1
	shared.on_verdict(true, 1)
	check(shared.points == {1: 1, 2: 0}, "a right card is a point to its player")
	shared.on_verdict(false, -1)
	check(shared.points == {1: 1, 2: 1}, "a wrong card is a point to everybody else")
	var anchor_year: int = (gs.peer_timelines[1][0] as PlacedCard).year
	gs.server_live_card = Card.from_dict({"title": "Bet Song", "artist": "Artist", "year": anchor_year + 10})
	gs.current_bets = [{"peer_id": 2, "bet_index": 1, "seq": 1}]
	shared.on_verdict(false, -1)
	check(shared.points == {1: 1, 2: 3}, "a correct bet scores 1 point on a wrong placement")
	gs.current_bets.clear()
	var model: SeatModel = SeatModel.make(2, "Bot", false)
	shared.decorate_seat(model)
	check(model.points == 3 and model.cards == -1, "the seats count points, not cards")
	await _stop()


func _check_time_attack() -> void:
	print("\n[GROUP] Contro il Tempo")
	check(GameRules.modes[GameRules.GameModeType.CONTRO_IL_TEMPO].roster_error(2) != "", "Contro il Tempo is played alone")
	check(await _start(GameRules.GameModeType.CONTRO_IL_TEMPO, _solo()), "a session starts")
	var attack: TimeAttackVariant = gs.variant as TimeAttackVariant
	check(attack.session_left <= 180.0 and attack.session_left > 170.0 and not attack.awaits_continue(), "three minutes, no CONTINUA between cards")
	var before: float = attack.session_left
	var tape: TapeDrop = gs.get_node("%TapeDrop") as TapeDrop
	if tape.is_holding():
		attack.process(1.0)
		check(is_equal_approx(attack.session_left, before), "the session clock waits for the tape to drop")
		tape.end_hold()
	attack.process(1.0)
	check(is_equal_approx(attack.session_left, before - 1.0), "the session clock runs during a turn")
	gs.is_naming_paused = true
	attack.process(1.0)
	gs.is_naming_paused = false
	check(is_equal_approx(attack.session_left, before - 2.0), "typing a name does not stop the session clock")
	check(gs.match_clock.current_mode() != TurnClock.Mode.IDLE and attack.clock_state()[2] == attack.session_left, "the top clock shows the session")
	await _play_turn(true)
	check(attack.right == 1 and not gs.is_awaiting_continue and gs.turn_sequence == 2, "a right card scores and the next one comes straight away")
	before = attack.session_left
	await _play_turn(false)
	check(attack.session_left <= before - 10.0, "a mistake costs ten seconds")
	attack.session_left = 0.5
	tape.end_hold()
	attack.process(1.0)
	await get_tree().process_frame
	check(gs.match_over, "the session ends the match")
	check(SettingsManager.time_attack_record(GameSession.selected_deck_path) == 1, "the score becomes the deck's record")
	await _stop()


func _check_enemy_choice() -> void:
	print("\n[GROUP] Scelta del Nemico")
	check(await _start(GameRules.GameModeType.SCELTA_DEL_NEMICO, _with_bots(1)), "the bot picks the host's first card and the turn starts")
	var choice: EnemyChoiceVariant = gs.variant as EnemyChoiceVariant
	check(choice.chooser == 2 and not choice.choosing, "the player after the active one chose")
	check(not choice.can_bet(2) and choice.can_bet(1), "the chooser cannot bet on the card they picked")
	# The bot's turn: the host picks for it.
	gs.current_turn_seat = 1
	choice.start_turn()
	await get_tree().process_frame
	check(choice.choosing and choice.chooser == 1 and is_instance_valid(choice._modal), "the host gets the picker with the candidates")
	check((GameRules.active_mode as EnemyChoiceGameMode).choose_seconds == 45.0 and choice._modal._seconds_left > 40.0, "the chooser has 45 seconds by default")
	check(choice._modal._listen_buttons.size() == 3 and not choice._modal._listen_buttons[2].disabled, "the chooser can listen to each of the three candidates")
	choice._modal._listen(1)
	check(choice._modal._preview.is_playing(choice._modal._candidates[1]) and choice._modal._listen_buttons[1].text == choice.tr("EC_LISTEN_STOP"), "listening to a candidate lights its button")
	var wanted: Card = gs.current_deck.cards[gs.current_deck_index + 2]
	choice.on_action(2, "pick", {"index": 0})
	check(choice.choosing, "only the chooser's pick counts")
	choice.on_action(1, "pick", {"index": 2})
	await get_tree().process_frame
	check(not choice.choosing and gs.server_live_card == wanted and gs.active_peer_id == 2, "the picked card is the one the bot must place")
	check(not is_instance_valid(choice._modal) or not choice._modal.is_inside_tree(), "the picker closes")
	gs.peer_tokens[1] = 0
	choice.on_verdict(false, -1)
	check(gs.peer_tokens[1] == 1, "a wrong placement pays the chooser a token")
	check(choice.revealed.size() == 2, "the verdict reveals the two cards the chooser kept back")
	var banner: Array = choice.decorate_verdict(["T", "S"], {})
	check(str(banner[1]).contains(str(int(choice.revealed[0]["year"]))), "the verdict banner names their years")
	await _stop()


func _check_teams() -> void:
	print("\n[GROUP] A Squadre")
	var mode: TeamsGameMode = GameRules.modes[GameRules.GameModeType.A_SQUADRE]
	check(mode.roster_error(3) != "" and mode.roster_error(5) != "" and mode.roster_error(4) == "", "two equal teams of at least two")
	check(await _start(GameRules.GameModeType.A_SQUADRE, _with_bots(3)), "a match of four starts")
	var teams: TeamsVariant = gs.variant as TeamsVariant
	check(teams.teams == {1: 0, 2: 1, 3: 0, 4: 1}, "seats alternate between the teams")
	check(is_same(gs.peer_timelines[1], gs.peer_timelines[3]) and is_same(gs.peer_timelines[2], gs.peer_timelines[4]) and not is_same(gs.peer_timelines[1], gs.peer_timelines[2]), "each team shares one timeline")
	gs.active_peer_id = 1
	check(not teams.can_bet(3) and teams.can_bet(2) and teams.can_bet(4), "only the other team bets")
	var chat: ChatBox = gs.get_node("%ChatBox") as ChatBox
	check(chat.team_of.is_valid() and int(chat.team_of.call(4)) == 1, "the chat knows the teams")
	var summary: Array = teams.summary()
	check(summary[1] == tr("TM_DRAW"), "two anchors each side: a draw so far")
	gs.active_peer_id = 1
	gs._player_left(2)
	var order: Array = []
	for step: int in 4:
		teams.advance_seat()
		gs.active_peer_id = gs.peer_order[gs.current_turn_seat]
		order.append(gs.active_peer_id)
	check(order == [4, 3, 4, 1], "after a leaver the teams still alternate, each member in turn (%s)" % [order])
	gs._player_left(4)
	check(gs.match_over, "a team with nobody left ends the match")
	await _stop()
