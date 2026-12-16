class_name BettingController
extends Node

## The betting window of the Classic screen (docs/REFACTOR_PLAN.md, Phase 6): placing, moving,
## withdrawing, passing and confirming a bet, the bots' bets, and the rule that closes the window
## early. Both halves live here, together: the `server_*` methods run only on the host and are the
## only place that decides whether a bet is legal; the `client_*` / `broadcast_*` ones only render
## what the host already decided.
##
## A part of `GameScene`, handed the scene in `setup()`. The RPC declarations stay on the scene as
## one-line delegates to the methods below, so the wire protocol (names, modes, paths) is exactly
## what it was; the bet state (`current_bets`, `bet_sequence`, `betting_passed`,
## `betting_confirmed`, `peer_tokens`) is mirrored on every peer and stays on the scene.

var scene: GameScene


func setup(p_scene: GameScene) -> void:
	scene = p_scene


func _tape() -> TapeDrop:
	return scene.get_node("%TapeDrop") as TapeDrop

## Authority: the active player revealed, or the listening time ran out with a card
## down. The placement is final from here and opponents have vote_window_seconds to
## bet, timed by the host's cassette like the listening window so a game pause
## freezes it too.
func server_start_betting() -> void:
	if scene.is_challenging_phase or scene.submitted_placement_slot < 0 or scene.is_turn_transitioning:
		return
	# Playing alone there is nobody to bet, and some variants have no betting: go straight
	# to the verdict.
	if scene.peer_order.size() < 2 or not scene.variant.betting_enabled():
		scene._server_resolve_turn()
		return
	scene.is_challenging_phase = true
	scene.current_bets.clear()
	scene.bet_sequence = 0
	scene.betting_passed.clear()
	scene.betting_confirmed.clear()
	scene.challenge_timer_token += 1
	if multiplayer.has_multiplayer_peer():
		scene.rpc("_client_enter_betting")
	else:
		client_enter_betting()
	# Nobody with tokens left: there is nothing to wait for.
	if server_close_if_done():
		return

	var window: float = GameRules.active_mode.vote_window_seconds
	var expected_turn: int = scene.bot_turn_timer_token
	var expected_challenge: int = scene.challenge_timer_token
	# The bots start thinking when the bets really open, on the tape drop.
	await _tape().wait_for_drop()
	for b_id in scene.bot_players.keys():
		if b_id == scene.active_peer_id:
			continue
		var delay: float = minf((scene.bot_players[b_id] as BotPlayer).get_think_time(), maxf(0.5, window - 1.0))
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if is_instance_valid(scene) and expected_turn == scene.bot_turn_timer_token and expected_challenge == scene.challenge_timer_token and scene.is_challenging_phase and not scene.is_verdict_revealing and not scene.match_over:
				evaluate_bot_bet(b_id)
		)

func client_enter_betting() -> void:
	scene.is_challenging_phase = true
	scene.betting_passed.clear()
	scene.betting_confirmed.clear()
	scene.viewing_peer_id = scene.active_peer_id
	# The track keeps looping while opponents decide; only the countdown restarts, on the tape
	# drop. The stream is reloaded only if the listening timeout already stopped it.
	_tape().load_tape(GameRules.active_mode.vote_window_seconds, "" if AudioDirector.has_stream() else scene.current_track_url, TapeDrop.Kind.PHASE)
	SoundManager.play_chip_clack()
	var stinger: TurnStinger = scene.get_node_or_null("%TurnStinger") as TurnStinger
	if is_instance_valid(stinger):
		# The bettors get the full call; the player who placed only watches it open.
		var watching: bool = scene._local_peer_id() == scene.active_peer_id
		stinger.play_stinger(scene.tr("STINGER_BETTING_TITLE"), scene.tr("STINGER_BETTING_SUB"), TurnStinger.Accent.GOLD, "star_sparkle", "♫", TurnStinger.Tier.SPECTATOR if watching else TurnStinger.Tier.ACTOR)
	scene._update_seats()
	scene._refresh_displayed_timeline()
	scene._sync_mystery_card_visibility()
	if scene._local_peer_id() != scene.active_peer_id and scene.variant.can_bet(scene._local_peer_id()):
		Tutorials.show_tip(&"tip_betting", "TUTORIAL_TIP_BET_TITLE", "TUTORIAL_TIP_BET_BODY", &"elvis_presley", AvatarCatalog.Pose.TURN)

