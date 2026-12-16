class_name HandSortScene
extends Control

## The screen of *Ordina la Mano* (docs/GAME_DESIGN_PROPOSALS.md §1.6). Everybody sorts a private
## hand at the same time; the host reveals all hands together.
##
## The host owns `HandSortMatch` and the clock. Everybody is dealt the same hand: each client
## receives its stream URLs only (never a title, an artist or a year), sorts it in a
## `SortableCardRow` and hands the order in; a client still sorting when its clock runs out hands in
## what it has. At the reveal `HandOrderRecap` shows how every player ordered it. The match
## plumbing is the shared one: `PauseSync`, `MatchLifecycle`, `MatchClock`, `SeatsRowView`,
## `StartCountdown`.

const PODIUM_SCENE: PackedScene = preload("res://scenes/overlays/GameOverPodium.tscn")
## Seconds the host waits past the deadline for the orders clients hand in on their own zero.
const SUBMIT_GRACE_SECONDS: float = 1.5
## A bot hands its order in somewhere in this share of the sorting time.
const BOT_SUBMIT_WINDOW: Vector2 = Vector2(0.2, 0.6)

@onready var mode_label: Label = %ModeLabel
@onready var round_label: Label = %RoundLabel
@onready var turn_clock: TurnClock = %TurnClock
@onready var seats_row: SeatsRowView = %SeatsRow
@onready var pause_sync: PauseSync = %PauseSync
@onready var lifecycle: MatchLifecycle = %MatchLifecycle
@onready var match_clock: MatchClock = %MatchClock
@onready var phase_pill: PhaseBanner = %PhasePill
@onready var phase_banner: PhaseBanner = %PhaseBanner
@onready var hand_row: SortableCardRow = %HandRow
@onready var confirm_button: Button = %ConfirmButton
@onready var hint_label: Label = %HintLabel
@onready var orders_recap: HandOrderRecap = %OrdersRecap
@onready var cassette: CassettePlayer = %CassettePlayer
@onready var menu_btn: Button = %MenuButton
@onready var _start_countdown: StartCountdown = %StartCountdown
@onready var turn_stinger: TurnStinger = get_node_or_null("%TurnStinger") as TurnStinger
@onready var tape_drop: TapeDrop = %TapeDrop

var match_state: HandSortMatch = null
var deck: Deck = null
var draw_index: int = 0
var phase: String = "IDLE"
var hand_number: int = 0
var scores: Dictionary = {}
var submitted_peers: Dictionary = {}
var my_submitted: bool = false
## The hand whose order the local player already sent.
var sent_hand: int = -1
## The stream URLs of the local hand, in dealt order.
var my_urls: Array = []
var seconds_left: float = 0.0
var phase_duration: float = 0.0
var last_result: Dictionary = {}
var bots: Dictionary = {}
var bot_pending: Dictionary = {}
var ready_peers: Dictionary = {}
var paused: bool = false
var match_over: bool = false
var podium: GameOverPodium = null
var seat_nodes: Dictionary:
	get:
		return seats_row.seats

func _authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()

func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1

func _mode() -> HandSortGameMode:
	return GameRules.active_mode as HandSortGameMode

func _ready() -> void:
	menu_btn.pressed.connect(_open_menu)
	for btn: Button in [menu_btn, confirm_button]:
		ButtonJuice.attach(btn)
	pause_sync.pause_changed.connect(_on_pause_changed)
	lifecycle.player_left.connect(_player_left)
	match_clock.clock = turn_clock
	seats_row.seat_created.connect(func(seat: PlayerSeat, _model: SeatModel) -> void: seat.panel.mouse_default_cursor_shape = Control.CURSOR_ARROW)
	hand_row.listen_requested.connect(_listen)
	confirm_button.pressed.connect(_submit_order)
	cassette.time_expired.connect(func() -> void: pass)
	cassette.counter_label.visible = false
	if cassette.wallet != null:
		cassette.wallet.visible = false
	if _mode() == null:
		return
	for peer: int in NetworkManager.players:
		scores[peer] = 0
	_refresh_hud()
	_start_countdown.countdown_finished.connect(func() -> void:
		if _authority():
			_start_hand()
	)
	if _authority():
		ready_peers[_local_peer()] = true
		_try_start.call_deferred()
	else:
		_server_ready.rpc_id(1)

