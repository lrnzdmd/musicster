class_name MusicabandaScene
extends Control

const CARD_SCENE: PackedScene = preload("res://scenes/ui/Card.tscn")
const PODIUM_SCENE: PackedScene = preload("res://scenes/overlays/GameOverPodium.tscn")

## Adaptive card sizing. Every option card is sized to the largest factor that still fits
## them all in the area between the effects strip above and the bottom bar below; cards are
## resized (not `scale`d) so they render at native resolution.
## The limits (min, max, step, padding) are exports of the `AdaptiveCardRow` node; the base card
## size is the layout profile's (`_card_base_size()`).

## Air the power bar leaves inside the dock, so its page arrows never touch the cassette.
const DOCK_SIDE_ROOM: float = 80.0
## How long a seat chip shows the power its owner just fired.
const POWER_FLASH_MSEC: int = 1500
## Alpha of the option cards that are neither the chosen nor the correct one at the verdict.
const DIMMED_CARD_ALPHA: float = 0.35
## The verdict stays on screen at least this long, even with a cooldown rule of zero.
const MIN_VERDICT_SECONDS: float = 0.6
## ChatBox offsets (relative to the bottom-right corner of the bottom bar). The chat grows
## down and to the right from its top-left corner, so it is moved up and left when opened.
const CHAT_OFFSET_COLLAPSED: Vector2 = Vector2(-280.0, -48.0)
const CHAT_OFFSET_EXPANDED: Vector2 = Vector2(-360.0, -300.0)

@onready var mode_label: Label = %ModeLabel
@onready var round_label: Label = %RoundLabel
@onready var turn_clock: TurnClock = %TurnClock
@onready var seats_row: SeatsRowView = %SeatsRow
@onready var pause_sync: PauseSync = %PauseSync
@onready var lifecycle: MatchLifecycle = %MatchLifecycle
@onready var match_clock: MatchClock = %MatchClock
@onready var card_fit: AdaptiveCardRow = %AdaptiveCardRow
@onready var phase_pill: PhaseBanner = get_node_or_null("%PhasePill") as PhaseBanner
@onready var phase_banner: PhaseBanner = %PhaseBanner
@onready var turn_stinger: TurnStinger = get_node_or_null("%TurnStinger") as TurnStinger
@onready var tape_drop: TapeDrop = %TapeDrop
@onready var effects_strip: ActiveEffectsStrip = %EffectsStrip
@onready var options_center: CenterContainer = %OptionsCenter
@onready var options_row: HBoxContainer = %OptionsRow
@onready var input_panel: PanelContainer = %InputPanel
@onready var artist_input: LineEdit = %ArtistInput
@onready var title_input: LineEdit = %TitleInput
@onready var submit_button: Button = %SubmitButton
@onready var player_view: VBoxContainer = %PlayerView
@onready var spectator_view: VBoxContainer = %SpectatorView
@onready var spectator_title: Label = %SpectatorTitle
@onready var spectator_subtitle: Label = %SpectatorSubtitle
@onready var console_status_badge: Label = %ConsoleStatusBadge
@onready var verdict_row: HBoxContainer = %VerdictRow
@onready var verdict_label: Label = %VerdictLabel
@onready var cassette: CassettePlayer = %CassettePlayer
@onready var wallet: TokenWallet = cassette.wallet
@onready var center_dock: HBoxContainer = %CenterDock
@onready var power_bar: PowerBar = %PowerBar
@onready var power_caption: Label = power_bar.caption
@onready var option_effects: OptionEffects = %OptionEffects
@onready var action_controls: HBoxContainer = %ActionControls
@onready var skip_button: Button = %SkipButton
@onready var guess_button: Button = %GuessButton
@onready var chat_box: ChatBox = %ChatBox
@onready var menu_btn: Button = %MenuButton

var state: MusicabandaMatch = null
var deck: Deck = null
var draw_index: int = 0
var turn: int = 0
var question: int = 0
var round_number: int = 0
var active_peer: int = 0
var seconds_left: float = 0.0
var scores: Dictionary = {}
var tokens: Dictionary = {}
var cooldowns: Dictionary = {}
var effects: Dictionary = {}
var ready_peers: Dictionary = {}
var bots: Dictionary = {}
var bot_pending: Dictionary = {}
var paused: bool = false
var match_over: bool = false
var audio: PowerAudio
var podium: GameOverPodium
var naming: bool = false
var naming_seconds_left: float = 0.0
var feedback: MusicabandaFeedback
var resolving: bool = false
## power id -> PowerCard: the powers the local player can fire right now (helps on their own
## turn, disturbances otherwise).
var power_cards: Dictionary:
	get:
		return power_bar.cards
## The player who armed *Raddoppio* this turn (their seat says so), 0 when nobody did.
var _doubled_peer: int = 0
## peer_id -> PlayerSeat. Built once and refreshed in place by the seats row, so the seats can
## animate their own changes instead of being rebuilt (and losing every tween) on each refresh.
var seat_nodes: Dictionary:
	get:
		return seats_row.seats
## peer_id -> {"text": String, "until": int}: the seat chip that names the power its owner
## has just fired, until the tick count `until` (msec).
var _power_flashes: Dictionary = {}
## What the banner and the seats say about the answer being resolved: points, the chosen and
## the correct option, and the answer's artist and title. Empty while a question is open.
var _verdict: Dictionary = {}

@onready var _start_countdown: StartCountdown = %StartCountdown

## Seconds left before the next question, counted down on every peer while the verdict shows.
var _verdict_cooldown_timer: float = 0.0
## Host: the verdict on screen is the turn clock running out, so the next player's turn follows
## it instead of another question.
var _turn_ends_after_verdict: bool = false
## True while the current question waits for its track to play for the player on turn: the
## clock, the effects and the answers hold on every peer (`MusicabandaMatch.audio_ready`).
var audio_waiting: bool = false
## Host: the question after the current one, dealt ahead so its track can be prefetched.
var _next_deal: Dictionary = {}

func _authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()

func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1

func _mode() -> MusicabandaGameMode:
	return GameRules.active_mode as MusicabandaGameMode

func _ready() -> void:
	menu_btn.pressed.connect(_open_menu)
	# Same hover/press give as the classic match's buttons.
	for btn: Button in [menu_btn, submit_button, skip_button, guess_button]:
		ButtonJuice.attach(btn)
	OverlayManager.modal_opened.connect(_modal_opened)
	OverlayManager.modal_closed.connect(_modal_closed)
	pause_sync.pause_changed.connect(_on_pause_changed)
	lifecycle.player_left.connect(_player_left)
	match_clock.clock = turn_clock
	if _mode() == null:
		return
	audio = PowerAudio.new()
	add_child(audio)
	_build_controls()
	options_center.resized.connect(_apply_card_scale_now)
	option_effects.crazy_scale = card_fit.snap_down(clampf(_mode().crazy_scale_factor, card_fit.min_scale, 1.0))
	feedback = MusicabandaFeedback.new()
	add_child(feedback)
	# Seats and HUD exist from the start countdown on, before the first question arrives.
	for peer: int in NetworkManager.players:
		scores[peer] = 0
		tokens[peer] = _mode().starting_tokens
	_update_header()
	_update_seats()
	_update_controls()
	_update_clock()
	_update_phase_banner()
	_start_countdown.countdown_finished.connect(_on_start_countdown_finished)
	if _authority():
		ready_peers[_local_peer()] = true
		_try_start.call_deferred()
	else:
		_server_ready.rpc_id(1)