func server_place_bet(peer_id: int, slot_idx: int) -> void:
	if scene._is_remote_client() or not scene._sent_by(peer_id):
		return
	if not scene.is_challenging_phase or peer_id == scene.active_peer_id or slot_idx == scene.submitted_placement_slot or scene.betting_confirmed.has(peer_id):
		return
	if not scene.variant.can_bet(peer_id):
		return
	# A slot index outside the active timeline would take the token for a bet that can
	# never win and never shows on the board.
	if slot_idx < 0 or slot_idx > (scene.peer_timelines.get(scene.active_peer_id, []) as Array).size():
		return
	for b in scene.current_bets:
		if b.get("peer_id", 0) == peer_id or b.get("bet_index", -1) == slot_idx:
			return

	var tokens: int = scene.peer_tokens.get(peer_id, GameRules.active_mode.starting_tokens)
	if tokens < GameRules.active_mode.challenge_cost:
		return

	scene.bet_sequence += 1
	var new_bet: Dictionary = {
		"peer_id": peer_id,
		"bet_index": slot_idx,
		"seq": scene.bet_sequence
	}
	# NOTE: do NOT append to current_bets here. broadcast_bet_placed is call_local,
	# so it is the single writer of current_bets on every peer (server included);
	# appending here as well duplicated each bet, which made the unplace refund
	# loop pay twice for the same wager.
	scene.peer_tokens[peer_id] = max(0, tokens - GameRules.active_mode.challenge_cost)

	if multiplayer.has_multiplayer_peer():
		scene.rpc("_broadcast_bet_placed", new_bet, scene.peer_tokens)
	else:
		broadcast_bet_placed(new_bet, scene.peer_tokens)
	if scene.bot_players.has(peer_id):
		server_confirm_bet(peer_id)
	else:
		server_close_if_done()

func broadcast_bet_placed(bet_data: Dictionary, updated_tokens: Dictionary) -> void:
	if int(bet_data.get("peer_id", 0)) == scene._local_peer_id():
		Progression.emit(ProgressStats.BETS_PLACED)
		Progression.emit(ProgressStats.TOKENS_SPENT, GameRules.active_mode.challenge_cost)
	SoundManager.play_chip_clack()
	scene.current_bets.append(bet_data)
	scene.peer_tokens = updated_tokens

	scene._update_header_stats()
	scene._update_seats()
	scene._refresh_displayed_timeline()
	scene.hud.update_action_bar()

## Moves an existing bet to another free slot. No token changes hands and the bet keeps
## its sequence number, so moving does not cost the priority it already had.
func server_move_bet(peer_id: int, new_slot: int) -> void:
	if scene._is_remote_client() or not scene._sent_by(peer_id):
		return
	if not scene.is_challenging_phase or scene.is_turn_transitioning or scene.is_verdict_revealing or scene.betting_confirmed.has(peer_id):
		return
	if new_slot == scene.submitted_placement_slot or new_slot < 0 or new_slot > (scene.peer_timelines.get(scene.active_peer_id, []) as Array).size():
		return
	var own_index: int = -1
	for index: int in range(scene.current_bets.size()):
		var bet: Dictionary = scene.current_bets[index]
		if bet.get("bet_index", -1) == new_slot:
			return
		if bet.get("peer_id", -1) == peer_id:
			own_index = index
	if own_index < 0:
		return
	scene.current_bets[own_index]["bet_index"] = new_slot
	if multiplayer.has_multiplayer_peer():
		scene.rpc("_client_bets_moved", scene.current_bets)
	else:
		client_bets_moved(scene.current_bets)

func client_bets_moved(updated_bets: Array) -> void:
	scene.current_bets = updated_bets.duplicate(true)
	scene._update_seats()
	scene._refresh_displayed_timeline()
	scene.hud.update_action_bar()

func on_withdraw_pressed() -> void:
	if scene.is_turn_transitioning or scene.is_verdict_revealing or scene.is_awaiting_continue:
		return
	var my_id: int = scene._local_peer_id()
	if my_id == scene.active_peer_id or not scene.is_challenging_phase or scene.betting_confirmed.has(my_id):
		return

	var has_bet: bool = false
	for b in scene.current_bets:
		if b.get("peer_id", 0) == my_id:
			has_bet = true
			break
	if not has_bet:
		return

	SoundManager.play_chip_clack()
	if scene._is_remote_client():
		scene.rpc_id(1, "_server_withdraw_bet", my_id)
	else:
		server_withdraw_bet(my_id)

