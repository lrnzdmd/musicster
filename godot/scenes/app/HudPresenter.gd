class_name HudPresenter
extends Node

## What the Classic screen tells the player (docs/REFACTOR_PLAN.md, Phase 6): the phase banner,
## the action bar with its tooltips and "why is this greyed out" reason, the hint, the big clock
## and what the verdict says about the player's title/artist claim.
##
## A part of `GameScene`, handed the scene in `setup()`. It only READS the turn state and writes
## to Controls; it decides nothing. The scene calls `update_action_bar()` whenever the state
## changes. The clock itself is `MatchClock`, shared with the other modes.

## The flat coin that closes the price of an action button.
const COIN_ICON: Texture2D = preload("res://assets/textures/ui/coin.svg")

var scene: GameScene
## Why an action button is greyed out ("SERVONO 3 GETTONI"), shown under the action bar.
var action_reason_text: String = ""
var _last_announced_turn: int = -1
## The verdict's word on the claim, kept until the verdict banner lands (`announce_claim`).
var _claim_announcement: Array = []
## The revealed card's year, for the bets list's outcome (`update_bet_ledger`).
var _verdict_year: int = 0
## The turn whose bets opened: the list stays up until the next turn, bets or not.
var _ledger_turn: int = -1


func setup(p_scene: GameScene) -> void:
	scene = p_scene
	_bind_cost_preview(scene.skip_btn, &"skip_cost")
	_bind_cost_preview(scene.trade_btn, &"trade_cost")


## Hovering a paid action previews its price on the wallet. `cost_field` is the
## `GameMode` property read on hover, so a rules change between turns is honoured.
func _bind_cost_preview(button: BaseButton, cost_field: StringName) -> void:
	if button == null:
		return
	button.mouse_entered.connect(func() -> void:
		var wallet: TokenWallet = _wallet()
		if wallet != null and not button.disabled:
			wallet.preview_spend(int(GameRules.active_mode.get(cost_field)))
	)
	button.mouse_exited.connect(func() -> void:
		var wallet: TokenWallet = _wallet()
		if wallet != null:
			wallet.clear_preview()
	)


func _wallet() -> TokenWallet:
	return scene.cassette_player.wallet if scene.cassette_player != null else null

## The reveal lives on the RIVELA button and on a click of the placed card; the button
## becomes CONTINUA once the verdict is on screen, and only for whoever may confirm it.
func update_reveal_affordances() -> void:
	if scene.is_awaiting_continue:
		var can_continue: bool = scene._can_continue()
		scene.reveal_btn.visible = can_continue
		scene.reveal_btn.text = tr("BTN_CONTINUE")
		scene.reveal_btn.tooltip_text = tip([tr("BTN_CONTINUE"), tr("TIP_COST_FREE"), tr("GS_TIP_CONTINUE_EFFECT")])
		set_button_state(scene.reveal_btn, can_continue)
		return
	scene.reveal_btn.text = tr("BTN_REVEAL")
	var can_reveal: bool = scene._can_reveal()
	scene.reveal_btn.visible = can_reveal
	sync_flip_hints()
	if not can_reveal:
		return
	set_button_state(scene.reveal_btn, true)
	scene.reveal_btn.tooltip_text = tip([tr("BTN_REVEAL"), tr("TIP_COST_FREE"), tr("GS_TIP_REVEAL_EFFECT")])


## "Click to flip" only where a click really reveals: on the placed card of the
## player who may reveal it. The stage card is never clickable.
func sync_flip_hints() -> void:
	scene.mystery_card.set_flip_hint_visible(false)
	var placed: CardUI = scene.timeline_view.get_placed_card_node()
	if placed:
		placed.set_flip_hint_visible(scene._can_reveal())