## Wires the scene's own controls. The power bar is filled per turn (`_sync_power_bar`).
func _build_controls() -> void:
	# The top-bar clock shows the time; a second counter on the deck only competed with it.
	cassette.counter_label.visible = false
	submit_button.pressed.connect(_on_console_submit)
	artist_input.text_submitted.connect(func(_text: String) -> void: _on_console_submit())
	title_input.text_submitted.connect(func(_text: String) -> void: _on_console_submit())
	artist_input.text_changed.connect(func(_text: String) -> void: _sync_draft())
	title_input.text_changed.connect(func(_text: String) -> void: _sync_draft())
	artist_input.gui_input.connect(_on_input_gui_input.bind(artist_input))
	title_input.gui_input.connect(_on_input_gui_input.bind(title_input))
	skip_button.text = _skip_button_text()
	skip_button.pressed.connect(_request_skip)
	guess_button.pressed.connect(_request_naming)
	chat_box.header_btn.pressed.connect(_dock_chat)
	power_bar.activated.connect(_request_power)
	power_bar.hovered.connect(_on_power_hovered)
	power_bar.unhovered.connect(_on_power_unhovered)
	_update_controls()

## Opponents get the disturbances, the player whose turn it is gets the helps. The bar stays
## centered in the dock while action buttons sit in their own dedicated right wing.
func _sync_power_bar(own_turn: bool) -> void:
	var kind: PowerSpec.Kind = PowerSpec.Kind.HELP if own_turn else PowerSpec.Kind.DISTURB
	power_bar.row_width = 1240.0
	var entries: Array[Dictionary] = []
	for id: String in _mode().powers_of_kind(kind):
		var spec: PowerSpec = _mode().power_spec(id)
		entries.append({"id": id, "title": PowerCatalog.title(id), "description": PowerCatalog.description(id, spec), "cost": _mode().power_cost(id), "cooldown": spec.cooldown})
	if own_turn:
		entries.append({
			"id": "skip",
			"title": tr("MB_FX_SKIP"),
			"description": tr("MB_FX_SKIP_DESC"),
			"cost": _mode().skip_cost,
			"cooldown": 0.0
		})
	power_bar.show_powers(entries)

func _skip_button_text() -> String:
	var cost: int = _mode().skip_cost
	return tr("MB_SKIP_COST_ONE") if cost == 1 else tr("MB_SKIP_COST") % cost

func _on_power_hovered(_effect_name: String, cost: int) -> void:
	wallet.preview_spend(cost)

func _on_power_unhovered(_effect_name: String) -> void:
	wallet.clear_preview()

## The chat grows down and to the right when opened, which would leave the screen from the
## bottom-right corner: lift and shift it so the whole window stays visible.
func _dock_chat() -> void:
	var offsets: Vector2 = CHAT_OFFSET_EXPANDED if chat_box.is_expanded else CHAT_OFFSET_COLLAPSED
	chat_box.offset_left = offsets.x
	chat_box.offset_top = offsets.y
	_align_action_controls()

## When chat is visible in multiplayer, action buttons lift cleanly above it; in solo / bots
## they sit perfectly aligned on the bottom baseline with the cards.
func _align_action_controls() -> void:
	var action_margin: MarginContainer = $BottomBar/ActionMargin as MarginContainer
	if action_margin == null:
		return
	if chat_box != null and chat_box.visible:
		action_margin.offset_bottom = -54.0
		action_margin.offset_top = -110.0
	else:
		action_margin.offset_bottom = -4.0
		action_margin.offset_top = -60.0

## The console's one button and Enter in either field: the first press opens the answer,
## the second sends it.
func _on_console_submit() -> void:
	if not _mode().is_hardcore:
		return
	if not naming:
		_request_naming()
		artist_input.grab_focus()
	else:
		_submit_text()

func _on_input_gui_input(event: InputEvent, field: LineEdit) -> void:
	if not _mode().is_hardcore or not _is_my_turn() or not _can_act() or naming:
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event != null and mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
		_request_naming()
		field.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if not _mode().is_hardcore or not _is_my_turn() or not _can_act():
		return
	if OverlayManager.is_any_modal_open() or chat_box.is_expanded:
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if not naming:
		if key_event.keycode == KEY_SPACE or key_event.keycode == KEY_ENTER:
			get_viewport().set_input_as_handled()
			_request_naming()
			artist_input.grab_focus()
		elif key_event.unicode >= 32 and not key_event.ctrl_pressed and not key_event.alt_pressed and not key_event.meta_pressed:
			get_viewport().set_input_as_handled()
			_request_naming()
			var char_typed: String = char(key_event.unicode)
			artist_input.text = char_typed
			artist_input.grab_focus()
			artist_input.caret_column = artist_input.text.length()
			_sync_draft()
	else:
		if key_event.keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			if artist_input.has_focus():
				title_input.grab_focus()
			else:
				artist_input.grab_focus()

@rpc("any_peer", "reliable")
func _server_ready() -> void:
	if _authority():
		var peer: int = multiplayer.get_remote_sender_id()
		if NetworkManager.players.has(peer) and not NetworkManager.players[peer].get("is_bot", false):
			ready_peers[peer] = true
			_try_start()

func _try_start() -> void:
	if state != null:
		return
	for peer: int in NetworkManager.players:
		if not NetworkManager.players[peer].get("is_bot", false) and not ready_peers.has(peer):
			return
	deck = GameSession.load_match_deck()
	var cards_per_question: int = _mode().cards_per_question
	if deck == null or deck.cards.size() < cards_per_question:
		MessageModal.show_message(tr("SP_DECK_TOO_SMALL"), tr("MSG_BANDA_DECK_SMALL_BODY") % cards_per_question, MessageModal.Kind.WARNING)
		SceneRouter.change_scene.call_deferred(SceneRouter.AppScene.LOBBY)
		return
	deck.cards.shuffle()
	draw_index = 0
	_next_deal = {}
	state = MusicabandaMatch.new()
	state.setup(_mode(), NetworkManager.players.keys())
	bots.clear()
	for peer: int in state.peers:
		var info: Dictionary = NetworkManager.players[peer]
		if info.get("is_bot", false):
			var bot: BotPlayer = BotPlayer.new()
			bot.setup(peer, info.get("name", "Bot"), info.get("difficulty", BotDifficultyProfile.DifficultyLevel.MEDIO))
			bots[peer] = bot
	# Show start countdown before first question on all peers
	if multiplayer.has_multiplayer_peer():
		rpc("_play_start_countdown")
	else:
		_play_start_countdown()

