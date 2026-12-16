class_name AnswerRoundScene
extends Control

## The screen of the answer-round modes: *Bersaglio*, *Re della Decade*, *Prima o Dopo*
## (docs/GAME_DESIGN_PROPOSALS.md §1.1, §1.3, §1.9). Everybody answers the same track at the
## same time; the answers stay on the host until the reveal, which shows them all.
##
## The host owns `AnswerRoundMatch` and the clock; clients get the stream URL only (never a
## title, an artist or a year) and render. The mode decides what a round deals, which answer
## widget shows and what an answer is worth (`AnswerRoundGameMode`). The match plumbing is the
## shared one: `PauseSync`, `MatchLifecycle`, `MatchClock`, `SeatsRowView`, `StartCountdown`.

const PODIUM_SCENE: PackedScene = preload("res://scenes/overlays/GameOverPodium.tscn")
## How many times the host redraws a pair before giving up on the "different years" rule.
const MAX_DEAL_TRIES: int = 20
## A bot answers somewhere in this share of the answer window.
const BOT_ANSWER_WINDOW: Vector2 = Vector2(0.25, 0.8)
## Seconds the host waits past the deadline for the years clients lock on their own zero (a
## client's clock starts after the host's, as in Ordina la Mano).
const SUBMIT_GRACE_SECONDS: float = 1.0

@onready var mode_label: Label = %ModeLabel
@onready var round_label: Label = %RoundLabel
@onready var turn_clock: TurnClock = %TurnClock
@onready var seats_row: SeatsRowView = %SeatsRow
@onready var pause_sync: PauseSync = %PauseSync
@onready var lifecycle: MatchLifecycle = %MatchLifecycle
@onready var match_clock: MatchClock = %MatchClock
@onready var phase_pill: PhaseBanner = %PhasePill
@onready var phase_banner: PhaseBanner = %PhaseBanner
@onready var year_picker: YearPicker = %YearPicker
@onready var decade_picker: DecadePicker = %DecadePicker
@onready var order_picker: OrderPicker = %OrderPicker
@onready var year_ruler: YearRuler = %YearRuler
@onready var cassette: CassettePlayer = %CassettePlayer
@onready var chat_box: ChatBox = %ChatBox
@onready var menu_btn: Button = %MenuButton
@onready var _start_countdown: StartCountdown = %StartCountdown
@onready var turn_stinger: TurnStinger = get_node_or_null("%TurnStinger") as TurnStinger
@onready var tape_drop: TapeDrop = %TapeDrop

var match_state: AnswerRoundMatch = null
var deck: Deck = null
var draw_index: int = 0
## AnswerRoundMatch.PLAY_FIRST / ANSWER / REVEAL, or "IDLE".
var phase: String = "IDLE"
var round_number: int = 0
var scores: Dictionary = {}
var answered_peers: Dictionary = {}
## The local player's answer this round, -1 until given.
var my_answer: int = -1
## The round whose answer the local player already sent (the deadline sends it only once).
var sent_round: int = -1
var seconds_left: float = 0.0
var phase_duration: float = 0.0
## Payload of the last reveal.
var last_result: Dictionary = {}
var bots: Dictionary = {}
var bot_pending: Dictionary = {}
var ready_peers: Dictionary = {}
var paused: bool = false
var match_over: bool = false
var podium: GameOverPodium = null
## The deck's span, sent by the host so every slider and decade row matches.
var min_year: int = 1950
var max_year: int = 2025
## Prima o Dopo: the stream URLs of track A and B this round, as the host sent them.
var track_urls: Array[String] = ["", ""]
## Seconds of the local replay of track A still to play (0 = not replaying).
var replay_left: float = 0.0
var seat_nodes: Dictionary:
	get:
		return seats_row.seats

func _authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()

func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1

func _mode() -> AnswerRoundGameMode:
	return GameRules.active_mode as AnswerRoundGameMode

## The answer kind as the suffix of its translation keys (YEAR, DECADE, ORDER).
func _kind() -> String:
	return AnswerRoundGameMode.Answer.keys()[_mode().answer_kind()]

