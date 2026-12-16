class_name MusicQuizScene
extends Control

## MusicQuiz presentation and transport. Only the authority owns MusicQuizMatch.
## The screen mirrors Classic: a top HUD with the turn clock, one seat per player,
## ONE phase banner that carries every message, the option cards on the stage and
## the cassette / chat bar. Looks come from theme roles; this script only picks them.
const CARD_SCENE: PackedScene = preload("res://scenes/ui/Card.tscn")
const PODIUM_SCENE: PackedScene = preload("res://scenes/overlays/GameOverPodium.tscn")

## Adaptive card sizing. Every card is scaled to the largest step that still fits the
## whole row, plus the controls under it, in the stage between the banner and the bar.
## The limits (min, max, step, padding) are exports of the `AdaptiveCardRow` node; the base card
## size is the layout profile's (`_card_base_size()`).

## Room kept under every card for its buttons or, on the reveal, the voter tags.
const UNDER_CARD_HEIGHT: float = 100.0
const UNDER_CARD_MIN_WIDTH: float = 150.0
const UNDER_CARD_GAP: float = 10.0
const ACTION_BUTTON_HEIGHT: float = 56.0
const PREVIEW_BUTTON_WIDTH: float = 56.0

## Card emphasis (sizes, opacities, the voter tags) is juice: `JuiceProfile.card`, "Quiz options".
const VOTE_NAME_MAX_CHARS: int = 10

## Seats draw one pip per point of the target up to Classic's own limit; beyond it the pips
## would no longer fit a compact seat, so the seat shows "N PUNTI" instead.
const MAX_SEAT_PIPS: int = 20

## With no verdict cooldown in the rules the reveal waits for the chooser (or this long).
const MANUAL_REVEAL_SECONDS: float = 60.0
## How long a seat chip shows the power its owner just fired.
const POWER_FLASH_MSEC: int = 1500
## Air the power bar leaves inside the dock, so its page arrows never touch the cassette.
const DOCK_SIDE_ROOM: float = 80.0

## The chat header sits in the corner of the bottom bar; opened, its 300 px panel needs
## more room than the bar has, so it moves up.
const CHAT_CLOSED_TOP: float = -48.0
const CHAT_OPEN_TOP: float = -300.0
const CHAT_HEIGHT: float = 48.0

## Everything one option needs on the stage: the card in its two scaling layers, the
## controls for each phase and the box for the voter tags.
class OptionColumn:
	extends RefCounted
	## Fixed-size placeholder in the row; its minimum size is the scaled card.
	var slot: Control
	## Carries the adaptive scale of the whole row.
	var scaler: Control
	## Carries the emphasis scale, so it never fights the card's own hover tween.
	var pop: Control
	var card: CardUI
	var preview_button: Button
	var choose_button: Button
	var guess_button: Button
	var tags: HFlowContainer

@onready var turn_label: Label = %TurnLabel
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
@onready var stage_area: Control = %StageArea
@onready var options_row: HBoxContainer = %OptionsRow
@onready var continue_button: Button = %ContinueButton
@onready var center_dock: HBoxContainer = %CenterDock
@onready var power_bar: PowerBar = %PowerBar
@onready var option_effects: OptionEffects = %OptionEffects
@onready var cassette: CassettePlayer = %CassettePlayer
@onready var chat_box: ChatBox = %ChatBox
@onready var menu_btn: Button = %MenuButton

var match_state: MusicQuizMatch = null
var deck: Deck = null
var draw_index: int = 0
var phase: String = "IDLE"
var turn: int = 0
var active_peer: int = 0
var scores: Dictionary = {}
var seconds_left: float = 0.0
var phase_duration: float = 0.0
## Index of the option the local guesser answered with, -1 until they do.
var chosen_local: int = -1
var bot_pending: Dictionary = {}
var bots: Dictionary = {}
var ready_peers: Dictionary = {}
var paused: bool = false
var match_over: bool = false
var podium: GameOverPodium = null
var preview_index: int = -1
var feedback: MusicabandaFeedback
var columns: Array[OptionColumn] = []
## peer -> PlayerSeat, built once and refreshed in place by the seats row so they can animate.
var seat_nodes: Dictionary:
	get:
		return seats_row.seats
## Peers that already answered this turn. Public by design: it never says what they chose.
var answered_peers: Dictionary = {}
## Payload of the last _client_results, valid while the phase is REVEAL.
var last_result: Dictionary = {}
var tokens: Dictionary = {}
## Cooldown key -> seconds left, as the host sent it (see `PowerState.key_for`).
var cooldowns: Dictionary = {}
## peer -> seconds a power added to (or took from) that guesser's clock this turn.
var time_bonus: Dictionary = {}
## The effects running on the local player: power id -> seconds left.
var effects: Dictionary = {}
## Guessers who armed *Raddoppio* this turn: everybody sees it on their seat.
var doubled_peers: Dictionary = {}
## peer -> {"text", "until"}: the seat chip that names the power its owner just fired.
var _power_flashes: Dictionary = {}
var audio: PowerAudio

@onready var _start_countdown: StartCountdown = %StartCountdown
var _card_scale: float = -1.0

func _authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()

func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1

func _mode() -> MusicQuizGameMode:
	return GameRules.active_mode as MusicQuizGameMode

func _ready() -> void:
	menu_btn.pressed.connect(_open_menu)
	pause_sync.pause_changed.connect(_on_pause_changed)
	tape_drop.dropped.connect(_update_buttons)
	lifecycle.player_left.connect(_player_left)
	match_clock.clock = turn_clock
	seats_row.seat_created.connect(_on_seat_created)
	continue_button.pressed.connect(_request_continue)
	# Same hover/press give as the classic match's buttons.
	for btn: Button in [menu_btn, continue_button]:
		ButtonJuice.attach(btn)
	OverlayManager.modal_opened.connect(_modal_opened)
	OverlayManager.modal_closed.connect(_modal_closed)
	# The match deadline belongs to the server, independently of local audio pause.
	cassette.time_expired.connect(func() -> void: pass)
	power_bar.activated.connect(_request_power)
	power_bar.hovered.connect(func(_id: String, cost: int) -> void: cassette.wallet.preview_spend(cost))
	power_bar.unhovered.connect(func(_id: String) -> void: cassette.wallet.clear_preview())
	if _mode() == null:
		return
	audio = PowerAudio.new()
	add_child(audio)
	feedback = MusicabandaFeedback.new()
	add_child(feedback)
	stage_area.resized.connect(_apply_card_scale_now)
	if chat_box.header_btn != null:
		chat_box.header_btn.pressed.connect(_sync_chat_position)
	_sync_chat_position()
	continue_button.visible = false
	# Seats and HUD exist from the start countdown on, before the first proposal arrives.
	for peer: int in NetworkManager.players:
		scores[peer] = 0
		tokens[peer] = _mode().starting_tokens
	_update_header()
	_update_seats()
	_start_countdown.countdown_finished.connect(_on_start_countdown_finished)
	if _authority():
		ready_peers[_local_peer()] = true
		_try_start.call_deferred()
	else:
		_server_ready.rpc_id(1)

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
	_start_match()