@rpc("authority", "call_local")
func _play_start_countdown() -> void:
	if _start_countdown:
		_start_countdown.start_countdown()
	else:
		_next_turn()

func _on_start_countdown_finished() -> void:
	if _authority():
		_next_turn()

func _next_turn() -> void:
	if not state.next_turn():
		_end_match()
		return
	_new_question()

func _new_question() -> void:
	# A question dealt for another reason (a leaver's turn passing on) is not the end of a turn.
	_turn_ends_after_verdict = false
	var dealt: Dictionary = _next_deal if not _next_deal.is_empty() else _deal()
	var cards: Array[Card] = dealt["cards"]
	var url: String = cards[dealt["correct"]].url
	# The clock waits for a human on turn to hear a real track; a bot needs no audio.
	var wait_for_audio: bool = not url.strip_edges().is_empty() and not bots.has(state.active_peer) and state.wants_audio_wait()
	state.new_question(cards, dealt["correct"], wait_for_audio)
	# The next question is dealt now, so every peer can load its track while this one plays.
	_next_deal = _deal()
	var next_cards: Array[Card] = _next_deal["cards"]
	var next_url: String = next_cards[_next_deal["correct"]].url
	bot_pending.clear()
	for peer: int in bots:
		bot_pending[peer] = (bots[peer] as BotPlayer).get_think_time()
	var projected: Array = [] if _mode().is_hardcore else state.public_options()
	_broadcast("_client_question", [projected, url, next_url, wait_for_audio, state.active_peer, state.turn, state.question, state.round_number, state.seconds_left, state.scores, state.tokens, state.cooldowns])

## The options of one question and which of them plays: {"cards", "correct"}.
func _deal() -> Dictionary:
	var cards_per_question: int = _mode().cards_per_question
	if draw_index + cards_per_question > deck.cards.size():
		deck.cards.shuffle()
		draw_index = 0
	var cards: Array[Card] = []
	for index: int in range(cards_per_question):
		cards.append(deck.cards[draw_index])
		draw_index += 1
	return {"cards": cards, "correct": randi_range(0, cards.size() - 1)}

func _broadcast(method: StringName, args: Array) -> void:
	if multiplayer.has_multiplayer_peer():
		var remote_args: Array = [method]
		remote_args.append_array(args)
		callv("rpc", remote_args)
	else:
		callv(method, args)

## `next_url` is the track of the question after this one, loaded once this one is (the host has
## already dealt it). `wait_for_audio`: the clock holds until the player on turn hears `url`.
@rpc("authority", "call_local", "reliable")
func _client_question(options: Array, url: String, next_url: String, wait_for_audio: bool, peer: int, sequence: int, item: int, round_id: int, remaining: float, updated_scores: Dictionary, updated_tokens: Dictionary, updated_cooldowns: Dictionary) -> void:
	var new_turn: bool = sequence != turn
	audio_waiting = wait_for_audio
	if new_turn:
		feedback.clear()
		_doubled_peer = 0
		if is_instance_valid(turn_stinger):
			var is_mine: bool = peer == _local_peer()
			var p_name: String = _name(peer)
			var sub: String = tr("MB_PB_MY_TURN_HARDCORE_SUB") if _mode().is_hardcore else tr("MB_PB_MY_TURN_SUB")
			turn_stinger.play_turn(is_mine, p_name, sub if is_mine else "", seats_row.seat_for(peer))
	match_over = false
	active_peer = peer
	turn = sequence
	question = item
	round_number = round_id
	seconds_left = remaining
	naming = false
	resolving = false
	scores = updated_scores.duplicate()
	tokens = updated_tokens.duplicate()
	cooldowns = updated_cooldowns.duplicate()
	# A new track ends the disturbances; a shield the player bought lasts its own time,
	# unless the turn itself is over.
	for effect_name: String in effects.keys():
		if new_turn or not _mode().power_spec(effect_name).is_help():
			_end_effect(effect_name)
	_verdict.clear()
	_power_flashes.clear()
	audio.set_paused(paused)
	artist_input.clear()
	title_input.clear()
	artist_input.theme_type_variation = &"NameField"
	title_input.theme_type_variation = &"NameField"
	verdict_row.visible = false
	verdict_label.text = ""
	GameSession.current_turn_phase = "MUSICABANDA_LISTENING"
	# A new turn gets the full handoff; the next track of the same turn only waits until it is
	# loaded everywhere, so no second of the turn clock is spent on silence.
	tape_drop.load_tape(remaining, url, TapeDrop.Kind.TURN if new_turn else TapeDrop.Kind.TRACK, peer)
	if wait_for_audio and _is_my_turn():
		AudioDirector.notify_when_loaded(url, _report_audio.bind(sequence, item))
	AudioDirector.prefetch_next(next_url)
	for child: Node in options_row.get_children():
		options_row.remove_child(child)
		child.queue_free()
	var cards: Array[CardUI] = []
	for index: int in range(options.size()):
		var card: CardUI = CARD_SCENE.instantiate() as CardUI
		options_row.add_child(card)
		card.setup(Card.from_dict(options[index]), true)
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.tooltip_text = ThemeManager.tip(["%s — %s" % [options[index]["artist"], options[index]["title"]]])
		card.clicked.connect(func(_card: CardUI) -> void: _request_guess(index))
		card.set_meta(&"option_index", index)
		MusicabandaFeedback.enter(card, index)
		cards.append(card)
	var items: Array[Control] = []
	items.assign(cards)
	option_effects.bind(options_row, items, cards)
	_apply_adaptive_card_scale()
	_refresh_hud()

## The player on turn tells the host whether the question's track plays for them (GAME_AUDIT §2.5).
func _report_audio(ok: bool, sequence: int, item: int) -> void:
	if sequence != turn or item != question or match_over:
		return
	if _authority():
		_accept_audio(_local_peer(), sequence, item, ok)
	else:
		_server_audio.rpc_id(1, sequence, item, ok)

@rpc("any_peer", "reliable")
func _server_audio(sequence: int, item: int, ok: bool) -> void:
	if _authority():
		_accept_audio(multiplayer.get_remote_sender_id(), sequence, item, ok)

## Host: the track plays, so the clock starts; or it could not load, so another one is dealt.
func _accept_audio(peer: int, sequence: int, item: int, ok: bool) -> void:
	if state == null:
		return
	match state.report_audio(peer, sequence, item, ok):
		MusicabandaMatch.AudioReport.STARTED:
			_broadcast("_client_audio_ready", [sequence, item, state.seconds_left])
		MusicabandaMatch.AudioReport.LOST:
			_new_question()