func _ready() -> void:
	menu_btn.pressed.connect(_open_menu)
	ButtonJuice.attach(menu_btn)
	pause_sync.pause_changed.connect(_on_pause_changed)
	lifecycle.player_left.connect(_player_left)
	match_clock.clock = turn_clock
	seats_row.seat_created.connect(func(seat: PlayerSeat, _model: SeatModel) -> void: seat.panel.mouse_default_cursor_shape = Control.CURSOR_ARROW)
	year_picker.submitted.connect(_request_answer)
	decade_picker.chosen.connect(_request_answer)
	order_picker.chosen.connect(_request_answer)
	order_picker.replay_requested.connect(_replay_track_a)
	cassette.time_expired.connect(func() -> void: pass)
	cassette.counter_label.visible = false
	if cassette.wallet != null:
		cassette.wallet.visible = false
	if _mode() == null:
		return
	for peer: int in NetworkManager.players:
		scores[peer] = 0
	_show_widget()
	_refresh_hud()
	_start_countdown.countdown_finished.connect(func() -> void:
		if _authority():
			_start_round()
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
	if deck == null or deck.cards.size() < _mode().cards_per_round() * 2:
		MessageModal.show_message(tr("SP_DECK_TOO_SMALL"), tr("MSG_AR_DECK_SMALL_BODY"), MessageModal.Kind.WARNING)
		SceneRouter.change_scene.call_deferred(SceneRouter.AppScene.LOBBY)
		return
	# The mode may leave some cards out (Bersaglio: the years flagged as a reissue's).
	deck.cards = _mode().playable_cards(deck.cards, _mode().cards_per_round() * 2)
	deck.cards.shuffle()
	draw_index = 0
	match_state = AnswerRoundMatch.new()
	match_state.setup(_mode(), NetworkManager.players.keys())
	bots.clear()
	for peer: int in match_state.peers:
		var info: Dictionary = NetworkManager.players[peer]
		if info.get("is_bot", false):
			var bot: BotPlayer = BotPlayer.new()
			bot.setup(peer, info.get("name", "Bot"), info.get("difficulty", BotDifficultyProfile.DifficultyLevel.MEDIO))
			bots[peer] = bot
	# The deck's span is public: it says nothing about any one track.
	var years: Array[int] = []
	for card: Card in deck.cards:
		years.append(card.year)
	_broadcast("_client_setup", [years.min(), years.max(), _decades_of(years)])
	_broadcast("_play_start_countdown", [])

func _decades_of(years: Array[int]) -> Array[int]:
	var decades: Array[int] = []
	for year: int in years:
		var decade: int = PowerState.decade_of(year)
		if not decades.has(decade):
			decades.append(decade)
	decades.sort()
	return decades

@rpc("authority", "call_local", "reliable")
func _client_setup(lowest: int, highest: int, decades: Array) -> void:
	min_year = lowest
	max_year = highest
	var typed: Array[int] = []
	typed.assign(decades)
	decade_picker.setup(typed)
	year_picker.setup(min_year, max_year)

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

# --- Rounds --------------------------------------------------------------------------------------

func _start_round() -> void:
	if match_state == null or match_over:
		return
	var dealt: Array[Card] = _deal()
	match_state.start_round(dealt)
	var first_window: float = _first_window()
	bot_pending.clear()
	if match_state.phase == AnswerRoundMatch.ANSWER:
		_schedule_bots(first_window)
	_broadcast("_client_round", [dealt[0].url, match_state.round_number, match_state.phase, first_window, match_state.scores])

## Draws the cards of a round as the mode arranges them (Prima o Dopo: a partner inside the
## round's band of years apart); for pairs, redraws until the years differ.
func _deal() -> Array[Card]:
	var count: int = _mode().cards_per_round()
	var dealt: Array[Card] = []
	for attempt: int in MAX_DEAL_TRIES:
		if draw_index + count > deck.cards.size():
			deck.cards.shuffle()
			draw_index = 0
		_mode().arrange_deal(deck.cards, draw_index, match_state.round_number + 1)
		dealt.assign(deck.cards.slice(draw_index, draw_index + count))
		draw_index += count
		if _mode().accepts_deal(dealt):
			break
	return dealt

## Seconds of the first window: the whole answer time, or the first track of a pair.
func _first_window() -> float:
	var pair: PrimaODopoGameMode = _mode() as PrimaODopoGameMode
	return pair.track_seconds if pair != null else _mode().answer_seconds

func _schedule_bots(window: float) -> void:
	for peer: int in bots:
		if match_state.peers.has(peer):
			bot_pending[peer] = randf_range(BOT_ANSWER_WINDOW.x, BOT_ANSWER_WINDOW.y) * window

@rpc("authority", "call_local", "reliable")
func _client_round(url: String, round_id: int, round_phase: String, window: float, updated_scores: Dictionary) -> void:
	match_over = false
	round_number = round_id
	phase = round_phase
	scores = updated_scores.duplicate()
	answered_peers.clear()
	my_answer = -1
	sent_round = -1
	last_result = {}
	seconds_left = window
	phase_duration = window
	year_ruler.clear()
	year_ruler.visible = false
	year_picker.setup(min_year, max_year)
	decade_picker.set_locked(false)
	order_picker.reset()
	track_urls = [url, ""]
	replay_left = 0.0
	if phase == AnswerRoundMatch.PLAY_FIRST:
		order_picker.set_playing(0)
	else:
		order_picker.set_locked(false)
	_show_widget()
	GameSession.current_turn_phase = phase
	tape_drop.load_tape(window, url, TapeDrop.Kind.TURN)
	_refresh_hud()
	if is_instance_valid(turn_stinger):
		var kind: String = _kind()
		var title: String = tr("AR_PB_TRACK_A") if phase == AnswerRoundMatch.PLAY_FIRST else tr("AR_PB_ASK_%s" % kind)
		var sub: String = tr("AR_PB_TRACK_A_SUB") if phase == AnswerRoundMatch.PLAY_FIRST else tr("AR_PB_ASK_%s_SUB" % kind)
		turn_stinger.play_stinger(title, sub, TurnStinger.Accent.CYAN, "token_bling", "♬")

## Prima o Dopo: the second track starts and the answers open until the end of the window.
func _open_second_track() -> void:
	match_state.open_answers()
	var pair: PrimaODopoGameMode = _mode() as PrimaODopoGameMode
	var window: float = pair.track_seconds + pair.answer_seconds
	_schedule_bots(window)
	_broadcast("_client_second_track", [match_state.cards[1].url, match_state.round_number, window])

@rpc("authority", "call_local", "reliable")
func _client_second_track(url: String, round_id: int, window: float) -> void:
	if round_id != round_number:
		return
	phase = AnswerRoundMatch.ANSWER
	seconds_left = window
	phase_duration = window
	track_urls[1] = url
	order_picker.set_playing(1)
	order_picker.set_locked(false)
	order_picker.set_replay_available(true)
	# The second track is a new download: the window starts once everybody has it.
	tape_drop.load_tape(window, url, TapeDrop.Kind.TRACK)
	_refresh_hud()

## Prima o Dopo: the local player hears track A again, once per round, then track B starts over
## for what is left of the window. Local playback only: the host's clock and everybody else's
## round are untouched.
func _replay_track_a() -> void:
	var pair: PrimaODopoGameMode = _mode() as PrimaODopoGameMode
	if pair == null or paused or match_over or phase != AnswerRoundMatch.ANSWER or replay_left > 0.0:
		return
	if track_urls[0].is_empty() or seconds_left <= 0.0 or not order_picker.replay_available:
		return
	SoundManager.play_chip_clack()
	order_picker.set_replay_available(false)
	order_picker.set_playing(0)
	replay_left = minf(pair.track_seconds, seconds_left)
	cassette.start_playback(seconds_left, track_urls[0])

## The replay of track A ran out: back to track B, from its start, for the rest of the window.
func _tick_replay(delta: float) -> void:
	if replay_left <= 0.0:
		return
	replay_left -= delta
	if replay_left > 0.0:
		return
	replay_left = 0.0
	if phase == AnswerRoundMatch.ANSWER and seconds_left > 0.0 and not track_urls[1].is_empty():
		order_picker.set_playing(1)
		cassette.start_playback(seconds_left, track_urls[1])

# --- Answers -------------------------------------------------------------------------------------

## Keyboard play (`AnswerKeys`): the mode's answer widget reads the key (the slider's arrows and
## Enter, the decade numbers, A/B); a held arrow repeats on the slider only.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = AnswerKeys.key_for(self, event, chat_box, true)
	if key == null or paused or match_over or phase != AnswerRoundMatch.ANSWER:
		return
	var used: bool = false
	match _mode().answer_kind():
		AnswerRoundGameMode.Answer.YEAR:
			used = year_picker.handle_key(key)
		AnswerRoundGameMode.Answer.DECADE:
			used = decade_picker.handle_key(key)
		AnswerRoundGameMode.Answer.ORDER:
			used = order_picker.handle_key(key)
	if used:
		get_viewport().set_input_as_handled()

func _request_answer(value: int) -> void:
	if paused or match_over or phase != AnswerRoundMatch.ANSWER or my_answer >= 0 or sent_round == round_number or OverlayManager.is_any_modal_open():
		return
	sent_round = round_number
	SoundManager.play_chip_clack()
	if _authority():
		_accept_answer(_local_peer(), value, round_number)
	else:
		_server_answer.rpc_id(1, value, round_number)

@rpc("any_peer", "reliable")
func _server_answer(value: int, round_id: int) -> void:
	if _authority():
		_accept_answer(multiplayer.get_remote_sender_id(), value, round_id)

func _accept_answer(peer: int, value: int, round_id: int) -> void:
	if paused or match_over or match_state == null or not match_state.submit(peer, value, round_id):
		return
	# The answer goes back to its owner only; the others learn that they answered.
	if peer == _local_peer():
		_client_answer_accepted(value, round_id)
	elif multiplayer.has_multiplayer_peer() and not bots.has(peer):
		_client_answer_accepted.rpc_id(peer, value, round_id)
	_broadcast("_client_answered", [peer, round_id])
	if match_state.all_answered():
		_resolve_round()
	else:
		BotPlayer.hurry_when_humans_done(bot_pending, match_state.peers, match_state.answers, bots)

@rpc("authority", "reliable")
func _client_answer_accepted(value: int, round_id: int) -> void:
	if round_id != round_number:
		return
	my_answer = value
	year_picker.set_locked(true)
	decade_picker.set_locked(true, value)
	order_picker.set_locked(true, value)
	_refresh_hud()

@rpc("authority", "call_local", "reliable")
func _client_answered(peer: int, round_id: int) -> void:
	if round_id != round_number:
		return
	answered_peers[peer] = true
	_update_seats()
	_update_banner()

# --- Reveal --------------------------------------------------------------------------------------

func _resolve_round() -> void:
	var result: Dictionary = match_state.resolve()
	if result.is_empty():
		return
	bot_pending.clear()
	_broadcast("_client_results", [result])

@rpc("authority", "call_local", "reliable")
func _client_results(result: Dictionary) -> void:
	phase = AnswerRoundMatch.REVEAL
	last_result = result
	scores = (result["scores"] as Dictionary).duplicate()
	seconds_left = maxf(_mode().verdict_cooldown_seconds, 1.0)
	phase_duration = seconds_left
	cassette.stop_playback(tr("AR_RESULTS"))
	var cards: Array[Card] = []
	for card_dict: Dictionary in result["cards"]:
		cards.append(Card.from_dict(card_dict))
	var answers: Dictionary = result["answers"]
	for card: Card in cards:
		%MatchRecap.record_answers(card, answers.keys(), result["right"])
	match _mode().answer_kind():
		AnswerRoundGameMode.Answer.YEAR:
			year_picker.visible = false
			var entries: Array = []
			for peer: int in answers:
				entries.append({"name": _player_name(peer), "year": int(answers[peer]), "scored": int(result["points"].get(peer, 0)) > 0})
			year_ruler.show_result(min_year, max_year, cards[0].year, entries)
		AnswerRoundGameMode.Answer.DECADE:
			decade_picker.show_answer((_mode() as DecadeGameMode).accepted_decades(cards[0].year), my_answer)
		AnswerRoundGameMode.Answer.ORDER:
			order_picker.show_answer(result["cards"], (_mode() as PrimaODopoGameMode).older_index(cards), my_answer)
	_react_to_results(answers, result["points"])
	var mine: int = int(result["points"].get(_local_peer(), 0))
	if mine > 0:		SoundManager.play_success()
	elif answers.has(_local_peer()):
		SoundManager.play_failure()
	_refresh_hud()

## The answers face off on the seats: the best answer kneels in triumph, the other scoring ones
## jump, the ones that scored nothing slump.
func _react_to_results(answers: Dictionary, points: Dictionary) -> void:
	var best: int = 0
	for peer: int in answers:
		best = maxi(best, int(points.get(peer, 0)))
	for peer: int in answers:
		var scored: int = int(points.get(peer, 0))
		var pose: AvatarCatalog.Pose = AvatarCatalog.Pose.SAD
		if scored > 0:
			pose = AvatarCatalog.Pose.WIN if scored == best else AvatarCatalog.Pose.CHEER
		seats_row.react(peer, pose)

func _end_match() -> void:
	var ranking: Array = []
	for peer: int in match_state.ranking():
		ranking.append({"id": peer, "name": _player_name(peer), "score": match_state.scores[peer]})
	var winners: PackedStringArray = []
	if not ranking.is_empty():
		var best: Dictionary = ranking[0]
		for entry: Dictionary in ranking:
			if entry["score"] == best["score"] and match_state.distances[entry["id"]] == match_state.distances[best["id"]]:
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
	if phase != AnswerRoundMatch.REVEAL:
		delta = tape_drop.consume(delta)
	# Below zero only while the host waits out SUBMIT_GRACE_SECONDS; the clock shows 0.
	seconds_left -= delta
	_tick_replay(delta)
	# Out of time with a year moved but not locked: it goes in as it is, like a sorted hand does.
	if phase == AnswerRoundMatch.ANSWER and seconds_left <= 0.0 and my_answer < 0 \
			and _mode().answer_kind() == AnswerRoundGameMode.Answer.YEAR and year_picker.moved:
		_request_answer(year_picker.year)
	if not _authority() or match_state == null:
		return
	for peer: int in bot_pending.keys():
		bot_pending[peer] -= delta
		if bot_pending[peer] > 0.0:
			continue
		bot_pending.erase(peer)
		var bot: BotPlayer = bots[peer]
		_accept_answer(peer, _mode().bot_answer(match_state.cards, bot.profile.placement_accuracy), match_state.round_number)
	if seconds_left > 0.0:
		return
	match phase:
		AnswerRoundMatch.PLAY_FIRST:
			_open_second_track()
		AnswerRoundMatch.ANSWER:
			if seconds_left <= -SUBMIT_GRACE_SECONDS or match_state.all_answered():
				_resolve_round()
		AnswerRoundMatch.REVEAL:
			if match_state.is_over():
				_end_match()
			else:
				_start_round()

func _update_clock() -> void:
	var mode: TurnClock.Mode = TurnClock.Mode.LISTENING
	var caption: String = ""
	match phase:
		"IDLE":
			mode = TurnClock.Mode.IDLE
		AnswerRoundMatch.PLAY_FIRST:
			caption = tr("AR_CLOCK_LISTEN")
		AnswerRoundMatch.ANSWER:
			caption = tr("AR_CLOCK_ANSWER")
		AnswerRoundMatch.REVEAL:
			mode = TurnClock.Mode.PAUSED
			caption = tr("MQ_CLOCK_NEXT")
	if paused:
		mode = TurnClock.Mode.PAUSED
		caption = tr("CLOCK_PAUSED")
	match_clock.show_state(mode, caption, maxf(seconds_left, 0.0), maxf(phase_duration, 1.0))

# --- HUD -----------------------------------------------------------------------------------------

func _refresh_hud() -> void:
	mode_label.text = _mode().mode_name.to_upper()
	round_label.text = tr("AR_HUD_ROUND") % [maxi(round_number, 1), _mode().timeline_length]
	_update_seats()
	_update_banner()

## The widget of this mode; on the reveal of Bersaglio the ruler takes the slider's place.
func _show_widget() -> void:
	var kind: AnswerRoundGameMode.Answer = _mode().answer_kind()
	year_picker.visible = kind == AnswerRoundGameMode.Answer.YEAR and phase != AnswerRoundMatch.REVEAL
	decade_picker.visible = kind == AnswerRoundGameMode.Answer.DECADE
	order_picker.visible = kind == AnswerRoundGameMode.Answer.ORDER

func _player_name(peer: int) -> String:
	return str(NetworkManager.players.get(peer, {}).get("name", tr("GS_PLAYER_DEFAULT") + str(peer)))

func _roster() -> Array[int]:
	var roster: Array[int] = []
	for peer: int in scores:
		if NetworkManager.players.has(peer):
			roster.append(peer)
	return roster

func _update_seats() -> void:
	var models: Array[SeatModel] = []
	for peer: int in _roster():
		var model: SeatModel = SeatModel.make(peer, _player_name(peer), peer == _local_peer())
		model.points = int(scores.get(peer, 0))
		model.active = false
		model.set_status_pair(_seat_status(peer))
		models.append(model)
	seats_row.apply(models)

func _seat_status(peer: int) -> Array:
	var is_me: bool = peer == _local_peer()
	match phase:
		AnswerRoundMatch.PLAY_FIRST:
			return [PlayerSeat.Status.LISTENING, tr("AR_SEAT_LISTENING")]
		AnswerRoundMatch.ANSWER:
			if answered_peers.has(peer) or (is_me and my_answer >= 0):
				return [PlayerSeat.Status.BET_PLACED, tr("MQ_SEAT_ANSWERED")]
			return [PlayerSeat.Status.GUESSING, tr("MQ_SEAT_ANSWERING_ME") if is_me else tr("MQ_SEAT_THINKING")]
		AnswerRoundMatch.REVEAL:
			if last_result.is_empty():
				return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]
			if not (last_result["answers"] as Dictionary).has(peer):
				return [PlayerSeat.Status.LOST, tr("MQ_SEAT_NO_ANSWER")]
			var points: int = int(last_result["points"].get(peer, 0))
			if points > 0:
				return [PlayerSeat.Status.WON, "+%d" % points]
			return [PlayerSeat.Status.LOST, tr("MQ_SEAT_WRONG")]
	return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]