## Banner, seats, hint and action-bar texts. Every value is read from the same
## booleans the rest of the scene uses.
func update_hud() -> void:
	if scene.phase_banner == null:
		return
	var my_id: int = scene._local_peer_id()
	update_phase_banner()
	scene._update_seats()
	update_action_hint()
	var wallet: TokenWallet = _wallet()
	if wallet != null and GameRules.active_mode != null:
		var my_tokens: int = int(scene.peer_tokens.get(my_id, GameRules.active_mode.starting_tokens))
		wallet.set_tokens(my_tokens, GameRules.active_mode.max_tokens)

	var target: int = GameRules.active_mode.timeline_length
	var my_board: Array = scene.peer_timelines.get(my_id, [])
	var trade_locked: bool = my_board.size() + 1 >= target
	scene.trade_btn.text = tr("GS_TRADE_LOCKED") if trade_locked else tr("BTN_TRADE") % GameRules.active_mode.trade_cost
	scene.skip_btn.text = tr("BTN_SKIP") % GameRules.active_mode.skip_cost
	# PRO / EXPERT: naming keeps the card, it pays nothing.
	var naming_required: bool = scene.variant != null and scene.variant.naming_required()
	scene.guess_btn.text = tr("BTN_NAME_TO_KEEP") if naming_required else tr("BTN_GUESS") % GameRules.active_mode.naming_reward_tokens
	# The price ends in the flat coin, drawn as the button's icon (a text glyph would be an emoji).
	scene.trade_btn.icon = null if trade_locked else COIN_ICON
	scene.skip_btn.icon = COIN_ICON
	scene.guess_btn.icon = null if naming_required else COIN_ICON
	update_bet_ledger()


## The bets list beside the table (`BetLedgerPanel`): up from the moment the bets open until the
## next turn, for everybody, the player on turn included: a window that closed at once (everybody
## passed, nobody had tokens) still says so through the verdict. Called with the HUD and the action
## bar, which every bet change, the verdict and a new turn already refresh.
func update_bet_ledger() -> void:
	var ledger: BetLedgerPanel = scene.get_node_or_null("%BetLedger") as BetLedgerPanel
	if ledger == null:
		return
	if scene.is_challenging_phase:
		_ledger_turn = scene.turn_number
	var up: bool = scene.has_turn_started and not scene.match_over and scene.variant != null \
		and scene.variant.betting_enabled() and scene.peer_order.size() > 1 \
		and (scene.is_challenging_phase or _ledger_turn == scene.turn_number)
	if not up:
		ledger.hide_ledger()
		return
	var outcome: bool = scene.is_verdict_shown and not scene.is_challenging_phase
	var board: Array = scene.peer_timelines.get(scene.active_peer_id, [])
	var bets: Array = scene.current_bets.duplicate()
	bets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("seq", 0)) < int(b.get("seq", 0)))
	var winner: int = _winning_bettor(board, bets) if outcome else 0
	var entries: Array = []
	for bet: Dictionary in bets:
		var pid: int = int(bet.get("peer_id", 0))
		var slot: int = int(bet.get("bet_index", -1))
		var state: BetLedgerRow.State = BetLedgerRow.State.DECIDING
		var status: String = tr("BET_STATE_DECIDING")
		if outcome:
			if pid == winner:
				state = BetLedgerRow.State.WON
				status = tr("BET_STATE_STOLE") if scene.variant.bets_steal() else tr("BET_STATE_POINT")
			elif winner != 0 and _bet_is_right(board, slot):
				state = BetLedgerRow.State.RIGHT_LATE
				status = tr("BET_STATE_LATE")
			else:
				state = BetLedgerRow.State.MISSED
				status = tr("BET_STATE_MISSED")
		elif scene.betting_confirmed.has(pid):
			state = BetLedgerRow.State.CONFIRMED
			status = tr("BET_STATE_CONFIRMED")
		entries.append({"peer": pid, "name": scene._name_of(pid), "color": NetworkManager.player_color(pid), "avatar": Avatars.def_for_peer(pid),
			"seq": int(bet.get("seq", 0)), "where": "" if outcome else _bet_where(board, slot),
			"status": status, "state": state})
	var hint: String = tr("BET_LEDGER_HINT_STEAL") if scene.variant.bets_steal() else tr("BET_LEDGER_HINT_POINT")
	var empty: String = tr("BET_LEDGER_EMPTY") if scene.is_challenging_phase else tr("BET_LEDGER_NONE")
	ledger.show_bets(entries, _bet_others(), hint, empty)


## Who the bets made win: the thief the verdict named (Classic), or, where bets score a point
## instead (Timeline Condivisa), the first right bet on a wrong placement. 0 = nobody.
func _winning_bettor(board: Array, bets: Array) -> int:
	if scene.variant.bets_steal():
		return scene.verdict_winner_peer if scene.verdict_is_valid and scene.verdict_winner_peer != scene.active_peer_id else 0
	if scene.verdict_is_valid:
		return 0
	for bet: Dictionary in bets:
		if _bet_is_right(board, int(bet.get("bet_index", -1))):
			return int(bet.get("peer_id", 0))
	return 0