## Every peer: the clock of this question starts now, from `remaining`.
@rpc("authority", "call_local", "reliable")
func _client_audio_ready(sequence: int, item: int, remaining: float) -> void:
	if sequence != turn or item != question:
		return
	audio_waiting = false
	seconds_left = remaining
	# The cassette's own countdown ran while the track loaded: it follows the turn clock again.
	cassette.time_left = remaining
	_refresh_hud()

func _request_guess(index: int) -> void:
	if OverlayManager.is_any_modal_open() or paused or match_over:
		return
	if _authority():
		_accept_guess(_local_peer(), index, turn, question)
	else:
		_server_guess.rpc_id(1, index, turn, question)

@rpc("any_peer", "reliable")
func _server_guess(index: int, sequence: int, item: int) -> void:
	if _authority():
		_accept_guess(multiplayer.get_remote_sender_id(), index, sequence, item)

func _accept_guess(peer: int, index: int, sequence: int, item: int) -> void:
	if paused or _mode().is_hardcore:
		return
	var points: int = state.guess(peer, index, sequence, item)
	if points == 0:
		return
	_feedback(points, index)

func _request_naming() -> void:
	if paused or match_over or OverlayManager.is_any_modal_open():
		return
	if _authority():
		_begin_naming(_local_peer(), turn, question)
	else:
		_server_begin_naming.rpc_id(1, turn, question)

@rpc("any_peer", "reliable")
func _server_begin_naming(sequence: int, item: int) -> void:
	if _authority():
		_begin_naming(multiplayer.get_remote_sender_id(), sequence, item)

func _begin_naming(peer: int, sequence: int, item: int) -> void:
	if not paused and state.begin_naming(peer, sequence, item):
		if bots.has(peer):
			bot_pending[peer] = (bots[peer] as BotPlayer).get_think_time()
		_broadcast("_client_naming", [state.seconds_left])

@rpc("authority", "call_local", "reliable")
func _client_naming(remaining_turn: float) -> void:
	naming = true
	naming_seconds_left = MusicabandaMatch.NAMING_SECONDS
	seconds_left = remaining_turn
	GameSession.current_turn_phase = "MUSICABANDA_NAMING"
	cassette.pause_playback(tr("MB_RESPONSE"))
	tape_drop.end_hold()
	audio.set_paused(true)
	_refresh_hud()
	if _is_my_turn():
		artist_input.grab_focus()

func _sync_draft() -> void:
	if not naming or paused or _local_peer() != active_peer:
		return
	if _authority():
		state.update_draft(_local_peer(), artist_input.text, title_input.text, turn, question)
	else:
		_server_draft.rpc_id(1, artist_input.text, title_input.text, turn, question)

@rpc("any_peer", "reliable")
func _server_draft(artist: String, title: String, sequence: int, item: int) -> void:
	if _authority() and not paused:
		state.update_draft(multiplayer.get_remote_sender_id(), artist, title, sequence, item)

func _submit_text() -> void:
	if not naming or paused or match_over or OverlayManager.is_any_modal_open():
		return
	if _authority():
		_accept_text(_local_peer(), artist_input.text, title_input.text, turn, question)
	else:
		_server_text.rpc_id(1, artist_input.text, title_input.text, turn, question)

@rpc("any_peer", "reliable")
func _server_text(artist: String, title: String, sequence: int, item: int) -> void:
	if _authority():
		_accept_text(multiplayer.get_remote_sender_id(), artist, title, sequence, item)

func _accept_text(peer: int, artist: String, title: String, sequence: int, item: int) -> void:
	if paused:
		return
	var result: Dictionary = state.guess_text(peer, artist, title, sequence, item)
	if result.is_empty():
		return
	_feedback(result["points"], -1, result["artist_ok"], result["title_ok"])

func _feedback(points: int, selected_index: int, artist_ok: bool = false, title_ok: bool = false) -> void:
	state.phase = "VERDICT"
	var verdict: Dictionary = _answer_of_current_question()
	verdict.merge({"points": points, "selected": selected_index, "artist_ok": artist_ok, "title_ok": title_ok})
	_broadcast("_client_feedback", [state.scores, state.tokens, verdict])

## The correct option and its artist and title, as the verdict (and the skip) reveals them; the
## whole card too, now that it is answered, for the end-of-match recap.
func _answer_of_current_question() -> Dictionary:
	var answer: Card = state.options[state.correct_index]
	return {"correct": state.correct_index, "artist": answer.artist, "title": answer.title, "card": answer.to_dict()}

## The verdict (or the skip) of the question, in the recap: the player on turn got it or not.
func _record_answer(answer: Dictionary, got_it: bool) -> void:
	%MatchRecap.record(Card.from_dict(answer.get("card", answer)), [MatchRecap.result(active_peer, MatchRecap.Kind.RIGHT if got_it else MatchRecap.Kind.WRONG)])

@rpc("authority", "call_local", "reliable")
func _client_feedback(updated_scores: Dictionary, updated_tokens: Dictionary, verdict: Dictionary) -> void:
	resolving = true
	# The verdict reads the cards by option index: they go back to their places first.
	option_effects.clear()
	if _doubled_peer == active_peer:
		_doubled_peer = 0
	cassette.pause_playback(tr("MB_RESPONSE"))
	tape_drop.end_hold()
	audio.set_paused(true)
	scores = updated_scores.duplicate()
	tokens = updated_tokens.duplicate()
	_verdict = verdict.duplicate()
	_verdict_cooldown_timer = maxf(_mode().verdict_cooldown_seconds, MIN_VERDICT_SECONDS)
	_refresh_hud()
	var points: int = int(verdict["points"])
	_record_answer(verdict, points > 0)
	seats_row.react(active_peer, AvatarCatalog.Pose.CHEER if points > 0 else AvatarCatalog.Pose.SAD)
	var selected_index: int = int(verdict["selected"])
	var targets: Array[Control] = []
	var verdicts: Array[bool] = []
	if _mode().is_hardcore:
		verdict_row.visible = true
		verdict_label.text = tr("MB_PB_VERDICT_SUB") % [verdict["title"], verdict["artist"]]
		if _is_my_turn():
			artist_input.theme_type_variation = &"NameFieldVerdict"
			title_input.theme_type_variation = &"NameFieldVerdict"
			targets.assign([artist_input, title_input])
			verdicts.assign([verdict["artist_ok"], verdict["title_ok"]])
		else:
			targets.append(seat_nodes.get(active_peer) as Control)
			verdicts.append(points > 0)
	else:
		_show_verdict_on_cards(selected_index, int(verdict["correct"]))
		targets.append(options_row.get_child(selected_index) as Control)
		verdicts.append(points > 0)
		if points <= 0:
			targets.append(options_row.get_child(int(verdict["correct"])) as Control)
			verdicts.append(true)
	feedback.show_points(points, targets, verdicts)

