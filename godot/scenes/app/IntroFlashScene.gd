class_name IntroFlashScene
extends Control

## The screen of *Intro Flash* (docs/GAME_DESIGN_PROPOSALS.md §1.2): the track plays once, straight
## through, and the first to book answers with the title or the artist; the sooner the booking,
## the more a right answer is worth.
##
## The host owns `IntroFlashMatch` and the clock and decides every booking. Clients get the stream
## URL only; each one loads it paused at the start, plays it when the host says so, pauses it while
## somebody answers and goes on from the same spot after a wrong answer. The track starts on the
## `TapeDrop`: after the lead-in, once every human has it loaded or the drop's wait cap runs out
## (a lagging peer then plays late, seeking to where the others are). A booking carries the seconds
## the booker has played of the track and the smallest believed time wins (`IntroFlashMatch`,
## GAME_AUDIT §2.5). The track starts at its first sound (`AudioDirector.get_track_lead_in`). The
## match plumbing is the shared one: `PauseSync`, `MatchLifecycle`, `MatchClock`, `SeatsRowView`,
## `StartCountdown`.

const PODIUM_SCENE: PackedScene = preload("res://scenes/overlays/GameOverPodium.tscn")

## A booking bot answers after this many seconds.
const BOT_ANSWER_DELAY: Vector2 = Vector2(1.5, 3.0)

@onready var mode_label: Label = %ModeLabel
@onready var round_label: Label = %RoundLabel
@onready var turn_clock: TurnClock = %TurnClock
@onready var seats_row: SeatsRowView = %SeatsRow
@onready var pause_sync: PauseSync = %PauseSync
@onready var lifecycle: MatchLifecycle = %MatchLifecycle
@onready var match_clock: MatchClock = %MatchClock
@onready var phase_pill: PhaseBanner = %PhasePill
@onready var phase_banner: PhaseBanner = %PhaseBanner
@onready var steps: FragmentSteps = %FragmentSteps
@onready var mystery_card: CardUI = %MysteryCard
@onready var book_button: Button = %BookButton
@onready var answer_panel: Control = %AnswerPanel
@onready var answer_input: LineEdit = %AnswerInput
@onready var submit_button: Button = %SubmitButton
@onready var cassette: CassettePlayer = %CassettePlayer
@onready var chat_box: ChatBox = %ChatBox
@onready var menu_btn: Button = %MenuButton
@onready var _start_countdown: StartCountdown = %StartCountdown
@onready var turn_stinger: TurnStinger = get_node_or_null("%TurnStinger") as TurnStinger
@onready var tape_drop: TapeDrop = %TapeDrop

var match_state: IntroFlashMatch = null
var deck: Deck = null
var draw_index: int = 0
## IntroFlashMatch.PLAYING / BOOKED / REVEAL, or "IDLE" / "PREPARE".
var phase: String = "IDLE"
var track_number: int = 0
## The point tier the track is in (-1 before it starts), and the run the host last announced.
var tier: int = -1
var run: int = 0
var booker: int = 0
var scores: Dictionary = {}
var locked_out: Dictionary = {}
## Seconds left in the current phase (the clock): of the track while it plays.
var seconds_left: float = 0.0
var phase_duration: float = 0.0
## True while the track is running here, and the seconds it has played here: a booking sends them.
var playing: bool = false
var played: float = 0.0
var last_reveal: Dictionary = {}
var bots: Dictionary = {}
## Server: peer -> seconds before that bot books or, once it booked, answers.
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

func _mode() -> IntroFlashGameMode:
	return GameRules.active_mode as IntroFlashGameMode