## A wrong placement leaves the board as it was, so a bet's slot can be checked against it.
func _bet_is_right(board: Array, slot: int) -> bool:
	return _verdict_year > 0 and GameRules.is_placement_valid(board, _verdict_year, slot)


## Where a bet sits, by the years around its slot: "prima del 1972", "tra il 1972 e il 1983".
func _bet_where(board: Array, slot: int) -> String:
	if board.is_empty() or slot < 0 or slot > board.size():
		return ""
	if slot == 0:
		return tr("BET_WHERE_BEFORE") % (board[0] as PlacedCard).year
	if slot == board.size():
		return tr("BET_WHERE_AFTER") % (board[slot - 1] as PlacedCard).year
	return tr("BET_WHERE_BETWEEN") % [(board[slot - 1] as PlacedCard).year, (board[slot] as PlacedCard).year]


## The opponents without a bet, in one quiet line: who passes, who has no tokens, who is thinking.
func _bet_others() -> String:
	var parts: PackedStringArray = []
	for pid: int in scene.peer_order:
		if pid == scene.active_peer_id or not scene.variant.can_bet(pid) or scene._bet_slot_of(pid) >= 0:
			continue
		var key: String = "BET_OTHER_THINKING" if scene.is_challenging_phase else "BET_OTHER_NO_BET"
		if scene.betting_passed.has(pid):
			key = "BET_OTHER_PASSED"
		elif int(scene.peer_tokens.get(pid, GameRules.active_mode.starting_tokens)) < GameRules.active_mode.challenge_cost:
			key = "BET_OTHER_BROKE"
		parts.append(tr(key) % scene._name_of(pid))
	return "  ·  ".join(parts)


## The one place that tells everyone what is happening and what to do.
func update_phase_banner() -> void:
	# A step of the variant (a chooser picking the card) speaks before the turn has a say.
	var override: Array = scene.variant.banner_state() if scene.variant != null and not scene.match_over else []
	if not override.is_empty():
		scene.phase_banner.hide_countdown()
		scene.phase_banner.show_phase(override[0], override[1], override[2])
		return
	if not scene.has_turn_started or scene.match_over:
		scene.phase_banner.hide_banner()
		return
	if scene.is_turn_transitioning or scene.is_awaiting_continue:
		scene.phase_banner.hide_countdown()
		if scene.is_verdict_shown:
			scene.phase_banner.show_phase(scene.verdict_title, scene.verdict_subtitle, scene.verdict_accent)
		else:
			scene.phase_banner.show_phase(tr("PB_REVEAL"), tr("PB_REVEAL_SUB"), PhaseBanner.Accent.GOLD)
		return
	var my_id: int = scene._local_peer_id()
	var is_my_turn: bool = my_id == scene.active_peer_id
	var active_name: String = scene.last_turn_name.to_upper()
	if scene.is_challenging_phase:
		scene.phase_banner.show_phase(tr("PB_BETTING"), betting_subtitle(my_id), PhaseBanner.Accent.GOLD)
		return
	scene.phase_banner.hide_countdown()
	if scene.is_naming_paused:
		var cap: int = int(NamingController.cap_seconds())
		if is_my_turn:
			scene.phase_banner.show_phase(tr("PB_GUESSING_ME"), tr("PB_GUESSING_ME_SUB") % cap, PhaseBanner.Accent.PURPLE)
		else:
			scene.phase_banner.show_phase(tr("PB_GUESSING") % active_name, tr("PB_GUESSING_SUB") % cap, PhaseBanner.Accent.PURPLE)
		return
	var has_placed: bool = scene.submitted_placement_slot >= 0
	if scene.turn_sequence != _last_announced_turn and not scene.is_turn_transitioning and not scene.is_awaiting_continue and not scene.is_challenging_phase and not scene.is_naming_paused and not has_placed:
		_last_announced_turn = scene.turn_sequence
		var stinger: TurnStinger = scene.get_node_or_null("%TurnStinger") as TurnStinger
		if is_instance_valid(stinger):
			stinger.play_turn(is_my_turn, active_name, "", scene.seats_row.seat_for(scene.active_peer_id))
	if is_my_turn:
		if has_placed:
			scene.phase_banner.show_phase(tr("PB_PLACED_ME"), tr("PB_PLACED_ME_SUB"), PhaseBanner.Accent.CYAN)
		else:
			scene.phase_banner.show_phase(tr("PB_MY_TURN"), tr("PB_MY_TURN_SUB"), PhaseBanner.Accent.CYAN)
		return
	if has_placed:
		scene.phase_banner.show_phase(tr("PB_PLACED") % active_name, tr("PB_PLACED_SUB"), PhaseBanner.Accent.CYAN)
	else:
		scene.phase_banner.show_phase(tr("PB_LISTENING") % active_name, tr("PB_LISTENING_SUB"), PhaseBanner.Accent.CYAN)