## Dims every option but the chosen one and the correct one, and marks them: the correct one
## OK, a wrong choice KO.
func _show_verdict_on_cards(selected_index: int, correct_index: int) -> void:
	for index: int in range(options_row.get_child_count()):
		var card: CardUI = options_row.get_child(index) as CardUI
		var is_involved: bool = index == selected_index or index == correct_index
		card.modulate.a = 1.0 if is_involved else DIMMED_CARD_ALPHA
		card.mouse_default_cursor_shape = Control.CURSOR_ARROW
		if index == correct_index:
			card.show_verdict(true)
		elif index == selected_index:
			card.show_verdict(false)

func _request_skip() -> void:
	if _authority():
		_accept_skip(_local_peer(), turn, question)
	else:
		_server_skip.rpc_id(1, turn, question)

@rpc("any_peer", "reliable")
func _server_skip(sequence: int, item: int) -> void:
	if _authority():
		_accept_skip(multiplayer.get_remote_sender_id(), sequence, item)

func _accept_skip(peer: int, sequence: int, item: int) -> void:
	if not paused and state.skip(peer, sequence, item):
		# A skip that spent the last seconds of the turn closes it.
		_turn_ends_after_verdict = state.seconds_left <= 0.0
		_broadcast("_client_skipped", [peer, _answer_of_current_question(), state.tokens])

@rpc("authority", "call_local", "reliable")
func _client_skipped(skipper_peer: int, answer: Dictionary, updated_tokens: Dictionary) -> void:
	resolving = true
	option_effects.clear()
	cassette.pause_playback(tr("MB_RESPONSE"))
	tape_drop.end_hold()
	audio.set_paused(true)
	tokens = updated_tokens.duplicate()
	_verdict = answer.duplicate()
	_verdict["skipped"] = true
	_verdict["skipper"] = skipper_peer
	_verdict_cooldown_timer = maxf(_mode().verdict_cooldown_seconds, MIN_VERDICT_SECONDS)
	SoundManager.play_chip_clack()
	_refresh_hud()
	_record_answer(answer, false)
	if _mode().is_hardcore:
		verdict_row.visible = true
		verdict_label.text = tr("MB_PB_VERDICT_SUB") % [answer["title"], answer["artist"]]
	else:
		_show_verdict_on_cards(-1, int(answer["correct"]))

func _request_power(effect_name: String) -> void:
	if effect_name == "skip":
		_request_skip()
		return
	if _authority():
		_accept_power(_local_peer(), effect_name, turn, question)
	else:
		_server_power.rpc_id(1, effect_name, turn, question)

@rpc("any_peer", "reliable")
func _server_power(effect_name: String, sequence: int, item: int) -> void:
	if _authority():
		_accept_power(multiplayer.get_remote_sender_id(), effect_name, sequence, item)

func _accept_power(peer: int, effect_name: String, sequence: int, item: int) -> void:
	if paused:
		return
	var result: Dictionary = state.fire_power(peer, effect_name, sequence, item)
	if result.is_empty():
		return
	var outcome: Dictionary = {"blocked": not (result["blocked"] as Array).is_empty(), "seconds_left": result["seconds_left"], "restart": result.get("restart", false)}
	_broadcast("_client_power", [effect_name, state.tokens, state.cooldowns, peer, outcome])
	# What the help told only its owner (the options to drop, the decade) goes to them alone.
	if not (result["secret"] as Dictionary).is_empty():
		if peer == _local_peer():
			_client_power_secret(effect_name, result["secret"], sequence)
		elif multiplayer.has_multiplayer_peer() and not bots.has(peer):
			_client_power_secret.rpc_id(peer, effect_name, result["secret"], sequence)

## A power was fired: charge the sender, start the effect everyone sees and hears (the stage
## is shared), or say the shot hit a shield.
@rpc("authority", "call_local", "reliable")
func _client_power(effect_name: String, updated_tokens: Dictionary, updated_cooldowns: Dictionary, sender_peer: int, outcome: Dictionary) -> void:
	tokens = updated_tokens.duplicate()
	cooldowns = updated_cooldowns.duplicate()
	seconds_left = float(outcome.get("seconds_left", seconds_left))
	var spec: PowerSpec = _mode().power_spec(effect_name)
	SoundManager.play_token_bling()
	power_bar.punch(effect_name)
	var flash: String = "MB_SEAT_POWER_BLOCKED" if outcome.get("blocked", false) else "MB_SEAT_POWER_USED"
	_power_flashes[sender_peer] = {"text": tr(flash) % PowerCatalog.title(effect_name), "until": Time.get_ticks_msec() + POWER_FLASH_MSEC}
	# The caster points at the table: the power is theirs.
	seats_row.react(sender_peer, AvatarCatalog.Pose.TURN)
	if not outcome.get("blocked", false):
		if spec.seconds > 0.0:
			effects[effect_name] = spec.seconds
			effects_strip.add_effect(effect_name, PowerCatalog.title(effect_name), _name(sender_peer), spec.seconds)
			audio.apply_effect(effect_name)
			option_effects.set_effect(effect_name, true)
		if outcome.get("restart", false):
			audio.restart()
		if effect_name == PowerCatalog.DOUBLE_DOWN:
			_doubled_peer = sender_peer
	_refresh_hud()

## The secret half of a help: only its owner receives it.
@rpc("authority", "reliable")
func _client_power_secret(effect_name: String, secret: Dictionary, sequence: int) -> void:
	if sequence != turn:
		return
	match effect_name:
		PowerCatalog.FIFTY_FIFTY:
			option_effects.drop(secret.get("dropped", []))
		PowerCatalog.DECADE_HINT:
			var hint: String = tr("MB_FX_DECADE_HINT_SHOWN") % int(secret.get("decade", 0))
			effects_strip.add_effect(effect_name, hint, _name(_local_peer()), maxf(seconds_left, 1.0))

@rpc("authority", "call_local", "reliable")
func _client_effect_expired(effect_name: String) -> void:
	_end_effect(effect_name)

## Stops one running effect on every layer it touches.
func _end_effect(effect_name: String) -> void:
	effects.erase(effect_name)
	effects_strip.remove_effect(effect_name)
	audio.clear_effect(effect_name)
	option_effects.set_effect(effect_name, false)

func _apply_adaptive_card_scale() -> void:
	## Cards are sized to the largest scale that still fits every option in the area
	## between the HUD above and the controls below. Each card is resized (not scaled) so it
	## renders crisp; the pad keeps them clear of the elements above and below. Scheduled so
	## it runs after the containers have laid the freshly-added cards out.
	_apply_card_scale_now.call_deferred()