# --- Start ---------------------------------------------------------------------------------------

@rpc("any_peer", "reliable")
func _server_ready() -> void:
	if not _authority():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if NetworkManager.players.has(sender) and not NetworkManager.players[sender].get("is_bot", false):
		ready_peers[sender] = true
		_try_start()

func _try_start() -> void:
	if match_state != null:
		return
	for peer: int in NetworkManager.players:
		if not NetworkManager.players[peer].get("is_bot", false) and not ready_peers.has(peer):
			return
	deck = GameSession.load_match_deck()
	if deck == null or deck.cards.size() < _mode().hand_size:
		MessageModal.show_message(tr("SP_DECK_TOO_SMALL"), tr("MSG_AR_DECK_SMALL_BODY"), MessageModal.Kind.WARNING)
		SceneRouter.change_scene.call_deferred(SceneRouter.AppScene.LOBBY)
		return
	deck.cards.shuffle()
	draw_index = 0
	match_state = HandSortMatch.new()
	match_state.setup(_mode(), NetworkManager.players.keys())
	bots.clear()
	for peer: int in match_state.peers:
		var info: Dictionary = NetworkManager.players[peer]
		if info.get("is_bot", false):
			var bot: BotPlayer = BotPlayer.new()
			bot.setup(peer, info.get("name", "Bot"), info.get("difficulty", BotDifficultyProfile.DifficultyLevel.MEDIO))
			bots[peer] = bot
	_broadcast("_play_start_countdown", [])

@rpc("authority", "call_local", "reliable")
func _play_start_countdown() -> void:
	_start_countdown.start_countdown()

## Call locally too, with the same payload as every connected human peer.
func _broadcast(method: StringName, args: Array) -> void:
	if multiplayer.has_multiplayer_peer():
		var remote_args: Array = [method]
		remote_args.append_array(args)
		callv("rpc", remote_args)
	else:
		callv(method, args)

## The next card of the shuffled deck (reshuffled when it runs out).
func _draw_card() -> Card:
	if draw_index >= deck.cards.size():
		deck.cards.shuffle()
		draw_index = 0
	draw_index += 1
	return deck.cards[draw_index - 1]

# --- Hands ---------------------------------------------------------------------------------------

func _start_hand() -> void:
	if match_state == null or match_over:
		return
	match_state.deal(_draw_card)
	var seconds: float = _mode().sort_seconds
	_broadcast("_client_sorting", [match_state.hand_number, seconds, match_state.scores])
	bot_pending.clear()
	for peer: int in match_state.peers:
		if bots.has(peer):
			bot_pending[peer] = randf_range(BOT_SUBMIT_WINDOW.x, BOT_SUBMIT_WINDOW.y) * seconds
		elif peer == _local_peer():
			_client_hand(match_state.hand_urls(peer), match_state.hand_number)
		elif multiplayer.has_multiplayer_peer():
			_client_hand.rpc_id(peer, match_state.hand_urls(peer), match_state.hand_number)

@rpc("authority", "call_local", "reliable")
func _client_sorting(hand_id: int, seconds: float, updated_scores: Dictionary) -> void:
	match_over = false
	hand_number = hand_id
	phase = HandSortMatch.SORTING
	scores = updated_scores.duplicate()
	submitted_peers.clear()
	my_submitted = false
	sent_hand = -1
	last_result = {}
	seconds_left = seconds
	phase_duration = seconds
	confirm_button.disabled = false
	confirm_button.visible = true
	hint_label.visible = true
	orders_recap.visible = false
	GameSession.current_turn_phase = phase
	cassette.stop_playback(tr("HS_PICK_A_CARD"))
	# Everybody sorts at once: the clock waits for the handoff, the cards can already be heard.
	tape_drop.hold_clock(TapeDrop.Kind.TURN)
	_refresh_hud()
	if is_instance_valid(turn_stinger):
		turn_stinger.play_stinger(tr("HS_PB_SORT"), tr("HS_PB_SORT_SUB"), TurnStinger.Accent.CYAN, "token_bling", "♬")