## The banner for the verdict. The wording depends on who is looking: the thief reads
## "you stole it", the others read who stole it. `is_purchase`: a card bought with tokens.
## `named`: which parts of the active player's claim were right, empty when there was none.
func compose_verdict(card_dict: Dictionary, is_timeout: bool, naming_reward: bool, is_purchase: bool, named: Dictionary = {}) -> void:
	var my_id: int = scene._local_peer_id()
	var active_name: String = scene.last_turn_name.to_upper()
	var is_mine: bool = scene.active_peer_id == my_id
	_verdict_year = int(card_dict.get("year", 0))
	scene.verdict_subtitle = tr("PB_VERDICT_SUB") % [int(card_dict.get("year", 0)), str(card_dict.get("title", "")), str(card_dict.get("artist", ""))]
	_claim_announcement = [] if is_purchase or not bool(named.get("claimed", false)) else claim_announcement(named, is_mine)
	if naming_reward:
		scene.verdict_subtitle += tr("PB_VERDICT_NAMING")
	var title: String
	var accent: PhaseBanner.Accent
	if is_purchase:
		title = tr("PB_BOUGHT_ME") if is_mine else tr("PB_BOUGHT") % active_name
		accent = PhaseBanner.Accent.CYAN
	elif is_timeout:
		title = tr("PB_TIMEOUT")
		accent = PhaseBanner.Accent.GOLD
	elif not scene.verdict_is_valid:
		title = tr("PB_WRONG_ME") if is_mine else tr("PB_WRONG") % active_name
		accent = PhaseBanner.Accent.KO
	elif scene.verdict_winner_peer == scene.active_peer_id:
		title = tr("PB_RIGHT_ME") if is_mine else tr("PB_RIGHT") % active_name
		accent = PhaseBanner.Accent.OK
	elif scene.verdict_winner_peer == my_id:
		title = tr("PB_STOLEN_ME")
		accent = PhaseBanner.Accent.OK
	else:
		title = tr("PB_STOLEN") % scene._name_of(scene.verdict_winner_peer).to_upper()
		accent = PhaseBanner.Accent.KO
	# A variant may say more (a right card left unnamed, the cards the chooser did not give).
	var banner: Array = scene.variant.decorate_verdict([title, scene.verdict_subtitle], card_dict) if not is_purchase else [title, scene.verdict_subtitle]
	scene.verdict_title = banner[0]
	scene.verdict_subtitle = banner[1]
	scene.verdict_accent = accent



## The seats' characters react to the verdict: a right card cheers; a wrong one leaves its player
## sad; a theft cheers the thief and saddens the player robbed. `winner` is the peer who keeps the
## card (-1 when nobody does).
func react_to_verdict(is_valid: bool, winner: int) -> void:
	var active: PlayerSeat = scene.seats_row.seat_for(scene.active_peer_id)
	if not is_valid:
		if active != null:
			active.react(AvatarCatalog.Pose.SAD)
		return
	if winner != scene.active_peer_id:
		var thief: PlayerSeat = scene.seats_row.seat_for(winner)
		if thief != null:
			thief.react(AvatarCatalog.Pose.CHEER)
		if active != null:
			active.react(AvatarCatalog.Pose.SAD)
		return
	if active != null:
		active.react(AvatarCatalog.Pose.CHEER)