func _apply_card_scale_now() -> void:
	if not is_inside_tree() or options_row == null or _mode() == null:
		return
	var count: int = options_row.get_child_count()
	if count <= 0:
		return
	var area: Control = options_row.get_parent() as Control
	if area == null or area.size.x <= 0.0 or area.size.y <= 0.0:
		return  # The container has no size yet; the `resized` hook will retry.

	var separation: float = float(options_row.get_theme_constant("separation"))
	var base_width: float = float(count) * _card_base_size().x + float(count - 1) * separation

	var available: Vector2 = card_fit.available(area.size)
	var target_scale: float = card_fit.fit(minf(available.x / base_width, available.y / _card_base_size().y))
	var scaled_size: Vector2 = (_card_base_size() * target_scale).round()
	options_row.scale = Vector2.ONE
	for child: Node in options_row.get_children():
		var card: CardUI = child as CardUI
		if card != null and card.custom_minimum_size != scaled_size:
			card.custom_minimum_size = scaled_size
			card.size = scaled_size

func _process(delta: float) -> void:
	if _mode() == null:
		return
	# Containers reset a child's scale on every layout pass (Container::fit_child_in_rect
	# calls set_scale(1, 1)), so the fitted card size must be re-applied each frame. This
	# also settles the first turn, whose layout runs after the cards are added.
	_apply_card_scale_now()
	_expire_power_flashes()
	_update_clock()
	_update_controls()
	if paused or match_over or turn == 0:
		return
	if _authority() and state == null:
		return
	if resolving:
		_verdict_cooldown_timer = maxf(0.0, _verdict_cooldown_timer - delta)
		if _authority() and _verdict_cooldown_timer <= 0.0:
			if _turn_ends_after_verdict:
				_turn_ends_after_verdict = false
				_next_turn()
			else:
				_new_question()
		return
	# The track has not started for the player on turn yet: everything holds; the host drops a
	# track that never starts.
	if _authority() and not state.audio_ready:
		state.tick(delta)
		if state.audio_timed_out():
			_new_question()
		return
	if audio_waiting:
		return
	# Until the tape drops, the turn clock, the effects and the bots all stand still.
	delta = tape_drop.consume(delta)
	if _authority():
		for effect_name: String in state.tick(delta):
			_broadcast("_client_effect_expired", [effect_name])
		seconds_left = state.seconds_left
		naming_seconds_left = state.naming_seconds_left
	else:
		if naming:
			naming_seconds_left = maxf(0.0, naming_seconds_left - delta)
		else:
			seconds_left = maxf(0.0, seconds_left - delta)
	for effect_name: String in cooldowns:
		if not naming:
			cooldowns[effect_name] = maxf(0.0, cooldowns[effect_name] - delta)
	if not _authority():
		return
	if naming:
		if naming_seconds_left <= 0.0:
			_accept_text(state.active_peer, state.draft_artist, state.draft_title, state.turn, state.question)
		else:
			_run_bots(delta)
		return
	if state.seconds_left <= 0.0:
		# The turn is over, but the question on screen is still revealed (like a skip, by
		# nobody) before the next player's turn; it counts as missed in the recap.
		_turn_ends_after_verdict = true
		state.phase = "VERDICT"
		_broadcast("_client_skipped", [0, _answer_of_current_question(), state.tokens])
		return
	_run_bots(delta)

func _run_bots(delta: float) -> void:
	for peer: int in bots:
		if naming and peer != active_peer:
			continue
		var bot: BotPlayer = bots[peer]
		bot_pending[peer] = float(bot_pending.get(peer, bot.profile.think_time_max)) - delta
		if bot_pending[peer] > 0.0:
			continue
		bot_pending[peer] = bot.get_think_time()
		if peer == active_peer:
			if _mode().is_hardcore and not naming:
				_begin_naming(peer, turn, question)
				return
			var index: int = bot.decide_musicquiz_guess(state.correct_index, state.options.size())
			if not effects.is_empty() and randf() < 0.5:
				_run_bot_help(peer)
				continue
			if _mode().is_hardcore:
				var card: Card = state.options[state.correct_index]
				_accept_text(peer, card.artist if index == state.correct_index else "zzz", card.title if index == state.correct_index else "zzz", turn, question)
			else:
				_accept_guess(peer, index, turn, question)
			# A question or phase transition resets scheduling; do not act on old timers.
			return
		else:
			if randf() < bot.profile.challenge_aggressiveness:
				_accept_power(peer, _mode().powers_of_kind(PowerSpec.Kind.DISTURB).pick_random(), turn, question)

## A disturbed bot buys itself a hand: *Bis* against the audio disturbances, a shield or the
## decade otherwise. A refused power (too poor, recharging) is simply skipped.
func _run_bot_help(peer: int) -> void:
	var audio_hit: bool = false
	for effect_name: String in effects:
		if _mode().power_spec(effect_name).audio:
			audio_hit = true
	var wish: Array[String] = [PowerCatalog.ENCORE, PowerCatalog.EARMUFFS] if audio_hit else [PowerCatalog.DECADE_HINT, PowerCatalog.FIFTY_FIFTY]
	for effect_name: String in wish:
		if state.can_fire(peer, effect_name, turn, question):
			_accept_power(peer, effect_name, turn, question)
			return

func _is_my_turn() -> bool:
	return _local_peer() == active_peer

## True while the local player's input is accepted: not paused, not between questions.
func _can_act() -> bool:
	return not paused and not match_over and not resolving and not audio_waiting and seconds_left > 0.0

## The cheapest disturbance of this variant: below it a player cannot disturb anyone.
func _cheapest_power_cost() -> int:
	var cheapest: int = 1000000
	for effect_name: String in _mode().powers_of_kind(PowerSpec.Kind.DISTURB):
		cheapest = mini(cheapest, _mode().power_cost(effect_name))
	return cheapest

## The option a card on the row stands for (its place changes under *Mescolata*).
func _option_index_of(card: Control) -> int:
	return int(card.get_meta(&"option_index", card.get_index()))

## Per-frame state of everything the local player can press or sees change with tokens:
## action buttons, the power bar and its cards, the wallet and the option cards.
func _update_controls() -> void:
	var can_act: bool = _can_act()
	var own_turn: bool = _is_my_turn()
	var my_tokens: int = tokens.get(_local_peer(), 0)
	cassette.play_pause_btn.disabled = naming or paused or match_over or resolving
	action_controls.visible = own_turn
	_align_action_controls()
	skip_button.visible = false
	skip_button.disabled = not can_act or naming or my_tokens < _mode().skip_cost
	guess_button.visible = _mode().is_hardcore and not naming
	guess_button.disabled = not can_act
	options_row.visible = not _mode().is_hardcore
	input_panel.visible = _mode().is_hardcore
	if _mode().is_hardcore:
		_update_console(can_act, own_turn)
	var cards_clickable: bool = can_act and own_turn and not _mode().is_hardcore
	for index: int in options_row.get_child_count():
		var card_ctrl: Control = options_row.get_child(index) as Control
		if card_ctrl == null:
			continue
		# The shuffle moves the cards around: the option a card stands for is in its meta.
		var clickable: bool = cards_clickable and not option_effects.is_dropped(_option_index_of(card_ctrl))
		card_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE
		card_ctrl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW
	power_bar.visible = turn > 0 and not match_over
	_sync_power_bar(own_turn)
	power_bar.set_caption(tr("MB_POWER_CAPTION_HELP") if own_turn else (tr("MB_POWER_CAPTION") % _name(active_peer).to_upper() if active_peer != 0 else ""))
	wallet.set_tokens(my_tokens, _mode().max_tokens)
	var my_cooldowns: Dictionary = {}
	var spent: Array[String] = []
	for effect_name: String in power_cards:
		my_cooldowns[effect_name] = float(cooldowns.get(PowerState.key_for(_mode(), _local_peer(), effect_name), 0.0))
		if effect_name == PowerCatalog.DOUBLE_DOWN and _doubled_peer == _local_peer():
			spent.append(effect_name)
	power_bar.refresh(my_tokens, my_cooldowns, can_act and not naming, spent)
	# The effects freeze with the match clock: a chip must not run out while the music is held.
	effects_strip.process_mode = Node.PROCESS_MODE_DISABLED if paused or naming or resolving or audio_waiting else Node.PROCESS_MODE_INHERIT