func _start_match() -> void:
	var roster: Array = NetworkManager.players.keys()
	if roster.size() < 2:
		MessageModal.show_message(tr("SP_NEED_OPPONENTS_TITLE"), tr("MSG_QUIZ_NEEDS_PLAYERS_BODY"), MessageModal.Kind.WARNING)
		SceneRouter.change_scene.call_deferred(SceneRouter.AppScene.LOBBY)
		return
	deck = GameSession.load_match_deck()
	if deck == null or deck.cards.size() < _mode().cards_per_turn:
		MessageModal.show_message(tr("SP_DECK_TOO_SMALL"), tr("MSG_QUIZ_DECK_SMALL_BODY"), MessageModal.Kind.WARNING)
		SceneRouter.change_scene.call_deferred(SceneRouter.AppScene.LOBBY)
		return
	deck.cards.shuffle()
	draw_index = 0
	match_state = MusicQuizMatch.new()
	match_state.setup(_mode(), roster)
	bots.clear()
	for peer: int in roster:
		var info: Dictionary = NetworkManager.players[peer]
		if info.get("is_bot", false):
			var bot: BotPlayer = BotPlayer.new()
			bot.setup(peer, info.get("name", "Bot"), info.get("difficulty", BotDifficultyProfile.DifficultyLevel.MEDIO))
			bots[peer] = bot
	# Show start countdown before first turn on all peers
	if multiplayer.has_multiplayer_peer():
		rpc("_play_start_countdown")
	else:
		_play_start_countdown()

@rpc("authority", "call_local")
func _play_start_countdown() -> void:
	if _start_countdown:
		_start_countdown.start_countdown()
	else:
		_start_turn()

func _on_start_countdown_finished() -> void:
	if _authority():
		_start_turn()

func _start_turn() -> void:
	if match_state.peers.size() < 2:
		_end_match()
		return
	# Discard all alternatives each turn; recycle the shuffled deck on exhaustion.
	if draw_index + _mode().cards_per_turn > deck.cards.size():
		deck.cards.shuffle()
		draw_index = 0
	var cards: Array[Card] = []
	for index: int in range(_mode().cards_per_turn):
		cards.append(deck.cards[draw_index])
		draw_index += 1
	match_state.start_turn(cards)
	bot_pending.clear()
	if bots.has(match_state.active_peer):
		bot_pending[match_state.active_peer] = (bots[match_state.active_peer] as BotPlayer).get_think_time()
	_broadcast("_client_propose", [match_state.public_options(), match_state.active_peer, match_state.turn, match_state.scores, match_state.tokens])

## Call locally too, with the same payload as every connected human peer.
func _broadcast(method: StringName, args: Array) -> void:
	if multiplayer.has_multiplayer_peer():
		var remote_args: Array = [method]
		remote_args.append_array(args)
		callv("rpc", remote_args)
	else:
		callv(method, args)

@rpc("authority", "call_local", "reliable")
func _client_propose(options: Array, peer: int, sequence: int, updated_scores: Dictionary, updated_tokens: Dictionary = {}) -> void:
	feedback.clear()
	match_over = false
	phase = MusicQuizMatch.PROPOSING
	GameSession.current_turn_phase = phase
	active_peer = peer
	turn = sequence
	chosen_local = -1
	preview_index = -1
	last_result = {}
	answered_peers.clear()
	scores = updated_scores.duplicate()
	if not updated_tokens.is_empty():
		tokens = updated_tokens.duplicate()
	cooldowns.clear()
	time_bonus.clear()
	doubled_peers.clear()
	_end_all_effects()
	phase_duration = _mode().guess_timeout_seconds
	seconds_left = phase_duration
	cassette.stop_playback("SCELTA DEL BRANO")
	# The choice has no track yet: only its clock waits for the handoff.
	tape_drop.hold_clock(TapeDrop.Kind.TURN, peer)
	_render_options(options)
	_update_buttons()
	if is_instance_valid(turn_stinger):
		var is_mine: bool = peer == _local_peer()
		if is_mine:
			var duel: bool = NetworkManager.players.size() <= 2
			var sub: String = tr("MQ_PB_CHOOSE_SUB_DUEL") % _mode().points_all_or_none if duel else tr("MQ_PB_CHOOSE_SUB") % _mode().points_storyteller_hit
			turn_stinger.play_stinger(tr("MQ_PB_CHOOSE"), sub, TurnStinger.Accent.CYAN, "token_bling", "♪")
		else:
			turn_stinger.play_stinger(tr("MQ_PB_OPP_CHOOSING") % _player_name(peer).to_upper(), tr("MQ_PB_OPP_CHOOSING_SUB"), TurnStinger.Accent.PURPLE, "chip_clack", "♪", TurnStinger.Tier.SPECTATOR, seats_row.seat_for(peer))
	_refresh_hud()

## Header, seats and the banner: everything that tells the phase in words.
func _refresh_hud() -> void:
	_update_header()
	_update_seats()
	_update_banner()

# --- Stage: option cards -------------------------------------------------------------

func _render_options(options: Array) -> void:
	columns.clear()
	_card_scale = -1.0
	for child: Node in options_row.get_children():
		options_row.remove_child(child)
		child.queue_free()
	for index: int in range(options.size()):
		columns.append(_build_column(options[index], index))
	_apply_card_scale_now.call_deferred()

## One option: card in its scaling layers, then the controls and the tag box under it.
func _build_column(option: Dictionary, index: int) -> OptionColumn:
	var column: OptionColumn = OptionColumn.new()
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", int(UNDER_CARD_GAP))
	options_row.add_child(box)

	column.slot = Control.new()
	column.slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(column.slot)
	column.scaler = Control.new()
	column.scaler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.scaler.size = _card_base_size()
	column.slot.add_child(column.scaler)
	column.pop = Control.new()
	column.pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.pop.size = _card_base_size()
	column.pop.pivot_offset = _card_base_size() * 0.5
	column.scaler.add_child(column.pop)

	column.card = CARD_SCENE.instantiate() as CardUI
	column.pop.add_child(column.card)
	column.card.size = _card_base_size()
	column.card.setup(Card.from_dict(option), true)
	column.card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	column.card.tooltip_text = ThemeManager.tip([tr("MQ_CARD_TOOLTIP") % [option["artist"], option["title"], option["year"]]])
	column.card.clicked.connect(func(_card: CardUI) -> void: _on_card_clicked(index))
	MusicabandaFeedback.enter(column.card, index)

	var under: VBoxContainer = VBoxContainer.new()
	under.custom_minimum_size = Vector2(UNDER_CARD_MIN_WIDTH, UNDER_CARD_HEIGHT)
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(under)
	var controls: HBoxContainer = HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	controls.add_theme_constant_override("separation", 8)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.add_child(controls)
	column.preview_button = _make_button(&"IconSecondary", Vector2(PREVIEW_BUTTON_WIDTH, ACTION_BUTTON_HEIGHT), false)
	column.preview_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.preview_button.tooltip_text = tr("MQ_PREVIEW_TIP")
	column.preview_button.pressed.connect(_request_preview.bind(index))
	controls.add_child(column.preview_button)
	column.choose_button = _make_button(&"ActionPrimary", Vector2(0, ACTION_BUTTON_HEIGHT), true)
	column.choose_button.text = tr("MQ_BTN_PICK")
	column.choose_button.pressed.connect(_request_choice.bind(index))
	controls.add_child(column.choose_button)
	column.guess_button = _make_button(&"ActionPrimary", Vector2(0, ACTION_BUTTON_HEIGHT), true)
	column.guess_button.text = tr("MQ_BTN_GUESS_THIS")
	column.guess_button.pressed.connect(_request_guess.bind(index))
	controls.add_child(column.guess_button)
	column.tags = HFlowContainer.new()
	column.tags.alignment = FlowContainer.ALIGNMENT_CENTER
	column.tags.add_theme_constant_override("h_separation", 6)
	column.tags.add_theme_constant_override("v_separation", 6)
	column.tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.add_child(column.tags)
	return column