func _update_banner() -> void:
	if phase == "IDLE" or match_over:
		phase_banner.hide_banner()
		phase_pill.hide_banner()
		return
	var kind: String = _kind()
	match phase:
		AnswerRoundMatch.PLAY_FIRST:
			_set_banners(tr("AR_PB_TRACK_A"), tr("AR_PB_TRACK_A_SUB"), PhaseBanner.Accent.CYAN)
		AnswerRoundMatch.ANSWER:
			if my_answer >= 0:
				_set_banners(tr("AR_PB_ANSWERED"), tr("AR_PB_ANSWERED_SUB") % [answered_peers.size(), _roster().size()], PhaseBanner.Accent.GOLD)
			else:
				_set_banners(tr("AR_PB_ASK_%s" % kind), tr("AR_PB_ASK_%s_SUB" % kind), PhaseBanner.Accent.GOLD)
		AnswerRoundMatch.REVEAL:
			if last_result.is_empty():
				return
			var first: Dictionary = last_result["cards"][0]
			var title: String
			if _mode().answer_kind() == AnswerRoundGameMode.Answer.ORDER:
				var second: Dictionary = last_result["cards"][1]
				title = tr("AR_PB_REVEAL_ORDER") % [int(first["year"]), int(second["year"])]
			else:
				title = tr("AR_PB_REVEAL_YEAR") % int(first["year"])
			_set_banners(title, tr("MQ_PB_REVEAL") % [first["title"], first["artist"]], PhaseBanner.Accent.OK)