## The local hand: its URLs only, in dealt order.
@rpc("authority", "reliable")
func _client_hand(urls: Array, hand_id: int) -> void:
	if hand_id != hand_number:
		return
	my_urls = urls.duplicate()
	hand_row.setup(my_urls.size())
	# The whole hand is loaded now, before the clock runs, and stays loaded while the player
	# jumps between the cards.
	AudioDirector.reserve_cache(my_urls.size() + 1)
	for url: Variant in my_urls:
		AudioDirector.prefetch(str(url))

## Keyboard play (`AnswerKeys`): a number key listens to the card in that place (1 = the
## leftmost), Enter confirms the order. Never while a card's note has the focus.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = AnswerKeys.key_for(self, event)
	if key == null or paused or match_over or phase != HandSortMatch.SORTING or my_submitted:
		return
	var order: Array = hand_row.order()
	var number: int = AnswerKeys.digit(key)
	if number > 0 and number <= order.size():
		get_viewport().set_input_as_handled()
		_listen(int(order[number - 1]))
	elif AnswerKeys.is_confirm(key) and not confirm_button.disabled:
		get_viewport().set_input_as_handled()
		_submit_order()

func _listen(hand_index: int) -> void:
	if phase != HandSortMatch.SORTING or my_submitted or paused or hand_index < 0 or hand_index >= my_urls.size():
		return
	SoundManager.play_chip_clack()
	hand_row.set_playing(hand_index)
	cassette.start_playback(maxf(seconds_left, 1.0), str(my_urls[hand_index]))

func _submit_order() -> void:
	# Sent once per hand: at the deadline this runs every frame until the host's answer is back.
	if phase != HandSortMatch.SORTING or my_submitted or my_urls.is_empty() or sent_hand == hand_number:
		return
	sent_hand = hand_number
	SoundManager.play_card_place()
	var order: Array = hand_row.order()
	if _authority():
		_accept_order(_local_peer(), order, hand_number)
	else:
		_server_order.rpc_id(1, order, hand_number)

@rpc("any_peer", "reliable")
func _server_order(order: Array, hand_id: int) -> void:
	if _authority():
		_accept_order(multiplayer.get_remote_sender_id(), order, hand_id)

func _accept_order(peer: int, order: Array, hand_id: int) -> void:
	if paused or match_state == null or not match_state.submit(peer, order, hand_id):
		return
	if peer == _local_peer():
		_client_order_accepted(hand_id)
	elif multiplayer.has_multiplayer_peer() and not bots.has(peer):
		_client_order_accepted.rpc_id(peer, hand_id)
	_broadcast("_client_submitted", [peer, hand_id])
	if match_state.all_submitted():
		_resolve_hand()
	else:
		BotPlayer.hurry_when_humans_done(bot_pending, match_state.peers, match_state.orders, bots)

@rpc("authority", "reliable")
func _client_order_accepted(hand_id: int) -> void:
	if hand_id != hand_number:
		return
	my_submitted = true
	hand_row.set_locked(true)
	hand_row.set_playing(-1)
	confirm_button.disabled = true
	cassette.stop_playback(tr("HS_ORDER_SENT"))
	_refresh_hud()

@rpc("authority", "call_local", "reliable")
func _client_submitted(peer: int, hand_id: int) -> void:
	if hand_id != hand_number:
		return
	submitted_peers[peer] = true
	_update_seats()
	_update_banner()

func _resolve_hand() -> void:
	var result: Dictionary = match_state.resolve()
	if result.is_empty():
		return
	bot_pending.clear()
	_broadcast("_client_results", [result])