func _make_button(role: StringName, minimum: Vector2, expand: bool) -> Button:
	var button: Button = Button.new()
	button.theme_type_variation = role
	button.custom_minimum_size = minimum
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if expand:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button

## Cards take the largest scale step that fits the row and the controls under it. Only
## the card is scaled, so buttons and tags keep their native size. Runs again whenever
## the stage is resized; the first turn runs it deferred, once the stage has a size.
func _apply_card_scale_now() -> void:
	if not is_inside_tree() or columns.is_empty():
		return
	if stage_area.size.x <= 0.0 or stage_area.size.y <= 0.0:
		return  # The stage has no size yet; its `resized` signal retries.
	var gaps: float = float(options_row.get_theme_constant("separation")) * (columns.size() - 1)
	var available: Vector2 = card_fit.available(stage_area.size)
	var fit_width: float = (available.x - gaps) / (columns.size() * _card_base_size().x)
	var fit_height: float = (available.y - UNDER_CARD_HEIGHT - UNDER_CARD_GAP) / _card_base_size().y
	var target_scale: float = card_fit.fit(minf(fit_width, fit_height))
	if is_equal_approx(target_scale, _card_scale):
		return
	_card_scale = target_scale
	var scaled_size: Vector2 = (_card_base_size() * target_scale).round()
	for column: OptionColumn in columns:
		column.slot.custom_minimum_size = scaled_size
		column.scaler.size = scaled_size
		column.scaler.scale = Vector2.ONE
		column.pop.size = scaled_size
		column.pop.pivot_offset = scaled_size * 0.5
		column.card.custom_minimum_size = scaled_size
		column.card.size = scaled_size

## Shows or hides every control by role and phase. The chooser previews and picks, a
## guesser answers once, everybody else only looks. Cards react to the mouse only when
## a click would do something.
func _update_buttons() -> void:
	var is_chooser: bool = active_peer == _local_peer()
	var can_choose: bool = phase == MusicQuizMatch.PROPOSING and is_chooser
	var can_guess: bool = phase == MusicQuizMatch.GUESSING and not is_chooser and (chosen_local >= 0 or _my_seconds_left() > 0.0)
	var has_answered: bool = chosen_local >= 0
	# During the tape's lead-in the track has not played yet: the answers wait for it.
	var holding: bool = tape_drop.is_holding()
	for index: int in range(columns.size()):
		var column: OptionColumn = columns[index]
		# An option *Cinquanta e Cinquanta* took away can no longer be answered.
		var dropped: bool = option_effects.is_dropped(index)
		column.preview_button.visible = can_choose
		column.choose_button.visible = can_choose
		column.guess_button.visible = can_guess
		column.preview_button.disabled = paused
		column.preview_button.icon = UiIcons.STOP if index == preview_index else UiIcons.PLAY
		column.choose_button.disabled = paused
		var is_answer: bool = has_answered and index == chosen_local
		# The answered card keeps a lit, enabled-looking tag; the others grey out.
		column.guess_button.disabled = paused or dropped or (has_answered and not is_answer) or (holding and not has_answered)
		column.guess_button.text = tr("MQ_BTN_YOUR_ANSWER") if is_answer else tr("MQ_BTN_GUESS_THIS")
		column.guess_button.theme_type_variation = &"ActionGo" if is_answer else &"ActionPrimary"
		column.guess_button.mouse_default_cursor_shape = Control.CURSOR_ARROW if has_answered else Control.CURSOR_POINTING_HAND
		var is_clickable: bool = can_choose or (can_guess and not has_answered and not dropped and not holding)
		column.card.mouse_filter = Control.MOUSE_FILTER_STOP if is_clickable else Control.MOUSE_FILTER_IGNORE
		column.card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_clickable else Control.CURSOR_ARROW
	continue_button.visible = phase == MusicQuizMatch.REVEAL and is_chooser and not match_over
	continue_button.disabled = paused

func _set_card_emphasis(column: OptionColumn, factor: float) -> void:
	Juice.tween_to(column.pop, ^"scale", Vector2.ONE * factor, JuiceProfile.get_default().card.option_emphasis)

func _set_card_alpha(column: OptionColumn, alpha: float) -> void:
	Juice.tween_to(column.slot, ^"modulate:a", alpha, JuiceProfile.get_default().card.option_dim)

## A card click is the same as its small button: it never commits a choice. The chooser
## previews, a guesser answers.
func _on_card_clicked(index: int) -> void:
	match phase:
		MusicQuizMatch.PROPOSING:
			_request_preview(index)
		MusicQuizMatch.GUESSING:
			_request_guess(index)

## Keyboard play (`AnswerKeys`): a number key is a click on that card (the chooser previews it,
## a guesser answers with it); Enter picks the card the chooser is previewing, or continues
## from the reveal.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = AnswerKeys.key_for(self, event, chat_box)
	if key == null or paused or match_over:
		return
	var number: int = AnswerKeys.digit(key)
	if number > 0 and number <= columns.size() and phase in [MusicQuizMatch.PROPOSING, MusicQuizMatch.GUESSING]:
		get_viewport().set_input_as_handled()
		_on_card_clicked(number - 1)
	elif AnswerKeys.is_confirm(key):
		if phase == MusicQuizMatch.PROPOSING and preview_index >= 0:
			get_viewport().set_input_as_handled()
			_request_choice(preview_index)
		elif continue_button.visible and not continue_button.disabled:
			get_viewport().set_input_as_handled()
			_request_continue()

# --- Chooser: preview and choice -------------------------------------------------------

## Preview URLs go only to the chooser, never to the guessing opponents.
func _request_preview(index: int) -> void:
	if paused or phase != MusicQuizMatch.PROPOSING or _local_peer() != active_peer or OverlayManager.is_any_modal_open():
		return
	if index < 0 or index >= columns.size():
		return
	if preview_index == index:
		preview_index = -1
		cassette.stop_playback(tr("MQ_PREVIEW_STOPPED"))
		_update_buttons()
		MusicabandaFeedback.punch(columns[index].preview_button)
		SoundManager.play_chip_clack()
		return
	if _authority():
		_send_preview(_local_peer(), index, turn)
	else:
		_server_preview.rpc_id(1, index, turn)