## What the verdict says about the claim, as the arguments of a spectator `TurnStinger`
## ([title, subtitle, accent, sound cue]): which of title and artist (and the year, where the
## variant asks for it) were right, and what was typed, so a wrong answer shows what was written.
func claim_announcement(named: Dictionary, is_mine: bool) -> Array:
	var title_ok: bool = bool(named.get("title", false))
	var artist_ok: bool = bool(named.get("artist", false))
	var title: String
	var accent: TurnStinger.Accent = TurnStinger.Accent.GOLD
	var cue: String = ""
	if title_ok and artist_ok:
		title = tr("PB_CLAIM_BOTH")
		accent = TurnStinger.Accent.OK
		cue = "star_sparkle"
	elif title_ok:
		title = tr("PB_CLAIM_TITLE_ONLY")
	elif artist_ok:
		title = tr("PB_CLAIM_ARTIST_ONLY")
	else:
		title = tr("PB_CLAIM_NONE")
		accent = TurnStinger.Accent.KO
	if scene.variant != null and scene.variant.naming_asks_year():
		title += ", " + tr("PB_CLAIM_YEAR_OK" if bool(named.get("year", false)) else "PB_CLAIM_YEAR_KO")
	var typed: PackedStringArray = []
	for key: String in ["typed_title", "typed_artist"]:
		var text: String = str(named.get(key, ""))
		if not text.is_empty():
			typed.append("\"%s\"" % text)
	if int(named.get("typed_year", 0)) > 0:
		typed.append(str(int(named["typed_year"])))
	var whose: String = tr("PB_CLAIM_ME") if is_mine else tr("PB_CLAIM_OTHER") % scene.last_turn_name
	return [title, "%s: %s" % [whose, " · ".join(typed)], accent, cue]


## The claim outcome of the verdict being shown, at the seat of the player who made the claim. The
## scene calls it when the verdict banner lands; it says nothing when there was no claim.
func announce_claim() -> void:
	var stinger: TurnStinger = scene.get_node_or_null("%TurnStinger") as TurnStinger
	if _claim_announcement.is_empty() or not is_instance_valid(stinger):
		return
	stinger.play_stinger(_claim_announcement[0], _claim_announcement[1], _claim_announcement[2], _claim_announcement[3], "♪", TurnStinger.Tier.SPECTATOR, scene.seats_row.seat_for(scene.active_peer_id))
	_claim_announcement = []


func betting_subtitle(my_id: int) -> String:
	if my_id == scene.active_peer_id:
		return tr("PB_BETTING_ME_SUB")
	if scene.betting_confirmed.has(my_id):
		return tr("PB_BETTING_CONFIRMED_SUB")
	if scene._bet_slot_of(my_id) >= 0:
		return tr("PB_BETTING_DONE_SUB")
	if scene.betting_passed.has(my_id):
		return tr("PB_BETTING_PASSED_SUB")
	var variant_line: String = scene.variant.betting_subtitle(my_id)
	if not variant_line.is_empty():
		return variant_line
	if scene.peer_tokens.get(my_id, GameRules.active_mode.starting_tokens) < GameRules.active_mode.challenge_cost:
		return tr("PB_BETTING_BROKE_SUB")
	return tr("PB_BETTING_SUB") % scene.last_turn_name


## When the action bar is empty, say why: whose move it is, or how to bet.
func update_action_hint() -> void:
	if scene.action_hint == null:
		return
	var has_button: bool = false
	for button: Button in [scene.guess_btn, scene.skip_btn, scene.trade_btn, scene.recall_btn, scene.withdraw_bet_btn, scene.pass_bet_btn, scene.confirm_bet_btn, scene.reveal_btn]:
		if button != null and button.visible:
			has_button = true
	var text: String = ""
	var my_id: int = scene._local_peer_id()
	if has_button or not scene.has_turn_started or scene.match_over:
		text = ""
	elif scene.is_awaiting_continue:
		text = tr("HINT_WAIT_CONTINUE") % scene.last_turn_name
	elif scene.is_challenging_phase and my_id != scene.active_peer_id and scene._bet_slot_of(my_id) < 0 and not scene.betting_passed.has(my_id) and scene.variant.can_bet(my_id) and scene.peer_tokens.get(my_id, GameRules.active_mode.starting_tokens) >= GameRules.active_mode.challenge_cost:
		text = tr("HINT_BET")
	elif not scene.is_challenging_phase and not scene.is_turn_transitioning and my_id != scene.active_peer_id:
		text = tr("HINT_WAIT_REVEAL") % scene.last_turn_name
	scene.action_hint.text = text
	scene.action_hint.visible = not text.is_empty()
	if scene.action_reason != null:
		scene.action_reason.text = action_reason_text
		scene.action_reason.visible = not action_reason_text.is_empty()