@rpc("authority", "call_local", "reliable")
func _client_results(result: Dictionary) -> void:
	phase = HandSortMatch.REVEAL
	last_result = result
	scores = (result["scores"] as Dictionary).duplicate()
	seconds_left = maxf(_mode().verdict_cooldown_seconds, 1.0)
	phase_duration = seconds_left
	confirm_button.visible = false
	hint_label.visible = false
	cassette.stop_playback(tr("AR_RESULTS"))
	var names: Dictionary = {}
	for peer: Variant in result["results"]:
		names[peer] = _player_name(int(peer))
		%MatchRecap.record_own(int(peer), result["results"][peer]["cards"], result["results"][peer].get("right", []))
	var mine: Dictionary = (result["results"] as Dictionary).get(_local_peer(), {})
	if not mine.is_empty():
		hand_row.show_result(mine["cards"], mine["right"])
		if mine["perfect"]:
			SoundManager.play_success()
	orders_recap.show_orders(result, names, _local_peer())
	_refresh_hud()

func _end_match() -> void:
	var ranking: Array = []
	for peer: int in match_state.peers:
		ranking.append({"id": peer, "name": _player_name(peer), "score": match_state.scores[peer]})
	ranking.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	var winners: PackedStringArray = []
	for entry: Dictionary in ranking:
		if entry["score"] == ranking[0]["score"]:
			winners.append(entry["name"])
	_broadcast("_client_podium", [ranking, ", ".join(winners)])

@rpc("authority", "call_local", "reliable")
func _client_podium(ranking: Array, winners: String) -> void:
	match_over = true
	phase = "IDLE"
	cassette.stop_playback(tr("PODIUM_TITLE"))
	_refresh_hud()
	podium = PODIUM_SCENE.instantiate() as GameOverPodium
	podium.rematch_requested.connect(_request_rematch)
	podium.waiting_room_requested.connect(lifecycle.return_to_waiting_room)
	podium.menu_requested.connect(_open_menu)
	OverlayManager.push_modal(podium)
	podium.setup(ranking, winners, _mode().timeline_length)
	podium.rematch_btn.disabled = not _authority()

func _request_rematch() -> void:
	if not _authority():
		return
	_broadcast("_client_rematch", [])
	match_state = null
	_try_start()

@rpc("authority", "call_local", "reliable")
func _client_rematch() -> void:
	if is_instance_valid(podium):
		OverlayManager.pop_modal(podium)
		podium = null
	paused = false
	match_over = false

# --- Clock, bots ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_clock()
	if paused or match_over or phase == "IDLE":
		return
	# Until the tape drops, the clock and the bots stand still.
	if phase != HandSortMatch.REVEAL:
		delta = tape_drop.consume(delta)
	seconds_left -= delta
	# Out of time with the hand still in: it goes in as it is.
	if phase == HandSortMatch.SORTING and seconds_left <= 0.0 and not my_submitted:
		_submit_order()
	if not _authority() or match_state == null:
		return
	for peer: int in bot_pending.keys():
		bot_pending[peer] -= delta
		if bot_pending[peer] > 0.0:
			continue
		bot_pending.erase(peer)
		var bot: BotPlayer = bots[peer]
		_accept_order(peer, _mode().bot_order(match_state.hands[peer], bot.profile.placement_accuracy), match_state.hand_number)
	match phase:
		HandSortMatch.SORTING:
			if seconds_left <= -SUBMIT_GRACE_SECONDS:
				_resolve_hand()
		HandSortMatch.REVEAL:
			if seconds_left <= 0.0:
				if match_state.is_over():
					_end_match()
				else:
					_start_hand()

func _update_clock() -> void:
	var mode: TurnClock.Mode = TurnClock.Mode.LISTENING
	var caption: String = tr("HS_CLOCK_SORT")
	if phase == "IDLE":
		mode = TurnClock.Mode.IDLE
		caption = ""
	elif phase == HandSortMatch.REVEAL:
		mode = TurnClock.Mode.PAUSED
		caption = tr("MQ_CLOCK_NEXT")
	if paused:
		mode = TurnClock.Mode.PAUSED
		caption = tr("CLOCK_PAUSED")
	match_clock.show_state(mode, caption, maxf(seconds_left, 0.0), maxf(phase_duration, 1.0))

# --- HUD -----------------------------------------------------------------------------------------