@rpc("any_peer", "reliable")
func _server_preview(index: int, sequence: int) -> void:
	if _authority():
		_send_preview(multiplayer.get_remote_sender_id(), index, sequence)

func _send_preview(peer: int, index: int, sequence: int) -> void:
	if paused or match_over or match_state == null or match_state.phase != MusicQuizMatch.PROPOSING:
		return
	if peer != match_state.active_peer or sequence != match_state.turn or index < 0 or index >= match_state.options.size():
		return
	var url: String = match_state.options[index].url
	if peer == _local_peer():
		_client_preview(url, index, sequence)
	elif multiplayer.has_multiplayer_peer() and not bots.has(peer):
		_client_preview.rpc_id(peer, url, index, sequence)

@rpc("authority", "reliable")
func _client_preview(url: String, index: int, sequence: int) -> void:
	if paused or sequence != turn or phase != MusicQuizMatch.PROPOSING or _local_peer() != active_peer:
		return
	if index < 0 or index >= columns.size():
		return
	preview_index = index
	cassette.start_playback(seconds_left, url)
	_update_buttons()
	MusicabandaFeedback.punch(columns[index].preview_button)
	SoundManager.play_chip_clack()

## The explicit SCEGLI button: the only way for the chooser to commit.
func _request_choice(index: int) -> void:
	if paused or phase != MusicQuizMatch.PROPOSING or _local_peer() != active_peer or OverlayManager.is_any_modal_open():
		return
	if index < 0 or index >= columns.size():
		return
	MusicabandaFeedback.punch(columns[index].card)
	SoundManager.play_chip_clack()
	if _authority():
		_accept_choice(_local_peer(), index, turn)
	else:
		_server_choose.rpc_id(1, index, turn)

@rpc("any_peer", "reliable")
func _server_choose(index: int, sequence: int) -> void:
	if _authority():
		_accept_choice(multiplayer.get_remote_sender_id(), index, sequence)

func _accept_choice(peer: int, index: int, sequence: int) -> void:
	if paused or match_over or not match_state.choose(peer, index, sequence):
		return
	bot_pending.clear()
	# Guesser bots answer after their think time; a chooser bot uses it to disturb them.
	for bot_peer: int in bots:
		if match_state.peers.has(bot_peer):
			var bot: BotPlayer = bots[bot_peer]
			bot_pending[bot_peer] = bot.get_think_time()
	_broadcast("_client_guessing", [match_state.options[index].url, sequence])

@rpc("authority", "call_local", "reliable")
func _client_guessing(stream_url: String, sequence: int) -> void:
	if sequence != turn:
		return
	phase = MusicQuizMatch.GUESSING
	preview_index = -1
	GameSession.current_turn_phase = phase
	chosen_local = -1
	answered_peers.clear()
	seconds_left = _mode().guess_timeout_seconds
	phase_duration = seconds_left
	# A separate deadline keeps local play/pause from extending the response window. It starts
	# with the chosen track, once everybody has it loaded.
	tape_drop.load_tape(_mode().guess_timeout_seconds, stream_url, TapeDrop.Kind.PHASE)
	# The powers work on the option cards from here on.
	var items: Array[Control] = []
	var cards: Array[CardUI] = []
	for column: OptionColumn in columns:
		items.append(column.slot.get_parent() as Control)
		cards.append(column.card)
	option_effects.bind(options_row, items, cards)
	_update_buttons()
	_refresh_hud()
	if is_instance_valid(turn_stinger):
		# The guessers get the full call; the chooser only watches them start.
		var tier: TurnStinger.Tier = TurnStinger.Tier.SPECTATOR if _local_peer() == active_peer else TurnStinger.Tier.ACTOR
		turn_stinger.play_stinger(tr("MQ_PB_GUESS") % _player_name(active_peer).to_upper(), tr("MQ_PB_GUESS_SUB"), TurnStinger.Accent.GOLD, "star_sparkle", "♫", tier)

# --- Guessers: answer ------------------------------------------------------------------

## A guesser answers once, with the "È QUESTA!" button or by clicking the card.
func _request_guess(index: int) -> void:
	# Not during the lead-in: an answer before the track plays would lock a blind guess.
	if paused or phase != MusicQuizMatch.GUESSING or chosen_local >= 0 or _local_peer() == active_peer or tape_drop.is_holding():
		return
	if OverlayManager.is_any_modal_open() or index < 0 or index >= columns.size() or option_effects.is_dropped(index):
		return
	if _authority():
		_accept_guess(_local_peer(), index, turn)
	else:
		_server_guess.rpc_id(1, index, turn)

@rpc("any_peer", "reliable")
func _server_guess(index: int, sequence: int) -> void:
	if _authority():
		_accept_guess(multiplayer.get_remote_sender_id(), index, sequence)

func _accept_guess(peer: int, index: int, sequence: int) -> void:
	if paused or match_over or tape_drop.is_holding() or not match_state.submit_guess(peer, index, sequence, seconds_left):
		return
	if peer == _local_peer():
		_client_guess_accepted(index, sequence)
	elif multiplayer.has_multiplayer_peer() and not bots.has(peer):
		_client_guess_accepted.rpc_id(peer, index, sequence)
	# Everybody learns WHO answered, never what: the choice stays secret until the reveal.
	_broadcast("_client_answered", [peer, sequence])
	if match_state.all_answered(seconds_left):
		_resolve_turn()
	else:
		# The chooser does not guess: it counts as done.
		var done: Dictionary = match_state.guesses.duplicate()
		done[match_state.active_peer] = true
		BotPlayer.hurry_when_humans_done(bot_pending, match_state.peers, done, bots)

@rpc("authority", "reliable")
func _client_guess_accepted(index: int, sequence: int) -> void:
	if sequence != turn or phase != MusicQuizMatch.GUESSING or index < 0 or index >= columns.size():
		return
	chosen_local = index
	_update_buttons()
	_set_card_emphasis(columns[index], JuiceProfile.get_default().card.option_answered_scale)
	MusicabandaFeedback.punch(columns[index].guess_button)
	SoundManager.play_chip_clack()
	_update_banner()

@rpc("authority", "call_local", "reliable")
func _client_answered(peer: int, sequence: int) -> void:
	if sequence != turn or phase != MusicQuizMatch.GUESSING:
		return
	answered_peers[peer] = true
	_update_seats()
	_update_banner()

# --- Powers ------------------------------------------------------------------------------
# Fired while the others guess. A disturbance lands on every guesser still answering but
# the firer; a help on the firer, who must be answering. The host decides; every client is
# told, and each renders only what lands on itself.

func _request_power(effect_name: String) -> void:
	if paused or phase != MusicQuizMatch.GUESSING or OverlayManager.is_any_modal_open():
		return
	if _authority():
		_accept_power(_local_peer(), effect_name, turn)
	else:
		_server_power.rpc_id(1, effect_name, turn)

@rpc("any_peer", "reliable")
func _server_power(effect_name: String, sequence: int) -> void:
	if _authority():
		_accept_power(multiplayer.get_remote_sender_id(), effect_name, sequence)