## The big clock in the top bar, and the countdown inside the banner while betting.
## Driven every frame from the cassette, which is the turn clock.
func update_clock() -> void:
	if scene.turn_clock == null or scene.cassette_player == null:
		return
	# A variant with its own clock (Contro il Tempo's session) shows it instead.
	var override: Array = scene.variant.clock_state() if scene.variant != null else []
	if not override.is_empty():
		scene.match_clock.show_state(override[0], override[1], override[2], override[3])
		return
	var mode: TurnClock.Mode = TurnClock.Mode.LISTENING
	var caption: String = tr("CLOCK_TIME")
	if not scene.has_turn_started or scene.match_over or scene.is_turn_transitioning or scene.is_awaiting_continue:
		mode = TurnClock.Mode.IDLE
		caption = ""
	elif scene.pause_sync.is_paused():
		mode = TurnClock.Mode.PAUSED
		caption = tr("CLOCK_PAUSED")
	elif scene.is_naming_paused:
		# The listening clock is frozen; what runs is the naming pause, capped.
		scene.match_clock.show_state(TurnClock.Mode.LISTENING, tr("CLOCK_NAMING"), scene.naming.seconds_left, NamingController.cap_seconds())
		return
	elif scene.is_challenging_phase:
		mode = TurnClock.Mode.BETTING
		caption = tr("CLOCK_BETTING")
	var max_duration: float = 120.0
	if mode == TurnClock.Mode.BETTING:
		max_duration = float(GameRules.active_mode.vote_window_seconds) if GameRules and GameRules.active_mode else 10.0
	elif mode == TurnClock.Mode.LISTENING:
		max_duration = float(GameRules.active_mode.listening_timeout_seconds) if GameRules and GameRules.active_mode else 120.0

	scene.match_clock.show_state(mode, caption, scene.cassette_player.time_left, max_duration)
	if mode == TurnClock.Mode.BETTING:
		scene.phase_banner.set_countdown(int(ceil(scene.cassette_player.time_left)))