func _refresh_hud() -> void:
	mode_label.text = _mode().mode_name.to_upper()
	round_label.text = tr("HS_HUD_HAND") % [maxi(hand_number, 1), _mode().timeline_length]
	_update_seats()
	_update_banner()

func _player_name(peer: int) -> String:
	return str(NetworkManager.players.get(peer, {}).get("name", tr("GS_PLAYER_DEFAULT") + str(peer)))

func _update_seats() -> void:
	var models: Array[SeatModel] = []
	for peer: int in scores:
		if not NetworkManager.players.has(peer):
			continue
		var model: SeatModel = SeatModel.make(peer, _player_name(peer), peer == _local_peer())
		model.points = int(scores.get(peer, 0))
		model.set_status_pair(_seat_status(peer))
		models.append(model)
	seats_row.apply(models)

func _seat_status(peer: int) -> Array:
	var is_me: bool = peer == _local_peer()
	match phase:
		HandSortMatch.SORTING:
			if submitted_peers.has(peer) or (is_me and my_submitted):
				return [PlayerSeat.Status.BET_PLACED, tr("HS_SEAT_DONE")]
			return [PlayerSeat.Status.GUESSING, tr("HS_SEAT_SORTING")]
		HandSortMatch.REVEAL:
			var result: Dictionary = (last_result.get("results", {}) as Dictionary).get(peer, {})
			if result.is_empty():
				return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]
			if result["perfect"]:
				return [PlayerSeat.Status.WON, tr("HS_SEAT_PERFECT") % int(result["points"])]
			return [PlayerSeat.Status.WON if int(result["points"]) > 0 else PlayerSeat.Status.LOST, "+%d" % int(result["points"])]
	return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]

func _update_banner() -> void:
	if phase == "IDLE" or match_over:
		phase_banner.hide_banner()
		phase_pill.hide_banner()
		return
	if phase == HandSortMatch.SORTING:
		phase_banner.hide_banner()
		if my_submitted:
			phase_pill.show_phase(tr("HS_PB_SENT"), tr("AR_PB_ANSWERED_SUB") % [submitted_peers.size(), scores.size()], PhaseBanner.Accent.GOLD)
		else:
			phase_pill.show_phase(tr("HS_PB_SORT"), tr("HS_PB_SORT_SUB"), PhaseBanner.Accent.CYAN)
		return
	var mine: Dictionary = (last_result.get("results", {}) as Dictionary).get(_local_peer(), {})
	if mine.is_empty():
		return
	var right: int = 0
	for flag: bool in mine["right"]:
		if flag:
			right += 1
	var title: String = tr("HS_PB_PERFECT") if mine["perfect"] else tr("HS_PB_RESULT") % [right, (mine["right"] as Array).size()]
	var accent: PhaseBanner.Accent = PhaseBanner.Accent.OK if right > 0 else PhaseBanner.Accent.KO
	phase_banner.show_phase(title, tr("HS_PB_RESULT_SUB") % int(mine["points"]), accent)
	phase_pill.show_phase(title, "", accent)

# --- Pause, menu, leaving --------------------------------------------------------------------------

func _open_menu() -> void:
	SoundManager.play_chip_clack()
	lifecycle.open_pause_menu()

func _on_pause_changed(is_paused: bool, _by_name: String, _is_authority: bool) -> void:
	paused = is_paused
	if is_paused:
		cassette.pause_playback(tr("GAME_PAUSE_TITLE"))
	elif AudioDirector.has_stream():
		cassette.resume_playback()

func _player_left(peer: int) -> void:
	scores.erase(peer)
	if not _authority() or match_state == null or match_over:
		_update_seats()
		return
	match_state.remove_peer(peer)
	bot_pending.erase(peer)
	if match_state.peers.is_empty():
		_end_match()
	elif phase == HandSortMatch.SORTING and match_state.all_submitted():
		_resolve_hand()
	_update_seats()

func on_exit() -> void:
	match_over = true
	if pause_sync != null:
		pause_sync.reset()
	set_process(false)
	AudioDirector.stop_stream()
	AudioDirector.reserve_cache(0)
	bot_pending.clear()
	if is_instance_valid(podium):
		OverlayManager.pop_modal(podium)
		podium = null