func _accept_power(peer: int, effect_name: String, sequence: int) -> void:
	if paused or match_over or match_state == null:
		return
	var result: Dictionary = match_state.fire_power(peer, effect_name, sequence, seconds_left)
	if result.is_empty():
		return
	var outcome: Dictionary = {"targets": result["targets"], "blocked": result["blocked"], "time_bonus": result["time_bonus"], "restart": result.get("restart", false)}
	_broadcast("_client_power", [effect_name, match_state.tokens, match_state.powers.cooldowns, peer, outcome])
	# What the help told only its owner (the options to drop, the decade) goes to them alone.
	if not (result["secret"] as Dictionary).is_empty():
		if peer == _local_peer():
			_client_power_secret(effect_name, result["secret"], sequence)
		elif multiplayer.has_multiplayer_peer() and not bots.has(peer):
			_client_power_secret.rpc_id(peer, effect_name, result["secret"], sequence)

@rpc("authority", "call_local", "reliable")
func _client_power(effect_name: String, updated_tokens: Dictionary, updated_cooldowns: Dictionary, sender_peer: int, outcome: Dictionary) -> void:
	tokens = updated_tokens.duplicate()
	cooldowns = updated_cooldowns.duplicate()
	time_bonus = (outcome.get("time_bonus", {}) as Dictionary).duplicate()
	var hit: Array = outcome.get("targets", [])
	var shielded: Array = outcome.get("blocked", [])
	# Every target behind earmuffs: the sender's chip says the shot was blocked.
	var all_blocked: bool = hit.is_empty() and not shielded.is_empty()
	_power_flashes[sender_peer] = {"text": tr("MB_SEAT_POWER_BLOCKED" if all_blocked else "MB_SEAT_POWER_USED") % PowerCatalog.title(effect_name), "until": Time.get_ticks_msec() + POWER_FLASH_MSEC}
	SoundManager.play_token_bling()
	power_bar.punch(effect_name)
	if effect_name == PowerCatalog.DOUBLE_DOWN:
		doubled_peers[sender_peer] = true
	if hit.has(_local_peer()):
		var spec: PowerSpec = _mode().power_spec(effect_name)
		if spec.seconds > 0.0:
			effects[effect_name] = spec.seconds
			audio.apply_effect(effect_name)
			option_effects.set_effect(effect_name, true)
		if outcome.get("restart", false):
			audio.restart()
	_update_buttons()
	_refresh_hud()

## The secret half of a help: only its owner receives it.
@rpc("authority", "reliable")
func _client_power_secret(effect_name: String, secret: Dictionary, sequence: int) -> void:
	if sequence != turn or phase != MusicQuizMatch.GUESSING:
		return
	match effect_name:
		PowerCatalog.FIFTY_FIFTY:
			option_effects.drop(secret.get("dropped", []))
			_update_buttons()
		PowerCatalog.DECADE_HINT:
			_set_phase_banners(tr("MB_FX_DECADE_HINT_SHOWN") % int(secret.get("decade", 0)), _guess_subtitle(), PhaseBanner.Accent.GOLD)

@rpc("authority", "call_local", "reliable")
func _client_effect_expired(effect_name: String, target: int) -> void:
	if target == _local_peer():
		_end_effect(effect_name)

func _end_effect(effect_name: String) -> void:
	effects.erase(effect_name)
	audio.clear_effect(effect_name)
	option_effects.set_effect(effect_name, false)

func _end_all_effects() -> void:
	effects.clear()
	if audio != null:
		audio.clear_effects()
	option_effects.clear()

## The bar and the wallet, every frame. The chooser gets the disturbances; a guesser still
## answering gets the helps first, then the disturbances; anyone else sees no bar.
func _update_powers() -> void:
	if _mode() == null:
		return
	var me: int = _local_peer()
	var my_tokens: int = int(tokens.get(me, 0))
	cassette.wallet.set_tokens(my_tokens, _mode().max_tokens)
	var answering: bool = phase == MusicQuizMatch.GUESSING and me != active_peer and chosen_local < 0 and _my_seconds_left() > 0.0
	var ids: Array[String] = []
	if phase == MusicQuizMatch.GUESSING and not match_over:
		if answering:
			ids.append_array(_mode().powers_of_kind(PowerSpec.Kind.HELP))
		ids.append_array(_mode().powers_of_kind(PowerSpec.Kind.DISTURB))
	power_bar.visible = not ids.is_empty()
	if ids.is_empty():
		return
	var actions: float = continue_button.get_combined_minimum_size().x if continue_button.visible else 0.0
	power_bar.row_width = (center_dock.size.x if center_dock.size.x > 0.0 else 1280.0) - actions - DOCK_SIDE_ROOM
	# A disturbance costs more the more guessers it would hit: the bar shows today's price.
	var targets: int = _disturbance_targets()
	var entries: Array[Dictionary] = []
	for id: String in ids:
		var spec: PowerSpec = _mode().power_spec(id)
		entries.append({"id": id, "title": PowerCatalog.title(id), "description": PowerCatalog.description(id, spec), "cost": _mode().power_price(id, targets), "cooldown": spec.cooldown})
	power_bar.show_powers(entries)
	power_bar.set_caption(tr("MQ_POWER_CAPTION"))
	var my_cooldowns: Dictionary = {}
	var locked: Array[String] = []
	for id: String in ids:
		my_cooldowns[id] = float(cooldowns.get(PowerState.key_for(_mode(), me, id), 0.0))
		# A help needs you to be answering; a used-up double down stays down.
		if (_mode().power_spec(id).is_help() and not answering) or (id == PowerCatalog.DOUBLE_DOWN and doubled_peers.has(me)):
			locked.append(id)
	power_bar.refresh(my_tokens, my_cooldowns, not paused and not match_over, locked)

## How many guessers a disturbance fired by the local player would hit now: the others still
## answering on their own clock (the client's mirror of `MusicQuizMatch.power_targets`; the
## host charges by its own count).
func _disturbance_targets() -> int:
	var me: int = _local_peer()
	var count: int = 0
	for peer: int in _roster():
		if peer == me or peer == active_peer or answered_peers.has(peer):
			continue
		if seconds_left + float(time_bonus.get(peer, 0.0)) > 0.0:
			count += 1
	return count

func _expire_power_flashes() -> void:
	var expired: bool = false
	for peer: int in _power_flashes.keys():
		if Time.get_ticks_msec() >= int(_power_flashes[peer]["until"]):
			_power_flashes.erase(peer)
			expired = true
	if expired:
		_update_seats()

# --- Reveal ------------------------------------------------------------------------------

func _resolve_turn() -> void:
	var result: Dictionary = match_state.resolve()
	if result.is_empty():
		return
	bot_pending.clear()
	_broadcast("_client_results", [result])