func server_withdraw_bet(peer_id: int) -> void:
	if scene._is_remote_client() or not scene._sent_by(peer_id):
		return
	if peer_id == scene.active_peer_id or not scene.is_challenging_phase or scene.is_turn_transitioning or scene.is_verdict_revealing or scene.betting_confirmed.has(peer_id):
		return

	var bet_found: bool = false
	var remaining_bets: Array = []
	for b in scene.current_bets:
		var b_pid: int = b.get("peer_id", 0)
		if b_pid == peer_id:
			bet_found = true
			_refund(peer_id)
		else:
			remaining_bets.append(b)

	if not bet_found:
		return

	scene.current_bets = remaining_bets

	if multiplayer.has_multiplayer_peer():
		scene.rpc("_client_withdraw_bet", peer_id, scene.current_bets, scene.peer_tokens)
	else:
		client_withdraw_bet(peer_id, scene.current_bets, scene.peer_tokens)

## Server: gives one bet's token back, never above the cap.
func _refund(peer_id: int) -> void:
	var cur_tok: int = scene.peer_tokens.get(peer_id, GameRules.active_mode.starting_tokens)
	scene.peer_tokens[peer_id] = min(GameRules.active_mode.max_tokens, cur_tok + GameRules.active_mode.challenge_cost)

## Server: the turn was voided (the active player left), so every bet on it is paid back. The
## bets themselves go with the next turn's start.
func server_refund_bets() -> void:
	if scene._is_remote_client() or scene.current_bets.is_empty():
		return
	for b in scene.current_bets:
		_refund(int(b.get("peer_id", 0)))
	scene.current_bets.clear()
	if multiplayer.has_multiplayer_peer():
		scene.rpc("_sync_tokens", scene.peer_tokens)
	else:
		scene._sync_tokens(scene.peer_tokens)

func client_withdraw_bet(_withdrawn_peer_id: int, updated_bets: Array, updated_tokens: Dictionary) -> void:
	scene.current_bets = updated_bets
	scene.peer_tokens = updated_tokens

	SoundManager.play_chip_clack()

	scene._update_header_stats()
	scene._update_seats()
	scene._refresh_displayed_timeline()
	scene.hud.update_action_bar()
	scene.hud.update_reveal_affordances()

## Bot AI Challenge & Bet Handling
func evaluate_bot_bet(b_id: int) -> void:
	var bot: BotPlayer = scene.bot_players.get(b_id)
	if bot == null or scene.server_live_card == null or not scene.variant.can_bet(b_id):
		return
	var b_tokens: int = scene.peer_tokens.get(b_id, GameRules.active_mode.starting_tokens)
	# A free bet risks nothing, so the bot's token reserve must not hold it back.
	if GameRules.active_mode.challenge_cost <= 0:
		b_tokens = maxi(b_tokens, bot.profile.token_safety_reserve + 1) if bot.profile != null else b_tokens
	var active_timeline: Array = scene.peer_timelines.get(scene.active_peer_id, [])
	var bet_dec: Dictionary = bot.decide_challenge(active_timeline, scene.server_live_card.year, b_tokens)
	if not bet_dec.is_empty():
		var bet_slot: int = bet_dec.get("bet_index", -1)
		if bet_slot >= 0 and bet_slot != scene.submitted_placement_slot:
			# Verify no existing bet on that slot
			var slot_taken: bool = false
			for b in scene.current_bets:
				if b.get("bet_index", -1) == bet_slot:
					slot_taken = true
					break
			if not slot_taken:
				server_place_bet(b_id, bet_slot)
	# A bot that decided not to bet says so, so the window can close early.
	if scene._bet_slot_of(b_id) < 0:
		server_pass_bet(b_id)

## NON SCOMMETTO: an opponent who could bet declares they will not.
func on_pass_pressed() -> void:
	if not can_pass():
		return
	SoundManager.play_chip_clack()
	var my_id: int = scene._local_peer_id()
	if scene._is_remote_client():
		scene.rpc_id(1, "_server_pass_bet", my_id)
	else:
		server_pass_bet(my_id)

func can_pass() -> bool:
	var my_id: int = scene._local_peer_id()
	return my_id != scene.active_peer_id and scene.is_challenging_phase and not scene.is_turn_transitioning \
		and not scene.is_verdict_revealing and scene._bet_slot_of(my_id) < 0 and not scene.betting_passed.has(my_id) \
		and not scene.betting_confirmed.has(my_id) and scene.variant.can_bet(my_id) \
		and scene.peer_tokens.get(my_id, GameRules.active_mode.starting_tokens) >= GameRules.active_mode.challenge_cost