func _ready() -> void:
	menu_btn.pressed.connect(_open_menu)
	for btn: Button in [menu_btn, book_button, submit_button]:
		ButtonJuice.attach(btn)
	pause_sync.pause_changed.connect(_on_pause_changed)
	lifecycle.player_left.connect(_player_left)
	match_clock.clock = turn_clock
	seats_row.seat_created.connect(func(seat: PlayerSeat, _model: SeatModel) -> void: seat.panel.mouse_default_cursor_shape = Control.CURSOR_ARROW)
	book_button.pressed.connect(_request_book)
	submit_button.pressed.connect(_submit_answer)
	answer_input.text_submitted.connect(func(_text: String) -> void: _submit_answer())
	cassette.time_expired.connect(func() -> void: pass)
	AudioDirector.stream_started.connect(_on_stream_started)
	cassette.counter_label.visible = false
	cassette.play_pause_btn.visible = false
	if cassette.wallet != null:
		cassette.wallet.visible = false
	if _mode() == null:
		return
	steps.setup(_mode().tier_ends(), IntroFlashGameMode.TIER_POINTS)
	mystery_card.set_flip_hint_visible(false)
	for peer: int in NetworkManager.players:
		scores[peer] = 0
	_refresh_hud()
	_start_countdown.countdown_finished.connect(func() -> void:
		if _authority():
			_start_track()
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
	if deck == null or deck.cards.is_empty():
		MessageModal.show_message(tr("SP_DECK_TOO_SMALL"), tr("MSG_AR_DECK_SMALL_BODY"), MessageModal.Kind.WARNING)
		SceneRouter.change_scene.call_deferred(SceneRouter.AppScene.LOBBY)
		return
	# The players' own MP3s play from 0:00 of the file, the real intro, not the middle clip.
	TrackRelay.clips_from_start = true
	deck.cards.shuffle()
	draw_index = 0
	match_state = IntroFlashMatch.new()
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

# --- The host's round ----------------------------------------------------------------------------

func _start_track() -> void:
	if match_state == null or match_over:
		return
	if draw_index >= deck.cards.size():
		deck.cards.shuffle()
		draw_index = 0
	match_state.start_track(deck.cards[draw_index])
	draw_index += 1
	bot_pending.clear()
	# The next track loads on every peer while this one plays (none past the end of the deck).
	var next_url: String = deck.cards[draw_index].url if draw_index < deck.cards.size() else ""
	_broadcast("_client_track", [match_state.card.url, next_url, match_state.track_number, match_state.scores])

## The track starts, or goes on from where a booking stopped it.
func _play_track() -> void:
	var left: float = _mode().track_seconds - match_state.position
	# Each bot decides whether it knows the track and, if so, when it books in what is left of it.
	for peer: int in bots:
		var knowledge: float = (bots[peer] as BotPlayer).profile.naming_knowledge
		if match_state.can_book(peer) and randf() < _mode().bot_booking_chance(knowledge):
			bot_pending[peer] = _mode().bot_booking_delay(knowledge, left)
	_broadcast("_client_play", [match_state.run, match_state.position, match_state.track_number])

## After a wrong answer (or a booker who left) the track goes on, unless nobody is left to book.
func _after_wrong() -> void:
	if match_state.all_locked_out():
		_reveal(0, 0)
	else:
		_play_track()

func _reveal(winner: int, points: int) -> void:
	match_state.reveal()
	bot_pending.clear()
	_broadcast("_client_reveal", [match_state.card.to_dict(), winner, points, match_state.booked_at, match_state.scores, match_state.track_number])

# --- Clients -------------------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _client_track(url: String, next_url: String, track: int, updated_scores: Dictionary) -> void:
	match_over = false
	track_number = track
	phase = "PREPARE"
	tier = -1
	run = 0
	booker = 0
	locked_out.clear()
	last_reveal = {}
	scores = updated_scores.duplicate()
	seconds_left = _mode().track_seconds
	phase_duration = seconds_left
	playing = false
	played = 0.0
	mystery_card.flip_to_back()
	steps.show_step(-1)
	_show_answer_panel(false)
	# Loaded paused at the start: the track then plays from its first sound.
	AudioDirector.play_stream_url(url, true)
	AudioDirector.prefetch_next(next_url)
	cassette.start_playback(seconds_left, "")
	cassette.pause_playback(tr("IF_LOADING"))
	tape_drop.hold_clock(TapeDrop.Kind.TURN)
	_refresh_hud()
	if is_instance_valid(turn_stinger):
		turn_stinger.play_stinger(tr("IF_PB_LISTEN"), tr("IF_PB_LISTEN_SUB"), TurnStinger.Accent.CYAN, "token_bling", "♩")

## A track that arrives after it started playing (a lagging peer) joins where it should be.
func _on_stream_started() -> void:
	if phase == IntroFlashMatch.PLAYING and playing:
		AudioDirector.seek(AudioDirector.get_track_lead_in() + played)

## The track plays from `at_seconds` of it: from its first sound when that is 0, from where
## a booking paused it otherwise. `new_run` counts the times the host started or resumed it.
@rpc("authority", "call_local", "reliable")
func _client_play(new_run: int, at_seconds: float, track: int) -> void:
	if track != track_number:
		return
	phase = IntroFlashMatch.PLAYING
	run = new_run
	booker = 0
	played = at_seconds
	playing = true
	seconds_left = maxf(_mode().track_seconds - at_seconds, 0.0)
	phase_duration = _mode().track_seconds
	_show_answer_panel(false)
	_update_tier()
	if at_seconds <= 0.0:
		AudioDirector.seek(AudioDirector.get_track_lead_in())
		AudioDirector.resume_stream()
		cassette.start_playback(seconds_left, "")
	else:
		AudioDirector.resume_stream()
		cassette.resume_playback()
	_refresh_hud()

## Lights the point tier the local track is in.
func _update_tier() -> void:
	var now: int = _mode().tier_at(played)
	if now != tier:
		tier = now
		steps.show_step(tier)

@rpc("authority", "call_local", "reliable")
func _client_booked(peer: int, seconds: float, track: int) -> void:
	if track != track_number:
		return
	phase = IntroFlashMatch.BOOKED
	booker = peer
	seconds_left = seconds
	phase_duration = seconds
	_pause_track()
	SoundManager.play_chip_clack()
	_show_answer_panel(peer == _local_peer())
	# The answer clock waits for the handoff; the booker's first keystroke starts it at once.
	tape_drop.hold_clock(TapeDrop.Kind.PHASE, peer)
	_refresh_hud()
	if is_instance_valid(turn_stinger):
		var is_mine: bool = peer == _local_peer()
		var p_name: String = _player_name(peer).to_upper()
		var sub: String = tr("IF_PB_YOUR_ANSWER_SUB") if is_mine else ""
		turn_stinger.play_stinger(tr("IF_PB_BOOKED") % p_name, sub, TurnStinger.Accent.GOLD, "star_sparkle", "♫", TurnStinger.Tier.ACTOR if is_mine else TurnStinger.Tier.SPECTATOR, seats_row.seat_for(peer))

## `penalty`: the points the wrong answer cost (0 after the first fragments or with the rule off).
@rpc("authority", "call_local", "reliable")
func _client_wrong(peer: int, track: int, penalty: int, updated_scores: Dictionary) -> void:
	if track != track_number:
		return
	locked_out[peer] = penalty
	scores = updated_scores.duplicate()
	booker = 0
	_show_answer_panel(false)
	SoundManager.play_failure()
	_refresh_hud()

@rpc("authority", "call_local", "reliable")
func _client_reveal(card: Dictionary, winner: int, points: int, booked_at: float, updated_scores: Dictionary, track: int) -> void:
	if track != track_number:
		return
	phase = IntroFlashMatch.REVEAL
	booker = 0
	last_reveal = {"card": card, "winner": winner, "points": points, "at": booked_at}
	scores = updated_scores.duplicate()
	seconds_left = maxf(_mode().verdict_cooldown_seconds, 1.0)
	phase_duration = seconds_left
	playing = false
	_show_answer_panel(false)
	mystery_card.setup(Card.from_dict(card), false)
	mystery_card.reveal(true)
	mystery_card.show_verdict(winner != 0)
	%MatchRecap.record_buzzer(Card.from_dict(card), winner, booked_at, locked_out.keys())
	if winner == _local_peer():
		SoundManager.play_success()
	# The reveal plays the track on until the next one: from where the right answer stopped it, or
	# from its first sound when nobody got it.
	if winner == 0:
		AudioDirector.seek(AudioDirector.get_track_lead_in())
	AudioDirector.resume_stream()
	cassette.start_playback(seconds_left, "")
	_refresh_hud()

func _pause_track() -> void:
	playing = false
	cassette.pause_playback(tr("IF_STOPPED"))

# --- Booking and answering -----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_SPACE:
		return
	if answer_input.has_focus() or chat_box.is_expanded or OverlayManager.is_any_modal_open():
		return
	get_viewport().set_input_as_handled()
	_request_book()

func _can_book_locally() -> bool:
	return not paused and not match_over and phase == IntroFlashMatch.PLAYING and not locked_out.has(_local_peer())

## A booking carries the seconds this peer has played of the track.
func _request_book() -> void:
	if not _can_book_locally():
		return
	if _authority():
		_offer_book(_local_peer(), track_number, run, played)
	else:
		_server_book.rpc_id(1, track_number, run, played)

## The race: decided by the bookers' own times, not by who reaches the host first.
@rpc("any_peer", "reliable")
func _server_book(track: int, booking_run: int, local_seconds: float) -> void:
	if _authority():
		_offer_book(multiplayer.get_remote_sender_id(), track, booking_run, local_seconds)

## Host: a booking enters the window (`IntroFlashMatch.offer_booking`); with nobody else left
## who could book, the window closes at once.
func _offer_book(peer: int, track: int, booking_run: int, local_seconds: float) -> void:
	# No booking before the track has played anything.
	if paused or phase == "PREPARE" or match_state == null:
		return
	if not match_state.offer_booking(peer, track, booking_run, local_seconds, match_state.position, _round_trip_of(peer)):
		return
	if match_state.all_bookable_offered():
		var winner: int = match_state.close_booking_window()
		if winner != 0:
			_accept_book(winner)

## Seconds of round trip to `peer` as the transport measures it (0 for this peer and the bots).
func _round_trip_of(peer: int) -> float:
	if peer == _local_peer() or bots.has(peer):
		return 0.0
	return NetworkManager.round_trip_seconds(peer)

## Host: `peer` won the race and answers now (`match_state.book` already ran).
func _accept_book(peer: int) -> void:
	var track: int = match_state.track_number
	bot_pending.clear()
	if bots.has(peer):
		bot_pending[peer] = randf_range(BOT_ANSWER_DELAY.x, BOT_ANSWER_DELAY.y)
	seconds_left = _mode().answer_seconds
	_broadcast("_client_booked", [peer, _mode().answer_seconds, track])

func _submit_answer() -> void:
	if phase != IntroFlashMatch.BOOKED or booker != _local_peer() or paused:
		return
	var text: String = answer_input.text.strip_edges()
	if text.is_empty():
		return
	if _authority():
		_accept_answer(_local_peer(), text, track_number)
	else:
		_server_answer.rpc_id(1, text, track_number)

@rpc("any_peer", "reliable")
func _server_answer(text: String, track: int) -> void:
	if _authority():
		_accept_answer(multiplayer.get_remote_sender_id(), text, track)

func _accept_answer(peer: int, text: String, track: int) -> void:
	if paused or match_state == null:
		return
	var result: Dictionary = match_state.answer(peer, text, track)
	if result.is_empty():
		return
	if result["right"]:
		_reveal(peer, int(result["points"]))
		return
	_broadcast("_client_wrong", [peer, track, int(result["penalty"]), match_state.scores])
	_after_wrong()

func _show_answer_panel(visible_panel: bool) -> void:
	answer_panel.visible = visible_panel
	answer_input.clear()
	if visible_panel:
		answer_input.grab_focus()

# --- Clock, bots ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_clock()
	if paused or match_over or phase == "IDLE":
		return
	# Until the tape drops, the clock, the track and the bots stand still. The track is
	# prepared during the handoff and plays on the drop.
	if phase != IntroFlashMatch.REVEAL:
		delta = tape_drop.consume(delta)
	if phase == "PREPARE":
		if _authority() and match_state != null and not tape_drop.is_holding():
			_play_track()
		return
	seconds_left = maxf(seconds_left - delta, 0.0)
	if playing:
		played += delta
		_update_tier()
		if played >= _mode().track_seconds:
			_pause_track()
	if not _authority() or match_state == null:
		return
	match_state.advance(delta)
	# The booking window holds the round until it names the winner.
	if match_state.booking_window_open():
		var winner: int = match_state.tick_booking_window(delta)
		if winner != 0:
			_accept_book(winner)
		return
	_run_bots(delta)
	if phase == IntroFlashMatch.PLAYING and match_state.is_time_up():
		# The whole track has played and nobody got it.
		_reveal(0, 0)
		return
	if seconds_left > 0.0:
		return
	match phase:
		IntroFlashMatch.BOOKED:
			# Out of time: an empty answer, as wrong as a wrong one.
			_accept_answer(match_state.booker, "", match_state.track_number)
		IntroFlashMatch.REVEAL:
			if match_state.is_over():
				_end_match()
			else:
				_start_track()

func _run_bots(delta: float) -> void:
	for peer: int in bot_pending.keys():
		# A booking won meanwhile clears the plans of the others.
		if not bot_pending.has(peer):
			continue
		bot_pending[peer] -= delta
		if bot_pending[peer] > 0.0:
			continue
		bot_pending.erase(peer)
		var bot: BotPlayer = bots[peer]
		if match_state.phase == IntroFlashMatch.BOOKED and match_state.booker == peer:
			var knows: bool = randf() < clampf(bot.profile.naming_knowledge + 0.3, 0.0, 1.0)
			_accept_answer(peer, match_state.card.title if knows else "zzz", match_state.track_number)
			return
		# A bot's own clock is the host's.
		_offer_book(peer, match_state.track_number, match_state.run, match_state.position)

func _update_clock() -> void:
	var mode: TurnClock.Mode = TurnClock.Mode.LISTENING
	var caption: String = ""
	match phase:
		"IDLE":
			mode = TurnClock.Mode.IDLE
		"PREPARE":
			mode = TurnClock.Mode.PAUSED
			caption = tr("IF_LOADING")
		IntroFlashMatch.PLAYING:
			caption = tr("AR_CLOCK_LISTEN")
		IntroFlashMatch.BOOKED:
			mode = TurnClock.Mode.BETTING
			caption = tr("AR_CLOCK_ANSWER")
		IntroFlashMatch.REVEAL:
			mode = TurnClock.Mode.PAUSED
			caption = tr("MQ_CLOCK_NEXT")
	if paused:
		mode = TurnClock.Mode.PAUSED
		caption = tr("CLOCK_PAUSED")
	match_clock.show_state(mode, caption, seconds_left, maxf(phase_duration, 1.0))

# --- HUD -----------------------------------------------------------------------------------------

func _refresh_hud() -> void:
	mode_label.text = _mode().mode_name.to_upper()
	round_label.text = tr("IF_HUD_TRACK") % [maxi(track_number, 1), _mode().tracks_per_match]
	book_button.disabled = not _can_book_locally()
	book_button.visible = phase != IntroFlashMatch.BOOKED and phase != IntroFlashMatch.REVEAL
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
		model.active = peer == booker
		model.set_status_pair(_seat_status(peer))
		models.append(model)
	seats_row.apply(models)

func _seat_status(peer: int) -> Array:
	if phase == IntroFlashMatch.REVEAL and not last_reveal.is_empty():
		if int(last_reveal["winner"]) == peer:
			return [PlayerSeat.Status.WON, "+%d" % int(last_reveal["points"])]
		return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]
	if peer == booker:
		return [PlayerSeat.Status.GUESSING, tr("IF_SEAT_ANSWERING")]
	if locked_out.has(peer):
		var penalty: int = int(locked_out[peer])
		return [PlayerSeat.Status.LOST, tr("IF_SEAT_LOCKED_PENALTY") % penalty if penalty > 0 else tr("IF_SEAT_LOCKED")]
	return [PlayerSeat.Status.LISTENING, tr("AR_SEAT_LISTENING")]