@rpc("authority", "call_local", "reliable")
func _client_results(result: Dictionary) -> void:
	phase = MusicQuizMatch.REVEAL
	preview_index = -1
	GameSession.current_turn_phase = phase
	scores = result["scores"].duplicate()
	tokens = (result.get("tokens", tokens) as Dictionary).duplicate()
	last_result = result
	var cooldown: float = _mode().verdict_cooldown_seconds
	seconds_left = cooldown if cooldown > 0.0 else MANUAL_REVEAL_SECONDS
	phase_duration = seconds_left
	cassette.stop_playback("RISULTATI")
	# The reveal reads the cards by option index: every power effect ends first.
	_end_all_effects()
	_update_buttons()
	_refresh_hud()
	_show_reveal(result)
	%MatchRecap.record_answers(Card.from_dict(result["chosen_card"]), (result["guesses"] as Dictionary).keys(), result["correct_guessers"])

## Dims the wrong cards, lifts the right one, tags who voted for what and pops the points.
func _show_reveal(result: Dictionary) -> void:
	var correct_index: int = int(result["chosen_card_index"])
	var local_peer: int = _local_peer()
	var local_answer: int = int(result["guesses"].get(local_peer, -1))
	var was_chooser: bool = local_peer == active_peer
	var local_correct: bool = was_chooser or result["correct_guessers"].has(local_peer)
	var fx: CardJuice = JuiceProfile.get_default().card
	for index: int in range(columns.size()):
		var column: OptionColumn = columns[index]
		var is_correct: bool = index == correct_index
		var is_local_wrong_pick: bool = index == local_answer and not is_correct
		_set_card_alpha(column, 1.0 if is_correct else (fx.option_wrong_pick_alpha if is_local_wrong_pick else fx.option_dimmed_alpha))
		_set_card_emphasis(column, fx.option_chosen_scale if is_correct else 1.0)
		if is_correct:
			column.card.show_verdict(true)
		elif is_local_wrong_pick:
			column.card.show_verdict(false)
	_show_vote_tags(result)
	var selected_index: int = correct_index if was_chooser or local_answer < 0 else local_answer
	var target: Control = columns[selected_index].card if selected_index >= 0 and selected_index < columns.size() else phase_banner
	var targets: Array[Control] = [target]
	var verdicts: Array[bool] = [local_correct]
	feedback.show_points(int(result["points_awarded"].get(local_peer, 0)), targets, verdicts)

## Under every card, a tag per player who answered it: green with a tick under the right
## card, pink with a cross under the wrong ones. Players who did not answer get no tag.
func _show_vote_tags(result: Dictionary) -> void:
	var correct_index: int = int(result["chosen_card_index"])
	var guesses: Dictionary = result["guesses"]
	var fx: CardJuice = JuiceProfile.get_default().card
	var order: int = 0
	for peer: int in _roster():
		if not guesses.has(peer):
			continue
		var voted: int = int(guesses[peer])
		if voted < 0 or voted >= columns.size():
			continue
		var tag: PanelContainer = _make_vote_tag(_player_name(peer), voted == correct_index)
		columns[voted].tags.add_child(tag)
		tag.modulate.a = 0.0
		fx.option_vote_tag_fade.tween_property(tag.create_tween(), tag, ^"modulate:a", 1.0) \
			.set_delay(fx.option_vote_tag_fade.delay + order * fx.option_vote_tag_stagger)
		order += 1

func _make_vote_tag(player_name: String, is_right: bool) -> PanelContainer:
	var tag: PanelContainer = PanelContainer.new()
	tag.theme_type_variation = &"SeatStatusGood" if is_right else &"SeatStatusBad"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label: Label = Label.new()
	label.theme_type_variation = &"SeatStatusText"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = "%s %s" % [_short_name(player_name), "✓" if is_right else "✗"]
	tag.add_child(label)
	return tag

func _short_name(player_name: String) -> String:
	var shown: String = player_name.to_upper()
	if shown.length() > VOTE_NAME_MAX_CHARS:
		shown = shown.substr(0, VOTE_NAME_MAX_CHARS - 1) + "…"
	return shown

# --- Clock, turn loop and bots -------------------------------------------------------------

func _process(delta: float) -> void:
	_update_clock()
	_expire_power_flashes()
	_update_powers()
	if paused or match_over or phase == "IDLE":
		return
	# Until the tape drops, the clock, the effects and the bots all stand still.
	if phase != MusicQuizMatch.REVEAL:
		delta = tape_drop.consume(delta)
	# While guessing the shared clock may run below zero: a guesser who got seconds back
	# (*Bis*) is still answering on their own clock.
	seconds_left = seconds_left - delta if phase == MusicQuizMatch.GUESSING else maxf(0.0, seconds_left - delta)
	for effect_name: String in effects.keys():
		effects[effect_name] = float(effects[effect_name]) - delta
	if not _authority() or match_state == null:
		return
	if phase == MusicQuizMatch.GUESSING:
		for expired: Dictionary in match_state.tick(delta):
			_broadcast("_client_effect_expired", [expired["power"], expired["target"]])
	for peer: int in bot_pending.keys():
		bot_pending[peer] -= delta
		if bot_pending[peer] > 0.0:
			continue
		bot_pending.erase(peer)
		var bot: BotPlayer = bots[peer]
		if phase == MusicQuizMatch.PROPOSING:
			_accept_choice(peer, bot.decide_musicquiz_proposal(match_state.options.size()), turn)
			break
		elif phase == MusicQuizMatch.GUESSING:
			if peer == active_peer:
				_run_bot_disturbance(peer, bot)
			else:
				_run_bot_help(peer, bot)
				_accept_guess(peer, bot.decide_musicquiz_guess(match_state.chosen_index, match_state.options.size()), turn)
	match phase:
		MusicQuizMatch.PROPOSING:
			if seconds_left <= 0.0:
				_accept_choice(active_peer, randi_range(0, match_state.options.size() - 1), turn)
		MusicQuizMatch.GUESSING:
			if match_state.all_answered(seconds_left):
				_resolve_turn()
		MusicQuizMatch.REVEAL:
			if seconds_left <= 0.0:
				_continue_turn()

## A chooser bot disturbs the guessers, as often as its difficulty dares, then waits again.
func _run_bot_disturbance(peer: int, bot: BotPlayer) -> void:
	if randf() < bot.profile.challenge_aggressiveness:
		_accept_power(peer, _mode().powers_of_kind(PowerSpec.Kind.DISTURB).pick_random(), turn)
	bot_pending[peer] = bot.get_think_time()

## A guesser bot that is unsure buys *Cinquanta e Cinquanta* or the decade before answering.
func _run_bot_help(peer: int, bot: BotPlayer) -> void:
	if randf() >= bot.profile.challenge_aggressiveness:
		return
	for effect_name: String in [PowerCatalog.FIFTY_FIFTY, PowerCatalog.DECADE_HINT]:
		if match_state.can_fire(peer, effect_name, turn, seconds_left):
			_accept_power(peer, effect_name, turn)
			return