## Hardcore's mixing console: the answer fields for whoever plays, the studio monitor for
## everybody else.
func _update_console(can_act: bool, own_turn: bool) -> void:
	player_view.visible = own_turn
	spectator_view.visible = not own_turn
	if not own_turn:
		var active_name: String = _name(active_peer).to_upper()
		console_status_badge.text = tr("MB_STATUS_OPPONENT_BADGE")
		spectator_title.text = tr("MB_SPECTATOR_WRITING" if naming else "MB_SPECTATOR_LISTENING") % active_name
		spectator_subtitle.text = tr("MB_SPECTATOR_WRITING_SUB" if naming else "MB_SPECTATOR_LISTENING_SUB")
		return
	artist_input.editable = can_act and not resolving
	title_input.editable = can_act and not resolving
	submit_button.disabled = not can_act
	submit_button.text = tr("MB_SUBMIT_CONFIRM_BTN" if naming else "MB_ACTIVATE_BTN")
	submit_button.theme_type_variation = &"ActionGo" if naming else &"ActionPrimary"
	console_status_badge.text = tr("MB_STATUS_NAMING_BADGE" if naming else "MB_STATUS_LISTENING_BADGE")

## The big clock in the top bar, and the countdown inside the banner between questions.
func _update_clock() -> void:
	var mode: TurnClock.Mode = TurnClock.Mode.IDLE
	var caption: String = ""
	var seconds: float = seconds_left
	var max_duration: float = _mode().listening_timeout_seconds if _mode() != null else 30.0
	if turn > 0 and not match_over:
		mode = TurnClock.Mode.LISTENING
		caption = tr("MB_CLOCK_LISTEN")
		if naming:
			caption = tr("MB_RESPONSE")
			seconds = naming_seconds_left
			max_duration = float(MusicabandaMatch.NAMING_SECONDS)
		if audio_waiting and not resolving:
			mode = TurnClock.Mode.PAUSED
			caption = tr("MB_CLOCK_LOADING")
		if resolving:
			mode = TurnClock.Mode.PAUSED
			caption = tr("MB_CLOCK_NEXT")
			seconds = _verdict_cooldown_timer
			max_duration = maxf(_mode().verdict_cooldown_seconds, MIN_VERDICT_SECONDS)
		if paused:
			mode = TurnClock.Mode.PAUSED
			caption = tr("CLOCK_PAUSED")
	match_clock.show_state(mode, caption, seconds, max_duration)
	if resolving and not match_over:
		phase_banner.set_countdown(ceili(_verdict_cooldown_timer))

## Repaints every text and seat from the current state. Called on each event that changes
## what the players should read: a new question, naming, a verdict, a skip, a power.
func _refresh_hud() -> void:
	_update_header()
	_update_seats()
	_update_phase_banner()
	_update_controls()

func _update_header() -> void:
	mode_label.text = _mode().mode_name.to_upper()
	round_label.text = tr("MB_HUD_ROUND") % [maxi(round_number, 1), _mode().rounds_per_match]
	if active_peer != 0:
		power_caption.text = tr("MB_POWER_CAPTION") % _name(active_peer).to_upper()
	else:
		power_caption.text = ""

## One badge per player, in turn order. Every value is re-read from the match state; the
## seat ignores values it already shows.
func _update_seats() -> void:
	var models: Array[SeatModel] = []
	for peer: int in scores:
		var model: SeatModel = SeatModel.make(peer, _name(peer), peer == _local_peer())
		model.points = int(scores[peer])
		model.tokens = int(tokens.get(peer, 0))
		model.active = turn > 0 and not match_over and peer == active_peer
		model.set_status_pair(_seat_status(peer))
		models.append(model)
	seats_row.apply(models)

## [PlayerSeat.Status, text] for one player: what they are doing right now, in words.
func _seat_status(peer: int) -> Array:
	var is_me: bool = peer == _local_peer()
	if turn == 0:
		return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]
	if resolving:
		if peer != active_peer:
			return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]
		if _is_timeout_verdict():
			return [PlayerSeat.Status.LOST, tr("GS_TIMEOUT")]
		if _verdict.has("skipped"):
			return [PlayerSeat.Status.IDLE, tr("MB_SEAT_SKIPPED_ME" if is_me else "MB_SEAT_SKIPPED")]
		var points: int = int(_verdict["points"])
		if points > 1:
			return [PlayerSeat.Status.WON, tr("MB_SEAT_WON") % points]
		if points == 1:
			return [PlayerSeat.Status.WON, tr("MB_SEAT_WON_ONE")]
		return [PlayerSeat.Status.LOST, tr("MB_SEAT_LOST")]
	if peer == active_peer:
		if naming:
			return [PlayerSeat.Status.GUESSING, tr("MB_SEAT_WRITING_ME" if is_me else "MB_SEAT_WRITING")]
		# *Raddoppio* is a visible bet: everyone sees who is playing double or nothing.
		if _doubled_peer == peer:
			return [PlayerSeat.Status.FINAL, tr("MB_SEAT_DOUBLED")]
		if _power_flashes.has(peer):
			return [PlayerSeat.Status.BET_PLACED, _power_flashes[peer]["text"]]
		return [PlayerSeat.Status.LISTENING, tr("MB_SEAT_LISTENING_ME" if is_me else "MB_SEAT_LISTENING")]
	if _power_flashes.has(peer):
		return [PlayerSeat.Status.BET_PLACED, _power_flashes[peer]["text"]]
	if tokens.get(peer, 0) >= _cheapest_power_cost():
		return [PlayerSeat.Status.CAN_BET, tr("MB_SEAT_CAN_DISTURB_ME" if is_me else "MB_SEAT_CAN_DISTURB")]
	return [PlayerSeat.Status.NO_TOKENS, tr("SEAT_NO_TOKENS")]