## Updates action button enabled states, Balatro visual dimming and Italian tooltip explanations.
func update_action_bar() -> void:
	if not is_inside_tree() or scene.guess_btn == null or scene.skip_btn == null or scene.trade_btn == null or scene.recall_btn == null:
		return
	update_bet_ledger()

	var my_id: int = scene._local_peer_id()
	var is_my_turn: bool = (my_id == scene.active_peer_id)
	var can_act: bool = is_my_turn and not scene.is_challenging_phase and not scene.is_turn_transitioning

	# Legacy action-bar visibility: buttons only on your turn; SALTA/SCAMBIA hide
	# while the challenge phase is open and RIPRENDI CARTA shows in their place.
	var show_actions: bool = is_my_turn and not scene.is_turn_transitioning
	var has_placed: bool = scene.submitted_placement_slot >= 0
	var show_recall: bool = show_actions and not scene.is_challenging_phase and has_placed
	scene.guess_btn.visible = show_actions and not scene.is_challenging_phase
	# With a card down RIPRENDI CARTA takes the place of SALTA/SCAMBIA.
	scene.skip_btn.visible = show_actions and not scene.is_challenging_phase and not has_placed
	# A variant where a bought card scores nothing (or saves nothing) has no SCAMBIA.
	scene.trade_btn.visible = show_actions and not scene.is_challenging_phase and not has_placed and scene.variant.allows_trade()
	scene.recall_btn.visible = show_recall

	var my_tokens: int = scene.peer_tokens.get(my_id, GameRules.active_mode.starting_tokens)
	var my_cards: Array = scene.peer_timelines.get(my_id, [])
	var current_cards_count: int = my_cards.size()
	var target_cards_count: int = GameRules.active_mode.timeline_length
	# Enforce Trade Rule: disabled if player already has 9 cards (score + 1 >= timeline_length, the 10th card cannot be bought)
	var is_at_trade_limit: bool = (current_cards_count + 1 >= target_cards_count)

	var skip_cost: int = GameRules.active_mode.skip_cost
	var trade_cost: int = GameRules.active_mode.trade_cost

	# A greyed-out button must say why: here the only reason a player can fix is the price.
	action_reason_text = ""
	if can_act and not has_placed:
		if my_tokens < skip_cost:
			action_reason_text = tr("HINT_NEED_TOKENS_ALL")
		elif my_tokens < trade_cost and not is_at_trade_limit:
			action_reason_text = tr("HINT_NEED_TOKENS") % [trade_cost, my_tokens]

	# 1. INDOVINA BRANO (+1)
	var guess_enabled: bool = can_act and scene.naming.can_open()
	set_button_state(scene.guess_btn, guess_enabled)
	# PRO / EXPERT: naming is what keeps the card, so the tooltip says that instead of the bonus.
	var required: bool = scene.variant != null and scene.variant.naming_required()
	var guess_title: String = tr("GS_TIP_NAME_TITLE" if required else "GS_TIP_GUESS_TITLE")
	var guess_effect: String = tr("GS_TIP_NAME_EFFECT" if required else "GS_TIP_GUESS_EFFECT")
	var guess_reason: String = ""
	if not is_my_turn:
		guess_reason = tr("GS_ST_ONLY_YOUR_TURN")
	elif scene.is_challenging_phase:
		guess_reason = tr("GS_ST_NOT_CHALLENGE")
	elif scene.is_turn_transitioning:
		guess_reason = tr("GS_ST_WAIT_NEXT")
	elif scene.naming.seconds_left <= 0.0:
		guess_reason = tr("GS_ST_NAMING_SPENT") % int(NamingController.cap_seconds())
	if guess_reason.is_empty():
		scene.guess_btn.tooltip_text = tip([guess_title, tr("TIP_COST_FREE"), guess_effect if required else tr("GS_TIP_GUESS_EFFECT_ACTIVE")])
	else:
		scene.guess_btn.tooltip_text = tip([guess_title, tr("TIP_COST_FREE"), guess_effect, guess_reason])

	# 2. SALTA (1 GETTONE)
	var skip_enabled: bool = can_act and (my_tokens >= skip_cost)
	set_button_state(scene.skip_btn, skip_enabled)
	if not is_my_turn:
		scene.skip_btn.tooltip_text = tip([tr("GS_TIP_SKIP_TITLE") % skip_cost, tr("TIP_COST_TOKEN") % skip_cost, tr("GS_TIP_SKIP_EFFECT"), tr("GS_ST_ONLY_YOUR_TURN")])
	elif scene.is_challenging_phase:
		scene.skip_btn.tooltip_text = tip([tr("GS_TIP_SKIP_TITLE") % skip_cost, tr("TIP_COST_TOKEN") % skip_cost, tr("GS_TIP_SKIP_EFFECT"), tr("GS_ST_NOT_CHALLENGE")])
	elif scene.is_turn_transitioning:
		scene.skip_btn.tooltip_text = tip([tr("GS_TIP_SKIP_TITLE") % skip_cost, tr("TIP_COST_TOKEN") % skip_cost, tr("GS_TIP_SKIP_EFFECT"), tr("GS_ST_WAIT_NEXT")])
	elif my_tokens < skip_cost:
		scene.skip_btn.tooltip_text = tip([tr("GS_TIP_SKIP_TITLE") % skip_cost, tr("TIP_COST_TOKEN") % skip_cost, tr("GS_TIP_SKIP_EFFECT"), tr("GS_ST_NO_TOKENS") % [my_tokens, skip_cost]])
	else:
		scene.skip_btn.tooltip_text = tip([tr("GS_TIP_SKIP_TITLE") % skip_cost, tr("TIP_COST_TOKEN") % skip_cost, tr("GS_TIP_SKIP_EFFECT_ACTIVE")])

	# 3. SCAMBIA (3 GETTONI)
	var trade_enabled: bool = can_act and (my_tokens >= trade_cost) and not is_at_trade_limit
	set_button_state(scene.trade_btn, trade_enabled)
	if not is_my_turn:
		scene.trade_btn.tooltip_text = tip([tr("GS_TIP_TRADE_TITLE") % trade_cost, tr("TIP_COST_TOKENS") % trade_cost, tr("GS_TIP_TRADE_EFFECT"), tr("GS_ST_ONLY_YOUR_TURN")])
	elif scene.is_challenging_phase:
		scene.trade_btn.tooltip_text = tip([tr("GS_TIP_TRADE_TITLE") % trade_cost, tr("TIP_COST_TOKENS") % trade_cost, tr("GS_TIP_TRADE_EFFECT"), tr("GS_ST_NOT_CHALLENGE")])
	elif scene.is_turn_transitioning:
		scene.trade_btn.tooltip_text = tip([tr("GS_TIP_TRADE_TITLE") % trade_cost, tr("TIP_COST_TOKENS") % trade_cost, tr("GS_TIP_TRADE_EFFECT"), tr("GS_ST_WAIT_NEXT")])
	elif is_at_trade_limit:
		scene.trade_btn.tooltip_text = tip([tr("GS_TIP_TRADE_TITLE") % trade_cost, tr("TIP_COST_TOKENS") % trade_cost, tr("GS_TIP_TRADE_EFFECT"), tr("GS_ST_TRADE_LIMIT") % current_cards_count])
	elif my_tokens < trade_cost:
		scene.trade_btn.tooltip_text = tip([tr("GS_TIP_TRADE_TITLE") % trade_cost, tr("TIP_COST_TOKENS") % trade_cost, tr("GS_TIP_TRADE_EFFECT"), tr("GS_ST_NO_TOKENS") % [my_tokens, trade_cost]])
	else:
		scene.trade_btn.tooltip_text = tip([tr("GS_TIP_TRADE_TITLE") % trade_cost, tr("TIP_COST_TOKENS") % trade_cost, tr("GS_TIP_TRADE_EFFECT_ACTIVE")])

	# 4. RIPRENDI CARTA (GRATIS)
	set_button_state(scene.recall_btn, show_recall)
	if show_recall:
		scene.recall_btn.tooltip_text = tip([tr("GS_TIP_RECALL_TITLE"), tr("TIP_COST_FREE"), tr("GS_TIP_RECALL_EFFECT")])

	# 5. RITIRA SCOMMESSA (GRATIS) e CONFERMA SCOMMESSA (GRATIS) - per gli utenti che non sono in turno
	var my_has_bet: bool = false
	for b in scene.current_bets:
		if b.get("peer_id", 0) == my_id:
			my_has_bet = true
			break

	var is_confirmed: bool = scene.betting_confirmed.has(my_id)
	var show_withdraw: bool = not is_my_turn and scene.is_challenging_phase and my_has_bet and not is_confirmed and not scene.is_turn_transitioning and not scene.is_verdict_revealing and not scene.is_awaiting_continue
	var can_pass: bool = scene.betting.can_pass()
	scene.pass_bet_btn.visible = can_pass
	set_button_state(scene.pass_bet_btn, can_pass)
	if scene.withdraw_bet_btn:
		scene.withdraw_bet_btn.visible = show_withdraw
		set_button_state(scene.withdraw_bet_btn, show_withdraw)
		if show_withdraw:
			scene.withdraw_bet_btn.tooltip_text = tip([tr("BTN_WITHDRAW_BET"), tr("TIP_COST_FREE"), tr("GS_TIP_WITHDRAW_EFFECT")])

	var can_confirm: bool = scene.betting.can_confirm()
	if scene.confirm_bet_btn:
		scene.confirm_bet_btn.visible = can_confirm
		set_button_state(scene.confirm_bet_btn, can_confirm)
		if can_confirm:
			scene.confirm_bet_btn.tooltip_text = tip([tr("BTN_CONFIRM_BET"), tr("TIP_COST_FREE"), tr("GS_TIP_CONFIRM_BET_EFFECT")])

	# 6. RIVELA LA CARTA (GRATIS) - vedi update_reveal_affordances()
	update_reveal_affordances()
	update_hud()


## Every action-bar tooltip in this scene goes through here, so the global
## ThemeManager.TOOLTIPS_ENABLED switch turns the whole set off at once.
func tip(lines: Array) -> String:
	return ThemeManager.tip(lines)


func set_button_state(btn: Button, enabled: bool) -> void:
	btn.disabled = not enabled
	# A disabled button keeps its full opacity: the theme's disabled box is what dims it, and the
	# text stays readable (the old 55% fade turned it into grey on grey).
	btn.modulate = Color.WHITE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_FORBIDDEN