## The big clock in the top bar, and the countdown inside the banner until the next turn.
func _update_clock() -> void:
	if turn_clock == null:
		return
	var mode: TurnClock.Mode = TurnClock.Mode.LISTENING
	var caption: String = ""
	var max_duration: float = phase_duration if phase_duration > 0.0 else (_mode().guess_timeout_seconds if _mode() != null else 30.0)
	if phase == "IDLE" or match_over:
		mode = TurnClock.Mode.IDLE
	elif paused:
		mode = TurnClock.Mode.PAUSED
		caption = tr("CLOCK_PAUSED")
	elif phase == MusicQuizMatch.PROPOSING:
		caption = tr("MQ_CLOCK_CHOOSE")
	elif phase == MusicQuizMatch.GUESSING:
		caption = tr("MQ_CLOCK_ANSWER")
	else:
		mode = TurnClock.Mode.PAUSED
		caption = tr("MQ_CLOCK_NEXT")
	match_clock.show_state(mode, caption, maxf(_my_seconds_left(), 0.0), max_duration)
	if phase == MusicQuizMatch.REVEAL and not paused and not match_over and _mode().verdict_cooldown_seconds > 0.0:
		phase_banner.set_countdown(int(ceil(seconds_left)))

## The seconds the local player sees: a guesser's own clock (moved by powers), else the shared one.
func _my_seconds_left() -> float:
	if phase == MusicQuizMatch.GUESSING and _local_peer() != active_peer:
		return seconds_left + float(time_bonus.get(_local_peer(), 0.0))
	return seconds_left

## The chooser can skip the rest of the reveal; the server only accepts it from them.
func _request_continue() -> void:
	if _authority():
		_continue_turn()
	else:
		_server_continue.rpc_id(1, turn)

@rpc("any_peer", "reliable")
func _server_continue(sequence: int) -> void:
	if _authority() and sequence == turn and multiplayer.get_remote_sender_id() == active_peer:
		_continue_turn()

func _continue_turn() -> void:
	if paused or match_over or phase != MusicQuizMatch.REVEAL:
		return
	if not match_state.winners.is_empty():
		_end_match()
	else:
		_start_turn()

func _end_match() -> void:
	var ranking: Array = []
	# Only the players still at the table: a leaver's score stays in the data, not on the podium.
	for peer: int in match_state.peers:
		ranking.append({"id": peer, "name": _player_name(peer), "score": match_state.scores[peer]})
	ranking.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
	var winner_names: PackedStringArray = []
	var best: int = int(ranking[0]["score"]) if not ranking.is_empty() else 0
	for entry: Dictionary in ranking:
		if entry["score"] == best:
			winner_names.append(entry["name"])
	_broadcast("_client_podium", [ranking, ", ".join(winner_names)])

@rpc("authority", "call_local", "reliable")
func _client_podium(ranking: Array, winners: String) -> void:
	match_over = true
	cassette.stop_playback(tr("PODIUM_TITLE"))
	_update_buttons()
	_update_seats()
	_update_banner()
	podium = PODIUM_SCENE.instantiate() as GameOverPodium
	podium.rematch_requested.connect(_request_rematch)
	podium.waiting_room_requested.connect(lifecycle.return_to_waiting_room)
	podium.menu_requested.connect(_open_menu)
	OverlayManager.push_modal(podium)
	podium.setup(ranking, winners, _mode().timeline_length)
	podium.rematch_btn.disabled = not _authority()

func _request_rematch() -> void:
	if _authority():
		_broadcast("_client_rematch", [])
		match_state = null
		_start_match()

@rpc("authority", "call_local", "reliable")
func _client_rematch() -> void:
	if is_instance_valid(podium):
		OverlayManager.pop_modal(podium)
		podium = null
	paused = false

# --- HUD: header, seats, banner -------------------------------------------------------------

func _update_header() -> void:
	turn_label.text = tr("MQ_HUD_TURN") % [maxi(turn, 1), _mode().timeline_length]

## Players still in the match, in turn order.
func _roster() -> Array[int]:
	var roster: Array[int] = []
	for peer: int in scores:
		if NetworkManager.players.has(peer):
			roster.append(peer)
	return roster

## One badge per player, the local one included. Every value is re-read from the state;
## the seat ignores values it already shows, so calling this often never replays a pop.
func _update_seats() -> void:
	if seats_row == null:
		return
	var turn_is_live: bool = phase != "IDLE" and not match_over
	var models: Array[SeatModel] = []
	for peer: int in _roster():
		var model: SeatModel = SeatModel.make(peer, _player_name(peer), peer == _local_peer())
		var score: int = int(scores.get(peer, 0))
		if _mode().timeline_length > MAX_SEAT_PIPS:
			model.points = score
		else:
			model.cards = score
			model.cards_target = _mode().timeline_length
		model.active = turn_is_live and peer == active_peer
		model.tokens = int(tokens.get(peer, 0))
		model.set_status_pair(_seat_status(peer))
		models.append(model)
	seats_row.apply(models)

## MusicQuiz seats are not buttons: there is no timeline to peek at.
func _on_seat_created(seat: PlayerSeat, _model: SeatModel) -> void:
	seat.panel.mouse_default_cursor_shape = Control.CURSOR_ARROW

## [PlayerSeat.Status, text] for one player: what they are doing right now, in words.
func _seat_status(peer: int) -> Array:
	var is_me: bool = peer == _local_peer()
	match phase:
		MusicQuizMatch.PROPOSING:
			if peer == active_peer:
				return [PlayerSeat.Status.GUESSING, tr("MQ_SEAT_CHOOSING_ME") if is_me else tr("MQ_SEAT_CHOOSING")]
		MusicQuizMatch.GUESSING:
			if _power_flashes.has(peer):
				return [PlayerSeat.Status.BET_PLACED, _power_flashes[peer]["text"]]
			if peer == active_peer:
				return [PlayerSeat.Status.LISTENING, tr("MQ_SEAT_CHOSE")]
			# *Raddoppio* is a visible bet: everyone sees who is playing double or nothing.
			if doubled_peers.has(peer) and not answered_peers.has(peer):
				return [PlayerSeat.Status.FINAL, tr("MB_SEAT_DOUBLED")]
			if answered_peers.has(peer) or (is_me and chosen_local >= 0):
				return [PlayerSeat.Status.BET_PLACED, tr("MQ_SEAT_ANSWERED")]
			return [PlayerSeat.Status.GUESSING, tr("MQ_SEAT_ANSWERING_ME") if is_me else tr("MQ_SEAT_THINKING")]
		MusicQuizMatch.REVEAL:
			if not last_result.is_empty():
				return _reveal_seat_status(peer)
	return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]

func _reveal_seat_status(peer: int) -> Array:
	var award: int = int(last_result["points_awarded"].get(peer, 0))
	if peer == active_peer:
		if award > 0:
			return [PlayerSeat.Status.WON, "+%d" % award]
		return [PlayerSeat.Status.LISTENING, tr("MQ_SEAT_CHOSE")]
	if not last_result["guesses"].has(peer):
		return [PlayerSeat.Status.LOST, tr("MQ_SEAT_NO_ANSWER")]
	if not (last_result["correct_guessers"] as Array).has(peer):
		# Nobody got it: a wrong answer still scores the all-or-none points.
		return [PlayerSeat.Status.LOST, tr("MQ_SEAT_WRONG_PAID") % award if award > 0 else tr("MQ_SEAT_WRONG")]
	if (last_result.get("fast", []) as Array).has(peer):
		return [PlayerSeat.Status.WON, tr("MQ_SEAT_FAST") % award]
	return [PlayerSeat.Status.WON, "+%d" % award]