func server_pass_bet(peer_id: int) -> void:
	if scene._is_remote_client() or not scene._sent_by(peer_id):
		return
	if not scene.is_challenging_phase or scene.is_turn_transitioning or peer_id == scene.active_peer_id:
		return
	if scene.betting_passed.has(peer_id) or scene.betting_confirmed.has(peer_id) or scene._bet_slot_of(peer_id) >= 0:
		return
	scene.betting_passed.append(peer_id)
	if multiplayer.has_multiplayer_peer():
		scene.rpc("_client_bet_passed", scene.betting_passed)
	else:
		client_bet_passed(scene.betting_passed)
	server_close_if_done()

func client_bet_passed(passed: Array) -> void:
	scene.betting_passed = passed.duplicate()
	scene.hud.update_action_bar()

func on_confirm_pressed() -> void:
	if not can_confirm():
		return
	SoundManager.play_chip_clack()
	var my_id: int = scene._local_peer_id()
	if scene._is_remote_client():
		scene.rpc_id(1, "_server_confirm_bet", my_id)
	else:
		server_confirm_bet(my_id)

func can_confirm() -> bool:
	var my_id: int = scene._local_peer_id()
	return my_id != scene.active_peer_id and scene.is_challenging_phase and not scene.is_turn_transitioning \
		and not scene.is_verdict_revealing and not scene.is_awaiting_continue \
		and scene._bet_slot_of(my_id) >= 0 and not scene.betting_confirmed.has(my_id)

func server_confirm_bet(peer_id: int) -> void:
	if scene._is_remote_client() or not scene._sent_by(peer_id):
		return
	if not scene.is_challenging_phase or scene.is_turn_transitioning or peer_id == scene.active_peer_id:
		return
	if scene.betting_confirmed.has(peer_id) or scene._bet_slot_of(peer_id) < 0:
		return
	scene.betting_confirmed.append(peer_id)
	if multiplayer.has_multiplayer_peer():
		scene.rpc("_client_bet_confirmed", scene.betting_confirmed)
	else:
		client_bet_confirmed(scene.betting_confirmed)
	server_close_if_done()

func client_bet_confirmed(confirmed: Array) -> void:
	scene.betting_confirmed = confirmed.duplicate()
	scene.hud.update_action_bar()
	scene.hud.update_phase_banner()
	scene._update_seats()

## Authority: closes the betting window early once every opponent has confirmed their bet, passed or
## has no tokens to bet with, or once all available betting slots are occupied by confirmed bets.
## A bet placed but not confirmed is still being decided: it may move or be withdrawn, even when
## it spent its owner's last token. Returns true when it resolved the turn.
func server_close_if_done() -> bool:
	if not scene.is_challenging_phase or scene.is_turn_transitioning:
		return false
	if all_slots_occupied() and all_bets_confirmed():
		scene._server_resolve_turn()
		return true
	for pid: int in scene.peer_order:
		if pid == scene.active_peer_id or scene.betting_passed.has(pid) or scene.betting_confirmed.has(pid) or not scene.variant.can_bet(pid):
			continue
		if scene._bet_slot_of(pid) >= 0:
			return false
		if scene.peer_tokens.get(pid, GameRules.active_mode.starting_tokens) >= GameRules.active_mode.challenge_cost:
			return false
	scene._server_resolve_turn()
	return true

## Returns true if every bet currently on the board has been confirmed.
func all_bets_confirmed() -> bool:
	if scene.current_bets.is_empty():
		return false
	for b in scene.current_bets:
		var pid: int = int(b.get("peer_id", -1))
		if pid >= 0 and not scene.betting_confirmed.has(pid):
			return false
	return true

## Returns true if all slots available for betting on the active timeline are occupied.
func all_slots_occupied() -> bool:
	var active_timeline: Array = scene.peer_timelines.get(scene.active_peer_id, []) as Array
	var total_slots: int = active_timeline.size() + 1
	if total_slots <= 1 and scene.submitted_placement_slot >= 0:
		return true

	var bet_indices: Dictionary = {}
	for b in scene.current_bets:
		var idx: int = int(b.get("bet_index", -1))
		if idx >= 0:
			bet_indices[idx] = true

	for slot_idx: int in range(total_slots):
		if slot_idx == scene.submitted_placement_slot:
			continue
		if not bet_indices.has(slot_idx):
			return false
	return true