func _update_banner() -> void:
	if phase == "IDLE" or match_over:
		phase_banner.hide_banner()
		phase_pill.hide_banner()
		return
	if phase == IntroFlashMatch.REVEAL and not last_reveal.is_empty():
		var card: Dictionary = last_reveal["card"]
		var winner: int = int(last_reveal["winner"])
		var title: String = tr("IF_PB_NOBODY") if winner == 0 else tr("IF_PB_RIGHT") % [_player_name(winner).to_upper(), int(last_reveal["points"])]
		var subtitle: String = tr("MQ_PB_REVEAL") % [card["title"], card["artist"]]
		var accent: PhaseBanner.Accent = PhaseBanner.Accent.OK if winner != 0 else PhaseBanner.Accent.KO
		phase_banner.show_phase(title, subtitle, accent)
		phase_pill.show_phase(title, subtitle, accent)
		return
	phase_banner.hide_banner()
	if phase == IntroFlashMatch.BOOKED:
		if booker == _local_peer():
			phase_pill.show_phase(tr("IF_PB_YOUR_ANSWER"), tr("IF_PB_YOUR_ANSWER_SUB"), PhaseBanner.Accent.GOLD)
		else:
			phase_pill.show_phase(tr("IF_PB_BOOKED") % _player_name(booker).to_upper(), "", PhaseBanner.Accent.PURPLE)
		return
	if locked_out.has(_local_peer()):
		phase_pill.show_phase(tr("IF_PB_LOCKED"), "", PhaseBanner.Accent.KO)
		return
	phase_pill.show_phase(tr("IF_PB_LISTEN"), tr("IF_PB_LISTEN_SUB"), PhaseBanner.Accent.CYAN)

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
	AudioDirector.stop_stream()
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

# --- Pause, menu, leaving --------------------------------------------------------------------------

func _open_menu() -> void:
	SoundManager.play_chip_clack()
	lifecycle.open_pause_menu()

func _on_pause_changed(is_paused: bool, _by_name: String, _is_authority: bool) -> void:
	paused = is_paused
	if is_paused:
		AudioDirector.pause_stream()
	elif playing or phase == IntroFlashMatch.REVEAL:
		AudioDirector.resume_stream()

func _player_left(peer: int) -> void:
	scores.erase(peer)
	if not _authority() or match_state == null or match_over:
		_update_seats()
		return
	var booker_left: bool = match_state.remove_peer(peer)
	bot_pending.erase(peer)
	if match_state.peers.is_empty():
		_end_match()
	elif booker_left:
		_after_wrong()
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