## The only text feedback of the screen: what is happening and what to do.
func _update_banner() -> void:
	if phase == "IDLE" or match_over:
		phase_banner.hide_banner()
		if phase_pill != null:
			phase_pill.hide_banner()
		return
	var is_chooser: bool = _local_peer() == active_peer
	var chooser_name: String = _player_name(active_peer)
	match phase:
		MusicQuizMatch.PROPOSING:
			phase_banner.modulate.a = 0.0
			phase_banner.hide_countdown()
			if is_chooser:
				# A table of two plays the symmetric duel; a bigger one the storyteller rule.
				var duel: bool = _roster().size() <= 2
				var subtitle: String = tr("MQ_PB_CHOOSE_SUB_DUEL") % _mode().points_all_or_none if duel else tr("MQ_PB_CHOOSE_SUB") % _mode().points_storyteller_hit
				_set_phase_banners(tr("MQ_PB_CHOOSE"), subtitle, PhaseBanner.Accent.CYAN)
			else:
				_set_phase_banners(tr("MQ_PB_OPP_CHOOSING") % chooser_name.to_upper(), tr("MQ_PB_OPP_CHOOSING_SUB"), PhaseBanner.Accent.CYAN)
		MusicQuizMatch.GUESSING:
			phase_banner.modulate.a = 0.0
			phase_banner.hide_countdown()
			if is_chooser:
				var guessers: int = _roster().size() - 1
				_set_phase_banners(tr("MQ_PB_OTHERS_ANSWERING"), tr("MQ_PB_OTHERS_ANSWERING_SUB") % [answered_peers.size(), guessers], PhaseBanner.Accent.GOLD)
			else:
				var subtitle: String = tr("MQ_PB_GUESS_DONE_SUB") if chosen_local >= 0 else _guess_subtitle()
				_set_phase_banners(tr("MQ_PB_GUESS") % chooser_name.to_upper(), subtitle, PhaseBanner.Accent.GOLD)
		MusicQuizMatch.REVEAL:
			if last_result.is_empty():
				return
			phase_banner.modulate.a = 1.0
			var card: Dictionary = last_result["chosen_card"]
			var reveal_title: String = (tr("MQ_PB_REVEAL") % [card["title"], card["artist"]]).to_upper()
			phase_banner.show_phase(reveal_title, _reveal_summary(), PhaseBanner.Accent.OK)
			if phase_pill != null:
				phase_pill.show_phase(tr("MQ_CLOCK_NEXT"), "", PhaseBanner.Accent.OK)

func _set_phase_banners(title: String, subtitle: String, accent: PhaseBanner.Accent) -> void:
	phase_banner.show_phase(title, subtitle, accent)
	if phase_pill != null:
		phase_pill.show_phase(title, subtitle, accent)

## What a guesser still answering reads: the number keys, and the speed bonus when it is on.
func _guess_subtitle() -> String:
	var bonus: int = _mode().speed_bonus_points
	if bonus > 0:
		return tr("MQ_PB_GUESS_FAST_SUB") % [columns.size(), bonus]
	return tr("MQ_PB_GUESS_SUB") % columns.size()

## One line on who scored what, from the reveal payload (`MusicQuizGameMode` OUTCOME_*).
func _reveal_summary() -> String:
	var correct: Array = last_result["correct_guessers"]
	var awards: Dictionary = last_result["points_awarded"]
	match str(last_result.get("outcome", "")):
		MusicQuizGameMode.OUTCOME_SOME:
			return tr("MQ_PB_REVEAL_SOME") % [correct.size(), int(last_result["active_peer_points"]), _player_name(active_peer)]
		MusicQuizGameMode.OUTCOME_ALL:
			return tr("MQ_PB_REVEAL_ALL") % _mode().points_all_or_none
		MusicQuizGameMode.OUTCOME_NONE:
			return tr("MQ_PB_REVEAL_NONE") % _mode().points_all_or_none
		MusicQuizGameMode.OUTCOME_DUEL_RIGHT:
			return tr("MQ_PB_REVEAL_DUEL_RIGHT") % [_player_name(int(correct[0])), int(awards.get(correct[0], 0))]
		MusicQuizGameMode.OUTCOME_DUEL_WRONG:
			return tr("MQ_PB_REVEAL_DUEL_WRONG") % [_player_name(active_peer), int(last_result["active_peer_points"])]
	return ""

func _player_name(peer: int) -> String:
	return str(NetworkManager.players.get(peer, {}).get("name", "Giocatore %d" % peer))

## Collapsed, the chat header sits in the corner of the bottom bar; opened, it moves up.
func _sync_chat_position() -> void:
	chat_box.offset_top = CHAT_OPEN_TOP if chat_box.is_expanded else CHAT_CLOSED_TOP
	chat_box.offset_bottom = chat_box.offset_top + CHAT_HEIGHT

func _open_menu() -> void:
	SoundManager.play_chip_clack()
	lifecycle.open_pause_menu()

func _modal_opened(_modal: Node) -> void:
	if _authority():
		_broadcast("_client_pause", [true])

func _modal_closed(_modal: Node) -> void:
	if _authority() and not OverlayManager.is_any_modal_open():
		_broadcast("_client_pause", [false])

@rpc("authority", "call_local", "reliable")
func _client_pause(value: bool) -> void:
	paused = value
	if paused and cassette.is_playing:
		cassette.pause_playback("PARTITA IN PAUSA")
	elif not paused and (phase == MusicQuizMatch.GUESSING or preview_index >= 0):
		cassette.resume_playback()
	_update_buttons()

## The match was paused or resumed from the pause button (the protocol is `PauseSync`'s).
func _on_pause_changed(is_paused: bool, _by_name: String, _is_authority: bool) -> void:
	paused = is_paused
	if is_paused:
		if cassette.is_playing:
			cassette.pause_playback(tr("GAME_PAUSE_TITLE"))
	else:
		if phase == MusicQuizMatch.GUESSING or preview_index >= 0:
			cassette.resume_playback()
		_update_buttons()
func _player_left(peer: int) -> void:
	if not _authority() or match_state == null or match_over:
		return
	match_state.remove_peer(peer)
	bot_pending.erase(peer)
	if match_state.peers.size() < 2:
		_end_match()
	elif peer == active_peer and phase in [MusicQuizMatch.PROPOSING, MusicQuizMatch.GUESSING]:
		_start_turn()
	elif phase == MusicQuizMatch.GUESSING and match_state.all_answered(seconds_left):
		_resolve_turn()

func on_exit() -> void:
	match_over = true
	if pause_sync != null:
		pause_sync.reset()
	set_process(false)
	if feedback != null:
		feedback.clear()
	_end_all_effects()
	AudioDirector.stop_stream()
	bot_pending.clear()
	if is_instance_valid(podium):
		OverlayManager.pop_modal(podium)
		podium = null


## An answer card before the row fits it: `option_card_width` of `data/look/layout.tres`.
func _card_base_size() -> Vector2:
	return LayoutProfile.get_default().option_card_size()