## The pill in the top bar always speaks; the big banner in the middle only for the reveal,
## so it never covers the answer widget.
func _set_banners(title: String, subtitle: String, accent: PhaseBanner.Accent) -> void:
	phase_pill.show_phase(title, subtitle, accent)
	if phase == AnswerRoundMatch.REVEAL:
		phase_banner.show_phase(title, subtitle, accent)
	else:
		phase_banner.hide_banner()

# --- Pause, menu, leaving --------------------------------------------------------------------------

func _open_menu() -> void:
	SoundManager.play_chip_clack()
	lifecycle.open_pause_menu()

func _on_pause_changed(is_paused: bool, _by_name: String, _is_authority: bool) -> void:
	paused = is_paused
	if is_paused:
		cassette.pause_playback(tr("GAME_PAUSE_TITLE"))
	elif not match_over and phase != AnswerRoundMatch.REVEAL:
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
	elif phase == AnswerRoundMatch.ANSWER and match_state.all_answered():
		_resolve_round()
	_update_seats()

func on_exit() -> void:
	match_over = true
	if pause_sync != null:
		pause_sync.reset()
	set_process(false)
	AudioDirector.stop_stream()
	bot_pending.clear()
	if is_instance_valid(podium):
		OverlayManager.pop_modal(podium)
		podium = null