## Puts a seat back to its normal chip once its power chip has been shown long enough.
func _expire_power_flashes() -> void:
	var expired: bool = false
	for peer: int in _power_flashes.keys():
		if Time.get_ticks_msec() >= int(_power_flashes[peer]["until"]):
			_power_flashes.erase(peer)
			expired = true
	if expired:
		_update_seats()

## The one place that tells everyone what is happening and what to do.
func _update_phase_banner() -> void:
	if turn == 0 or match_over:
		phase_banner.hide_banner()
		if phase_pill != null:
			phase_pill.hide_banner()
		return
	var active_name: String = _name(active_peer).to_upper()
	if resolving:
		phase_banner.modulate.a = 1.0
		_show_verdict_banner(active_name)
		return
	phase_banner.modulate.a = 0.0
	phase_banner.hide_countdown()
	if _is_my_turn():
		if naming:
			_set_phase_banners(tr("MB_PB_NAMING_ME"), tr("MB_RULES_HARDCORE"), PhaseBanner.Accent.GOLD)
			return
		var subtitle: String = tr("MB_PB_MY_TURN_HARDCORE_SUB") if _mode().is_hardcore else tr("MB_PB_MY_TURN_SUB")
		_set_phase_banners(tr("PB_MY_TURN"), subtitle, PhaseBanner.Accent.CYAN)
		return
	if naming:
		_set_phase_banners(tr("MB_PB_NAMING") % active_name, tr("PB_GUESSING_SUB"), PhaseBanner.Accent.PURPLE)
		return
	var can_disturb: bool = tokens.get(_local_peer(), 0) >= _cheapest_power_cost()
	_set_phase_banners(tr("PB_LISTENING") % active_name, tr("MB_PB_LISTENING_SUB" if can_disturb else "MB_PB_BROKE_SUB"), PhaseBanner.Accent.PURPLE)

## Verdict or skip: who scored what, and the song the question was about.
func _show_verdict_banner(active_name: String) -> void:
	var subtitle: String = tr("MB_PB_VERDICT_SUB") % [_verdict["title"], _verdict["artist"]]
	if _is_timeout_verdict():
		_set_phase_banners(tr("PB_TIMEOUT"), subtitle, PhaseBanner.Accent.KO)
		return
	if _verdict.has("skipped"):
		var skipper_name: String = _name(int(_verdict["skipper"])).to_upper()
		_set_phase_banners(tr("MB_PB_SKIPPED") % skipper_name, subtitle, PhaseBanner.Accent.GOLD)
		return
	var points: int = int(_verdict["points"])
	if points > 0:
		_set_phase_banners(tr("MB_PB_RIGHT") % [active_name, points], subtitle, PhaseBanner.Accent.OK)
		return
	_set_phase_banners(tr("MB_PB_WRONG") % active_name, subtitle, PhaseBanner.Accent.KO)

## The turn clock ran out: the host reveals the question as a skip by nobody (skipper 0).
func _is_timeout_verdict() -> bool:
	return _verdict.has("skipped") and int(_verdict.get("skipper", -1)) == 0

func _set_phase_banners(title: String, subtitle: String, accent: PhaseBanner.Accent) -> void:
	phase_banner.show_phase(title, subtitle, accent)
	if phase_pill != null:
		phase_pill.show_phase(title, subtitle, accent)

func _name(peer: int) -> String:
	return str(NetworkManager.players.get(peer, {}).get("name", "Giocatore %d" % peer))

func _effect_title(effect_name: String) -> String:
	return PowerCatalog.title(effect_name)

func _end_match() -> void:
	var ranking: Array = []
	# Only the players still at the table: a leaver's score stays in the data, not on the podium.
	for peer: int in state.peers:
		ranking.append({"name": _name(peer), "score": state.scores[peer]})
	ranking.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	var winners: PackedStringArray = []
	for entry: Dictionary in ranking:
		if entry["score"] == ranking[0]["score"]:
			winners.append(entry["name"])
	_broadcast("_client_podium", [ranking, ", ".join(winners)])

@rpc("authority", "call_local", "reliable")
func _client_podium(ranking: Array, winners: String) -> void:
	match_over = true
	audio.clear_effects()
	cassette.stop_playback(tr("PODIUM_TITLE"))
	_refresh_hud()
	podium = PODIUM_SCENE.instantiate() as GameOverPodium
	podium.rematch_requested.connect(_rematch)
	podium.waiting_room_requested.connect(lifecycle.return_to_waiting_room)
	podium.menu_requested.connect(_open_menu)
	OverlayManager.push_modal(podium)
	podium.setup(ranking, winners)
	podium.rematch_btn.disabled = not _authority()

func _rematch() -> void:
	if _authority():
		_broadcast("_client_rematch", [])
		state = null
		_try_start()

@rpc("authority", "call_local", "reliable")
func _client_rematch() -> void:
	if is_instance_valid(podium):
		OverlayManager.pop_modal(podium)
		podium = null
	paused = false

func _open_menu() -> void:
	SoundManager.play_chip_clack()
	lifecycle.open_pause_menu()

func _modal_opened(_modal: Node) -> void:
	if _authority() and audio != null:
		_broadcast("_client_pause", [true])

func _modal_closed(_modal: Node) -> void:
	if _authority() and audio != null and not OverlayManager.is_any_modal_open():
		_broadcast("_client_pause", [false])

@rpc("authority", "call_local", "reliable")
func _client_pause(value: bool) -> void:
	paused = value
	audio.set_paused(value or naming or resolving)
	if value:
		cassette.pause_playback("PARTITA IN PAUSA")
	elif not match_over and not naming and not resolving:
		cassette.resume_playback()
	_update_controls()

## The match was paused or resumed from the pause button (the protocol is `PauseSync`'s).
func _on_pause_changed(is_paused: bool, _by_name: String, _is_authority: bool) -> void:
	paused = is_paused
	if is_paused:
		audio.set_paused(true)
		cassette.pause_playback(tr("GAME_PAUSE_TITLE"))
	else:
		audio.set_paused(naming or resolving)
		if not match_over and not naming and not resolving:
			cassette.resume_playback()
		_update_controls()
func _player_left(peer: int) -> void:
	if not _authority() or state == null or match_over:
		return
	var old_index: int = state.peers.find(peer)
	state.peers.erase(peer)
	if old_index >= 0 and old_index <= state.seat_index:
		state.seat_index -= 1
	if state.peers.is_empty():
		_end_match()
	elif peer == active_peer:
		_next_turn()

func on_exit() -> void:
	match_over = true
	if pause_sync != null:
		pause_sync.reset()
	set_process(false)
	option_effects.clear()
	AudioDirector.stop_stream()
	if audio != null:
		audio.clear_effects()
	if is_instance_valid(podium):
		OverlayManager.pop_modal(podium)
		podium = null


## An answer card before the row fits it: `option_card_width` of `data/look/layout.tres`.
func _card_base_size() -> Vector2:
	return LayoutProfile.get_default().option_card_size()
