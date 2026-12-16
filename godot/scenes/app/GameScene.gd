class_name GameScene
extends Control

## Main Game Scene orchestrating HUD, Opponent Seats, Cassette, Timeline, Naming Dialog, and Podium.
## Fully synchronized in multiplayer using server-authoritative RPCs with anti-spoiler safety.

@export_group("Juice override (this node only)")
## Juice profile for this scene's buttons, card flights and table feel (card tilt);
## empty = the project default.
@export var juice: JuiceProfile = null
@export_group("")

## Whether placed cards tilt, from the profile's table feel.
var card_rotation_enabled: bool:
	get:
		return JuiceProfile.resolve(juice).table.max_variation() > 0.0

## HUD, banners and action bar follow the reference table (scene port). Scene nodes are
## reached by unique name, as the reference's rule 2 asks.
@onready var deck_count_lbl: Label = get_node_or_null("%DeckCountLabel")
@onready var turn_clock: TurnClock = %TurnClock
@onready var menu_btn: Button = %MenuButton
@onready var seats_row: SeatsRowView = %SeatsRow
@onready var pause_sync: PauseSync = %PauseSync
@onready var lifecycle: MatchLifecycle = %MatchLifecycle
@onready var match_clock: MatchClock = %MatchClock
@onready var stage_flight: CardFlightAnimator = %CardFlightAnimator
@onready var stage_drag: CardDragController = %CardDragController
@onready var hud: HudPresenter = %HudPresenter
@onready var betting: BettingController = %BettingController
@onready var naming: NamingController = %NamingController
@onready var phase_banner: PhaseBanner = %PhaseBanner
@onready var timeline_header_lbl: Label = %TimelineHeader
@onready var guess_btn: Button = %GuessButton
@onready var skip_btn: Button = %SkipButton
@onready var trade_btn: Button = %TradeButton
@onready var recall_btn: Button = %RecallButton
@onready var withdraw_bet_btn: Button = %WithdrawBetButton
@onready var pass_bet_btn: Button = %PassBetButton
@onready var confirm_bet_btn: Button = %ConfirmBetButton
@onready var timeline_view: TimelineView = %TimelineView
@onready var mystery_card_slot: Control = %MysteryCardSlot
@onready var mystery_card: CardUI = %MysteryCard
@onready var cassette_player: CassettePlayer = %CassettePlayer
@onready var start_countdown: Control = %StartCountdown
@onready var reveal_btn: Button = %RevealButton
@onready var action_hint: Label = %ActionHint
## Why an action button is greyed out ("SERVONO 3 GETTONI"), under the action bar.
@onready var action_reason: Label = %ActionReason

## Cards left in the draw pile, sent with each turn so every peer can show MAZZO.
var deck_remaining: int = 0
## Banner text for the reveal beat and for CONTINUA; set by the verdict on every peer.
## Name of the active player, kept for the TURNO label.
var last_turn_name: String = ""
## True once the podium is shown; the HUD then reads the match result, not the turn.
var match_over: bool = false

## True when the table is full enough for compact badges: their status text must be short.
var seats_compact: bool = false
## False until the first turn: before it the start countdown owns the screen.
var has_turn_started: bool = false
## The verdict the phase banner shows once the reveal beat has played.
var verdict_title: String = ""
var verdict_subtitle: String = ""
var verdict_accent: PhaseBanner.Accent = PhaseBanner.Accent.GOLD
var verdict_winner_peer: int = -1
var verdict_is_valid: bool = false
var is_verdict_shown: bool = false
const GameOverPodiumScene: PackedScene = preload("res://scenes/overlays/GameOverPodium.tscn")

var current_deck: Deck = null
var current_deck_index: int = 0
var active_peer_id: int = 1
var peer_order: Array = []
var current_turn_seat: int = 0
var turn_number: int = 1
# Server-only monotonic turn counter (broadcast as turn_number's source of truth)
var turn_sequence: int = 0

# Timeline storage per peer: peer_id -> Array[PlacedCard]
var peer_timelines: Dictionary = {}
var viewing_peer_id: int = 1

# Token economy: peer_id -> int
var peer_tokens: Dictionary = {}

# Challenging bets state:
var current_bets: Array = [] # [ { "peer_id": int, "bet_index": int, "seq": int } ]
var bet_sequence: int = 0
## True only during the betting window opened by the reveal. Placing, moving and
## recalling the card happen while listening; the reveal makes the placement final.
var is_challenging_phase: bool = false
## True while the active player types a title guess: the turn clock and the track
## are frozen on every peer until the dialog closes or its cap runs out (`NamingController`).
var is_naming_paused: bool = false
## Opponents who said NON SCOMMETTO in the current betting window. Together with the
## bets and the players without tokens it tells when the window can close early.
var betting_passed: Array = []
## Opponents who confirmed their bet in the current betting window.
var betting_confirmed: Array = []
var submitted_placement_slot: int = -1
var is_turn_transitioning: bool = false

# Bumped on every recall/unplace so a pending challenge-resolve timer becomes a no-op
var challenge_timer_token: int = 0

# URL of the track of the current turn, kept to restart the full listening window on recall
var current_track_url: String = ""

# Naming guess claim: { "title": String, "artist": String, "year": int }
var current_naming_claim: Dictionary = {}

# Server-only reference to the live card during listening
var server_live_card: Card = null

var submitted_placement_rotation: float = 0.0
var was_cassette_playing_before_pause: bool = false

## The podium currently on the OverlayManager stack, if any. Held so a rematch can pop
## exactly the instance it opened.
var current_podium: GameOverPodium = null
var bot_players: Dictionary = {} # peer_id (int) -> BotPlayer
var bot_turn_timer_token: int = 0

## True while the verdict beat is on screen. The reveal plays on the timeline's card
## when there is one, and on the stage card when the listening window expired with no
## placement, so this flag is what keeps exactly one of them visible.
var is_verdict_revealing: bool = false

## True from the end of the reveal beat until the active player (or the host) presses
## CONTINUA. As in the reference table, a reveal waits for confirmation instead of
## moving on a timer. Set on every peer; the authority decides when it ends.
var is_awaiting_continue: bool = false
## Authority only: bumped to cancel a pending continue deadline when the turn moves on.
var continue_token: int = 0
## How this mode differs from Classic (lives, a shared board, a session clock...): ClassicVariant.
var variant: ClassicVariant

## Authority & Multiplayer helpers that never fail on unconfigured/null peer:
func _is_server_authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()

func _is_remote_client() -> bool:
	return multiplayer.has_multiplayer_peer() and not multiplayer.is_server()

func _local_peer_id() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1

## Authority: true when the RPC being handled came from `peer_id` itself, or when the host
## called the handler directly (sender 0, which covers its bots). A guest can put any peer id
## in an argument; only the sender is real, so every `_server_*` that takes a `peer_id` asks.
func _sent_by(peer_id: int) -> bool:
	var sender: int = multiplayer.get_remote_sender_id()
	return sender == 0 or sender == peer_id

func _ready() -> void:
	mystery_card.custom_minimum_size = LayoutProfile.get_default().table_card_size()
	stage_flight.setup(self)
	stage_drag.setup(self)
	hud.setup(self)
	betting.setup(self)
	naming.setup(self)
	variant =(GameRules.active_mode as ClassicGameMode).make_variant() if GameRules.active_mode is ClassicGameMode else ClassicVariant.new()
	variant.setup(self)
	menu_btn.pressed.connect(_on_menu_pressed)
	guess_btn.pressed.connect(naming.open_dialog)
	skip_btn.pressed.connect(_on_skip_pressed)
	trade_btn.pressed.connect(_on_trade_pressed)
	recall_btn.pressed.connect(_on_recall_pressed)
	if withdraw_bet_btn:
		withdraw_bet_btn.pressed.connect(betting.on_withdraw_pressed)
	pass_bet_btn.pressed.connect(betting.on_pass_pressed)
	if confirm_bet_btn:
		confirm_bet_btn.pressed.connect(betting.on_confirm_pressed)
	reveal_btn.pressed.connect(_on_reveal_button_pressed)
	for btn: Button in [menu_btn, guess_btn, skip_btn, trade_btn, recall_btn, withdraw_bet_btn, pass_bet_btn, confirm_bet_btn, reveal_btn]:
		ButtonJuice.attach(btn, juice)
	if timeline_view:
		var table: TableJuice = JuiceProfile.resolve(juice).table
		timeline_view.card_rotation_enabled = table.rotation_enabled
		timeline_view.card_rotation_variation = table.max_rotation_variation
		timeline_view.slot_chosen.connect(_on_slot_chosen)
		timeline_view.recall_requested.connect(_on_recall_requested)
		timeline_view.reveal_requested.connect(_on_reveal_requested)
		timeline_view.card_clicked.connect(_on_timeline_card_clicked)
	cassette_player.time_expired.connect(_on_listening_timeout)
	# The host's cassette is the turn clock for everyone: a local play/pause button
	# would freeze or restart only one peer's clock. The game pause is the HUD button.
	cassette_player.play_pause_btn.visible = false
	# The top-bar clock shows the time; a second counter here only competed with it.
	cassette_player.counter_label.visible = false

	OverlayManager.modal_opened.connect(_on_overlay_modal_opened)
	OverlayManager.modal_closed.connect(_on_overlay_modal_closed)
	pause_sync.pause_changed.connect(_on_pause_changed)
	lifecycle.player_left.connect(_player_left)
	match_clock.clock = turn_clock
	seats_row.seat_pressed.connect(_on_seat_selected)

	# The stage card lives inside a CenterContainer, which owns its position, rotation
	# and scale and re-asserts them on every sort. That is fine while the card rests on
	# the stage, so it stays in the container and only escapes it for the duration of a
	# flight: see CardFlightAnimator.fly_to_slot for why.
	mystery_card.visible = true

	var my_id: int = _local_peer_id()
	viewing_peer_id = my_id

	if _is_server_authority() and not _has_playable_selected_deck():
		push_error("Nessun mazzo giocabile selezionato: torno alla lobby.")
		_return_to_lobby.call_deferred()
		return

	_initialize_game()
	hud.update_action_bar()

func _has_playable_selected_deck() -> bool:
	if GameSession.selected_deck_path.is_empty():
		return false
	var deck: Deck = Deck.load_json(GameSession.selected_deck_path)
	return deck != null and not deck.cards.is_empty()

func _return_to_lobby() -> void:
	SceneRouter.change_scene(SceneRouter.AppScene.LOBBY)

## Called by SceneRouter before this scene is freed. Modals live on Main's persistent
## OverlayLayer, not inside this scene, so the ones this scene owns must be popped here:
## otherwise the podium (and, on clients, the remote pause overlay) outlives the match,
## the dimmer keeps blocking the lobby, and its buttons and ESC call into a freed scene.
## Safe to call twice: `MatchLifecycle` calls it when the host drops, the router again.
func on_exit() -> void:
	match_over = true
	# Popping the pause overlay must not run the resume handler: it would restart audio
	# and RPC peers from a scene that is being torn down.
	if OverlayManager.modal_opened.is_connected(_on_overlay_modal_opened):
		OverlayManager.modal_opened.disconnect(_on_overlay_modal_opened)
	if OverlayManager.modal_closed.is_connected(_on_overlay_modal_closed):
		OverlayManager.modal_closed.disconnect(_on_overlay_modal_closed)
	if is_instance_valid(current_podium):
		OverlayManager.pop_modal(current_podium)
	current_podium = null
	pause_sync.reset()

## A player dropped out of the room (forwarded by `MatchLifecycle`). The host takes them out of
## the turn order and out of the betting window; if it was their turn the turn passes to the
## next seat, and a table left with a single player ends the match, as in MusicQuiz and
## Musicabanda. Their timeline stays in the data so the podium can still show it.
func _player_left(peer: int) -> void:
	if not _is_server_authority() or match_over:
		return
	var seat: int = peer_order.find(peer)
	if seat < 0:
		return
	var was_active: bool = peer == active_peer_id and has_turn_started
	peer_order.remove_at(seat)
	if seat < current_turn_seat:
		current_turn_seat -= 1
	var remaining_bets: Array = []
	for bet in current_bets:
		if int(bet.get("peer_id", -1)) != peer:
			remaining_bets.append(bet)
	_broadcast_player_removed(peer, peer_order, remaining_bets)

	if peer_order.size() < 2:
		_server_end_game()
		return
	# A variant whose own step the leaver was part of (the enemy's pick, a team left empty)
	# settles it itself.
	if variant.player_left(peer, seat):
		return
	if not was_active:
		# An opponent leaving can be what the betting window was waiting for.
		if is_challenging_phase:
			betting.server_close_if_done()
		return
	if is_verdict_revealing or is_awaiting_continue or is_turn_transitioning:
		# The verdict is already on its way: let it finish; the continue step then moves to
		# `current_turn_seat + 1`, so step back one to land on the seat the leaver vacated.
		current_turn_seat = posmod(seat - 1, peer_order.size())
		return
	# Mid-turn: the turn is void. Every pending timer of it is invalidated, the bets already
	# placed on it are paid back, and the next seat the variant allows plays (stepping back one
	# first, so the seat the leaver vacated is the one that comes next).
	challenge_timer_token += 1
	bot_turn_timer_token += 1
	continue_token += 1
	betting.server_refund_bets()
	current_turn_seat = posmod(seat - 1, peer_order.size())
	variant.advance_seat()
	variant.start_turn()

func _broadcast_player_removed(peer: int, order: Array, bets: Array) -> void:
	if multiplayer.has_multiplayer_peer():
		rpc("_client_player_removed", peer, order, bets)
	else:
		_client_player_removed(peer, order, bets)

@rpc("authority", "call_local", "reliable")
func _client_player_removed(peer: int, order: Array, bets: Array) -> void:
	peer_order = order.duplicate()
	current_bets = bets.duplicate(true)
	betting_passed.erase(peer)
	betting_confirmed.erase(peer)
	if viewing_peer_id == peer:
		viewing_peer_id = active_peer_id
	if peer == active_peer_id:
		# The next _client_start_turn resets the stage; the naming freeze must not outlive its owner.
		is_naming_paused = false
	_update_seats()
	_refresh_displayed_timeline()
	hud.update_action_bar()

func _process(delta: float) -> void:
	variant.process(delta)
	hud.update_clock()

## Card drag and flight juice: this scene's profile or the project default.
func _flight() -> FlightJuice:
	return JuiceProfile.resolve(juice).flight

## Single ownership rule for the card in play.
##
## The stage card and TimelineView's PlacedMysteryCard are two renderings of the same
## pending card, and for a long time both were on screen at once: GameScene flew the
## stage card onto the slot while TimelineView created a face-down card at that same
## slot, and nothing ever hid the stage card. At the verdict only the stage card was
## revealed, leaving the face-down placeholder sitting on top of it for the whole
## reveal beat. From here the timeline renders the card whenever a placement is on the
## board, the stage card renders it otherwise, and mid-flight the stage card owns it.
func _sync_mystery_card_visibility() -> void:
	if is_awaiting_continue or is_turn_transitioning:
		# If a timeout card is currently revealing directly on the stage, keep it visible until fadeout
		if is_verdict_revealing and submitted_placement_slot < 0:
			mystery_card.visible = true
			return
		mystery_card.visible = false
		return
	var timeline_owns: bool = submitted_placement_slot >= 0 and not stage_flight.is_flying
	mystery_card.visible = not timeline_owns
	var interactive_stage: bool = stage_drag.can_drag_stage() or stage_drag.dragging
	mystery_card.hover_scale_enabled = interactive_stage
	# Open hand: the card is picked up and dragged, not pressed.
	mystery_card.mouse_default_cursor_shape = Control.CURSOR_DRAG if stage_drag.dragging else (CursorManager.GRAB if interactive_stage else Control.CURSOR_ARROW)
	stage_drag.sync_placed_card_cursor()

func _initialize_game() -> void:
	# Initialize bot instances on both host and clients so bot state is known everywhere
	bot_players.clear()
	for pid in NetworkManager.players.keys():
		var pinfo: Dictionary = NetworkManager.players[pid]
		if pinfo.get("is_bot", false):
			var b_diff = pinfo.get("difficulty", BotDifficultyProfile.DifficultyLevel.MEDIO)
			var b_name: String = pinfo.get("name", "Bot " + str(pid))
			var bot: BotPlayer = BotPlayer.new()
			bot.setup(pid, b_name, b_diff)
			bot_players[pid] = bot

	if _is_server_authority():
		randomize()
		
		# Validate that a deck is selected
		if GameSession.selected_deck_path.is_empty():
			# Try to get a default deck from DecksManager
			var decks: Dictionary = DecksManager.get_available_deck_paths()
			if not decks.is_empty():
				GameSession.selected_deck_path = decks.values()[0]
			else:
				push_error("No deck selected and no decks available in DecksManager. Cannot start game.")
				return
		
		current_deck = GameSession.load_match_deck()
		if not current_deck or current_deck.cards.is_empty():
			push_error("Selected deck is empty or failed to load: %s" % GameSession.selected_deck_path)
			return
		current_deck.cards.shuffle()
		peer_order = NetworkManager.players.keys()
		if peer_order.is_empty():
			peer_order = [1]
		current_deck_index = 0

		# Assign initial starting tokens
		for pid in peer_order:
			peer_tokens[pid] = GameRules.active_mode.starting_tokens

		# Assign starting anchor card(s) to each player
		var initial_boards: Dictionary = {}
		var num_anchors: int = max(1, GameRules.active_mode.starting_anchor_cards) if ("starting_anchor_cards" in GameRules.active_mode) else 1
		for pid in peer_order:
			var player_cards: Array = []
			for a in range(num_anchors):
				if current_deck_index < current_deck.cards.size():
					var anchor_card: Card = current_deck.cards[current_deck_index]
					current_deck_index += 1
					player_cards.append(anchor_card.to_dict())
			initial_boards[pid] = player_cards
		initial_boards = variant.anchor_boards(initial_boards)

		if multiplayer.has_multiplayer_peer():
			rpc("_sync_initial_boards", initial_boards)
			rpc("_sync_tokens", peer_tokens)
			rpc("_play_start_countdown")
		else:
			_sync_initial_boards(initial_boards)
			_sync_tokens(peer_tokens)
			_play_start_countdown()

		current_turn_seat = 0
		if start_countdown.has_signal("countdown_finished"):
			await start_countdown.countdown_finished
		variant.start_turn()

@rpc("authority", "call_local", "reliable")
func _play_start_countdown() -> void:
	if start_countdown:
		start_countdown.start_countdown()

@rpc("authority", "call_local", "reliable")
func _sync_initial_boards(boards: Dictionary) -> void:
	var my_id: int = _local_peer_id()
	viewing_peer_id = my_id
	OverlayManager.pop_modal(current_podium) # a rematch closes a client's podium (the host's is gone)
	peer_timelines.clear() # and every board starts over, on clients too

	for pid in boards.keys():
		var raw_val: Variant = boards[pid]
		var card_list: Array = raw_val if raw_val is Array else [raw_val]
		if not peer_timelines.has(int(pid)):
			var typed_arr: Array[PlacedCard] = []
			peer_timelines[int(pid)] = typed_arr
		for i in range(card_list.size()):
			var c_dict: Dictionary = card_list[i] if card_list[i] is Dictionary else {}
			var c_data: Card = Card.from_dict(c_dict)
			var anchor_rot: float = timeline_view.calc_placement_rotation(i, c_data) if timeline_view else PlacedCard.calc_slot_rotation(i, c_data)
			var placed: PlacedCard = PlacedCard.create(c_data, int(pid), true, anchor_rot)
			(peer_timelines[int(pid)] as Array[PlacedCard]).append(placed)
		# Ensure initial cards are sorted chronologically
		(peer_timelines[int(pid)] as Array[PlacedCard]).sort_custom(func(a: PlacedCard, b: PlacedCard) -> bool: return a.year < b.year)
	variant.boards_synced()
	_update_seats()
	_refresh_displayed_timeline()

## One badge per player, in turn order, the local player included. Every value is
## re-read from the match state; the seat ignores values it already shows.
func _update_seats() -> void:
	if seats_row == null:
		return
	var my_id: int = _local_peer_id()
	var order: Array = peer_order if not peer_order.is_empty() else peer_timelines.keys()
	# The status texts depend on the layout, so it is decided before the models are built.
	seats_compact = seats_row.is_compact_for(order.size())
	var models: Array[SeatModel] = []
	for pid: int in order:
		var model: SeatModel = SeatModel.make(pid, _name_of(pid), pid == my_id)
		model.cards = (peer_timelines.get(pid, []) as Array).size()
		model.cards_target = GameRules.active_mode.timeline_length
		model.tokens = int(peer_tokens.get(pid, GameRules.active_mode.starting_tokens))
		model.active = has_turn_started and not match_over and pid == active_peer_id
		model.set_status_pair(_seat_status(pid))
		variant.decorate_seat(model)
		models.append(model)
	seats_row.apply(models)

## [PlayerSeat.Status, text] for one player: what they are doing right now, in words.
func _seat_status(pid: int) -> Array:
	if not has_turn_started or match_over:
		return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]
	if pid == active_peer_id:
		if is_verdict_shown:
			return [PlayerSeat.Status.WON, tr("SEAT_RIGHT")] if verdict_winner_peer == pid else [PlayerSeat.Status.LOST, tr("SEAT_WRONG")]
		if is_challenging_phase:
			return [PlayerSeat.Status.FINAL, tr("SEAT_FINAL")]
		if is_naming_paused:
			return [PlayerSeat.Status.GUESSING, tr("SEAT_GUESSING")]
		if submitted_placement_slot >= 0:
			return [PlayerSeat.Status.PLACED, tr("SEAT_PLACED")]
		return [PlayerSeat.Status.LISTENING, tr("SEAT_LISTENING")]
	if is_verdict_shown and verdict_winner_peer == pid:
		return [PlayerSeat.Status.WON, tr("SEAT_STOLE")]
	if not is_challenging_phase or is_verdict_revealing:
		return [PlayerSeat.Status.IDLE, tr("SEAT_WAITING")]
	var bet_slot: int = _bet_slot_of(pid)
	if bet_slot >= 0:
		# A compact badge cut "HA SCOMMESSO · SLOT 2" before the number; the green chip
		# already says it is a bet.
		return [PlayerSeat.Status.BET_PLACED, tr("SEAT_BET_SHORT" if seats_compact else "SEAT_BET") % (bet_slot + 1)]
	if betting_passed.has(pid):
		return [PlayerSeat.Status.IDLE, tr("SEAT_PASSED_ME") if pid == _local_peer_id() else tr("SEAT_PASSED")]
	if peer_tokens.get(pid, GameRules.active_mode.starting_tokens) < GameRules.active_mode.challenge_cost:
		return [PlayerSeat.Status.NO_TOKENS, tr("SEAT_NO_TOKENS")]
	return [PlayerSeat.Status.CAN_BET, tr("SEAT_CAN_BET_ME") if pid == _local_peer_id() else tr("SEAT_CAN_BET")]

## The slot a player bet on in the current window, or -1.
func _bet_slot_of(pid: int) -> int:
	for bet in current_bets:
		if bet.get("peer_id", -1) == pid:
			return bet.get("bet_index", -1)
	return -1

func _name_of(pid: int) -> String:
	var fallback: String = tr("GS_PLAYER_DEFAULT") + str(pid)
	return NetworkManager.players.get(pid, {}).get("name", fallback)

func _on_seat_selected(pid: int) -> void:
	SoundManager.play_chip_clack()
	var my_id: int = _local_peer_id()
	# A second click on the same badge goes back to the turn in progress.
	if viewing_peer_id == pid:
		viewing_peer_id = active_peer_id
	else:
		viewing_peer_id = pid
	_update_seats()
	_refresh_displayed_timeline()

func _refresh_displayed_timeline() -> void:
	var my_id: int = _local_peer_id()
	var is_active: bool = (my_id == active_peer_id)

	var target_name: String = _name_of(viewing_peer_id).to_upper()
	if viewing_peer_id == my_id:
		timeline_header_lbl.text = tr("GAME_TIMELINE_HEADER")
	elif viewing_peer_id != active_peer_id:
		timeline_header_lbl.text = tr("GS_TIMELINE_PEEK") % target_name
	elif is_challenging_phase:
		timeline_header_lbl.text = tr("GS_TIMELINE_BET") % target_name
	else:
		timeline_header_lbl.text = tr("GS_TIMELINE_OF") % target_name

	var target_cards: Array[PlacedCard] = []
	if peer_timelines.has(viewing_peer_id):
		for c in peer_timelines[viewing_peer_id]:
			target_cards.append(c)

	var show_slots: bool = false
	var bets_dict: Dictionary = {}
	var disabled_slots: Array = []

	if not is_challenging_phase:
		# No slots once the turn is being resolved: the verdict owns the row.
		if is_active and viewing_peer_id == my_id and not is_turn_transitioning and not is_awaiting_continue:
			show_slots = true
			if submitted_placement_slot >= 0:
				disabled_slots.append(submitted_placement_slot)
	else:
		if viewing_peer_id == active_peer_id:
			show_slots = true

			if submitted_placement_slot >= 0:
				disabled_slots.append(submitted_placement_slot)

			var my_has_bet: bool = false
			for b in current_bets:
				var b_pid: int = b.get("peer_id", 0)
				var b_idx: int = b.get("bet_index", -1)
				if b_pid == my_id:
					my_has_bet = true
				var b_name: String = "P" + str(b_pid)
				if NetworkManager.players.has(b_pid):
					b_name = NetworkManager.players[b_pid].get("name", b_name)
				var b_seq: int = int(b.get("seq", 0))
				# "color" is what TimelineSlot has been asking for since forever; it was
				# never in the dictionary, so the bet chip always fell back to the plain
				# pink one. Derived from the peer id, so every machine agrees.
				bets_dict[b_idx] = {
					"name": b_name,
					"seq": b_seq,
					"peer_id": b_pid,
					"color": NetworkManager.player_color_int(b_pid),
				}
				if not is_active:
					disabled_slots.append(b_idx)

			var my_tokens: int = peer_tokens.get(my_id, GameRules.active_mode.starting_tokens)
			if is_active:
				# The reveal made the placement final.
				timeline_view.is_interactive = false
			elif not variant.can_bet(my_id) or (not my_has_bet and my_tokens < GameRules.active_mode.challenge_cost):
				timeline_view.is_interactive = false
			else:
				timeline_view.is_interactive = not is_turn_transitioning and not is_verdict_revealing and not stage_flight.is_flying and not is_awaiting_continue

	if not is_challenging_phase:
		timeline_view.is_interactive = show_slots and not stage_flight.is_flying and not is_turn_transitioning

	var active_placed_slot: int = submitted_placement_slot if viewing_peer_id == active_peer_id else -1
	timeline_view.owner_peer = viewing_peer_id
	timeline_view.set_timeline(target_cards, show_slots, bets_dict, disabled_slots, active_placed_slot)
	stage_drag.sync_placed_card_cursor()
	hud.sync_flip_hints()
	hud.update_action_bar()
	_update_header_stats()

func _server_start_turn() -> void:
	if _is_remote_client():
		return

	if current_deck_index >= current_deck.cards.size():
		_server_end_game()
		return

	active_peer_id = peer_order[current_turn_seat]
	server_live_card = current_deck.cards[current_deck_index]
	current_deck_index += 1

	current_bets.clear()
	bet_sequence = 0
	submitted_placement_slot = -1
	current_naming_claim.clear()

	# ANTI-SPOILER: send ONLY url and active peer, never title/year!
	# NOTE: current_deck_index is a draw pointer (anchor cards consume indices too),
	# so it is NOT a turn counter: turn_sequence is the server-side progression and
	# turn_number is derived from it on every peer inside _client_start_turn.
	turn_sequence += 1
	var remaining: int = current_deck.cards.size() - current_deck_index
	if multiplayer.has_multiplayer_peer():
		rpc("_client_start_turn", active_peer_id, server_live_card.url, turn_sequence, remaining)
	else:
		_client_start_turn(active_peer_id, server_live_card.url, turn_sequence, remaining)

	bot_turn_timer_token += 1
	var current_bot_token: int = bot_turn_timer_token
	if bot_players.has(active_peer_id):
		_handle_bot_active_turn(active_peer_id, current_bot_token)

	# The host's cassette is the turn clock: the listening window, then the betting
	# window opened by the reveal (see _on_listening_timeout).

func _update_header_stats() -> void:
	if deck_count_lbl != null:
		deck_count_lbl.text = tr("GS_DECK_COUNT") % deck_remaining
	hud.update_hud()

@rpc("authority", "call_local", "reliable")
func _client_start_turn(peer_id: int, track_url: String, turn_idx: int = 1, remaining: int = 0) -> void:
	is_turn_transitioning = false
	active_peer_id = peer_id
	if peer_id == multiplayer.get_unique_id():
		SoundManager.play("turn_yours")
	turn_number = turn_idx
	deck_remaining = remaining
	match_over = false
	is_challenging_phase = false
	current_bets.clear()
	submitted_placement_slot = -1
	naming.reset_turn()
	betting_passed.clear()
	betting_confirmed.clear()
	current_track_url = track_url
	cassette_player.play_pause_btn.disabled = false

	has_turn_started = true
	is_verdict_shown = false
	# Everyone watches the turn in progress; a badge click peeks at another timeline.
	viewing_peer_id = active_peer_id

	var player_name: String = tr("GS_PLAYER_DEFAULT") + str(active_peer_id)
	if NetworkManager.players.has(active_peer_id):
		player_name = NetworkManager.players[active_peer_id].get("name", player_name)
	# The name is shown on the HUD by hud.update_hud(); keep it for the turn banner.
	last_turn_name = player_name

	_update_header_stats()

	# Reset mystery card visuals and flight state
	stage_flight.kill()
	stage_flight.is_flying = false
	is_verdict_revealing = false
	is_awaiting_continue = false
	stage_drag.reset_stage_card()
	mystery_card.flip_to_back()
	_sync_mystery_card_visibility()

	_update_seats()
	_refresh_displayed_timeline()
	hud.update_action_bar()
	hud.update_reveal_affordances()

	%TapeDrop.load_tape(GameRules.active_mode.listening_timeout_seconds, track_url, TapeDrop.Kind.TURN, peer_id)

func _on_slot_chosen(slot_idx: int) -> void:
	if is_turn_transitioning or is_awaiting_continue:
		if is_awaiting_continue:
			_request_continue()
		return

	var my_id: int = _local_peer_id()

	# If inspecting an opponent's timeline (not active timeline), slot clicking is disabled
	if viewing_peer_id != my_id and (not is_challenging_phase or viewing_peer_id != active_peer_id):
		return

	if my_id == active_peer_id:
		# Until the reveal the card is the active player's to place and move around.
		if is_challenging_phase or is_verdict_revealing or stage_flight.is_flying:
			return
		if slot_idx == submitted_placement_slot and not stage_drag.was_placed_via_drag:
			return
		if not stage_drag.was_placed_via_drag:
			var target_card: Card = server_live_card if server_live_card else mystery_card.card_data
			submitted_placement_rotation = timeline_view.calc_placement_rotation(slot_idx, target_card) if timeline_view else PlacedCard.calc_slot_rotation(slot_idx, target_card)
		if submitted_placement_slot >= 0:
			if _is_remote_client():
				rpc_id(1, "_server_relocate_placement", my_id, slot_idx, submitted_placement_rotation)
			else:
				_server_relocate_placement(my_id, slot_idx, submitted_placement_rotation)
		else:
			if _is_remote_client():
				rpc_id(1, "_server_place_card", slot_idx, submitted_placement_rotation)
			else:
				_server_place_card(slot_idx, submitted_placement_rotation)
	elif is_challenging_phase:
		if betting_confirmed.has(my_id):
			return
		if slot_idx == submitted_placement_slot:
			return
		for b in current_bets:
			if b.get("bet_index", -1) == slot_idx:
				return
		# Like the placed card: a bet already down moves to the clicked free slot.
		if _bet_slot_of(my_id) >= 0:
			SoundManager.play_chip_clack()
			if _is_remote_client():
				rpc_id(1, "_server_move_bet", my_id, slot_idx)
			else:
				_server_move_bet(my_id, slot_idx)
			return

		var tokens: int = peer_tokens.get(my_id, GameRules.active_mode.starting_tokens)
		if tokens >= GameRules.active_mode.challenge_cost:
			SoundManager.play_chip_clack()
			timeline_view.is_interactive = false
			if _is_remote_client():
				rpc_id(1, "_server_place_bet", my_id, slot_idx)
			else:
				_server_place_bet(my_id, slot_idx)

func _on_timeline_card_clicked(card_ui: CardUI) -> void:
	# During await_continue phase, clicking any timeline card advances the turn
	if is_awaiting_continue:
		_request_continue()

@rpc("any_peer", "reliable")
func _server_place_card(slot_idx: int, rot_deg: float = 0.0) -> void:
	if _is_remote_client():
		return
	if not _sent_by(active_peer_id):
		return
	if is_challenging_phase or is_turn_transitioning:
		return
	if rot_deg == 0.0:
		rot_deg = timeline_view.calc_placement_rotation(slot_idx, server_live_card) if timeline_view else PlacedCard.calc_slot_rotation(slot_idx, server_live_card)
	submitted_placement_rotation = rot_deg
	# Already placed: a click that crossed the server's reply moves the card instead.
	if submitted_placement_slot >= 0:
		_server_relocate_placement(active_peer_id, slot_idx, rot_deg)
		return
	var max_slots: int = (peer_timelines.get(active_peer_id, []) as Array).size() + 1
	if slot_idx < 0 or slot_idx >= max_slots:
		return
	submitted_placement_slot = slot_idx
	if multiplayer.has_multiplayer_peer():
		rpc("_client_place_card", slot_idx, rot_deg)
	else:
		_client_place_card(slot_idx, rot_deg)

## The card flies onto the active timeline. The track and the clock keep running: this
## is still the listening phase, and the card can still be moved or recalled.
@rpc("authority", "call_local", "reliable")
func _client_place_card(slot_idx: int, rot_deg: float = 0.0) -> void:
	submitted_placement_slot = slot_idx
	if not card_rotation_enabled:
		submitted_placement_rotation = 0.0
	elif rot_deg != 0.0:
		submitted_placement_rotation = rot_deg
	timeline_view.placed_card_rotation = submitted_placement_rotation
	viewing_peer_id = active_peer_id
	_update_seats()
	_refresh_displayed_timeline()
	stage_flight.is_flying = true
	_sync_mystery_card_visibility()
	var placed_node: CardUI = timeline_view.get_placed_card_node()
	if placed_node:
		placed_node.modulate.a = 0.0
		placed_node.set_natural_rotation(submitted_placement_rotation)
	await get_tree().process_frame
	stage_flight.fly_to_slot(slot_idx)

@rpc("authority", "call_local", "reliable")
func _client_enter_betting() -> void:
	betting.client_enter_betting()

@rpc("any_peer", "reliable")
func _server_place_bet(peer_id: int, slot_idx: int) -> void:
	betting.server_place_bet(peer_id, slot_idx)

@rpc("authority", "call_local", "reliable")
func _broadcast_bet_placed(bet_data: Dictionary, updated_tokens: Dictionary) -> void:
	betting.broadcast_bet_placed(bet_data, updated_tokens)

## Moves an existing bet to another free slot. No token changes hands and the bet keeps
## its sequence number, so moving does not cost the priority it already had.
@rpc("any_peer", "reliable")
func _server_move_bet(peer_id: int, new_slot: int) -> void:
	betting.server_move_bet(peer_id, new_slot)

@rpc("authority", "call_local", "reliable")
func _client_bets_moved(updated_bets: Array) -> void:
	betting.client_bets_moved(updated_bets)

@rpc("any_peer", "reliable")
func _server_relocate_placement(peer_id: int, new_slot: int, rot_deg: float = 0.0) -> void:
	if _is_remote_client():
		return
	if peer_id != active_peer_id or not _sent_by(peer_id):
		return
	if is_challenging_phase or submitted_placement_slot < 0:
		return
	if new_slot == submitted_placement_slot:
		if rot_deg != 0.0:
			submitted_placement_rotation = rot_deg
		if multiplayer.has_multiplayer_peer():
			rpc("_client_relocate_placement", new_slot, current_bets, peer_tokens, submitted_placement_rotation)
		else:
			_client_relocate_placement(new_slot, current_bets, peer_tokens, submitted_placement_rotation)
		return
	if is_verdict_revealing or is_awaiting_continue or is_turn_transitioning:
		return

	var target_timeline: Array = peer_timelines.get(active_peer_id, [])
	var max_slots: int = target_timeline.size() + 1
	if new_slot < 0 or new_slot >= max_slots:
		return

	submitted_placement_slot = new_slot
	if rot_deg != 0.0:
		submitted_placement_rotation = rot_deg

	if multiplayer.has_multiplayer_peer():
		rpc("_client_relocate_placement", new_slot, current_bets, peer_tokens, submitted_placement_rotation)
	else:
		_client_relocate_placement(new_slot, current_bets, peer_tokens, submitted_placement_rotation)

@rpc("authority", "call_local", "reliable")
func _client_relocate_placement(new_slot: int, updated_bets: Array, updated_tokens: Dictionary, rot_deg: float = 0.0) -> void:
	stage_flight.kill()
	stage_flight.is_flying = false

	submitted_placement_slot = new_slot
	if not card_rotation_enabled:
		submitted_placement_rotation = 0.0
	elif rot_deg != 0.0:
		submitted_placement_rotation = rot_deg
	timeline_view.placed_card_rotation = submitted_placement_rotation
	current_bets = updated_bets
	peer_tokens = updated_tokens

	SoundManager.play_card_place()

	_update_header_stats()
	_update_seats()
	_refresh_displayed_timeline()
	hud.update_action_bar()
	hud.update_reveal_affordances()
	_sync_mystery_card_visibility()

@rpc("any_peer", "reliable")
func _server_withdraw_bet(peer_id: int) -> void:
	betting.server_withdraw_bet(peer_id)

@rpc("authority", "call_local", "reliable")
func _client_withdraw_bet(_withdrawn_peer_id: int, updated_bets: Array, updated_tokens: Dictionary) -> void:
	betting.client_withdraw_bet(_withdrawn_peer_id, updated_bets, updated_tokens)

@rpc("authority", "call_local", "reliable")
func _sync_tokens(tokens_dict: Dictionary) -> void:
	%ProgressTracker.note_tokens(peer_tokens, tokens_dict)
	peer_tokens = tokens_dict
	_update_header_stats()
	hud.update_action_bar()
	_update_seats()

## While listening the active player can recall the placed card to the stage. The
## listening clock keeps running: recalling does not buy time. After the reveal the
## placement is final and recall is no longer offered.

func _can_recall() -> bool:
	var my_id: int = _local_peer_id()
	return my_id == active_peer_id and not is_challenging_phase and submitted_placement_slot >= 0 and not is_turn_transitioning and not stage_flight.is_flying

## The ACTIVE player reveals by clicking their face-down placed card (or the button).
## The reveal does not flip the card yet: it locks the placement and opens the betting
## window; the verdict comes when that window closes.

func _can_reveal() -> bool:
	var my_id: int = _local_peer_id()
	var is_bot_active: bool = bot_players.has(active_peer_id)
	return (my_id == active_peer_id or is_bot_active) and not is_challenging_phase and submitted_placement_slot >= 0 and not is_turn_transitioning and not stage_flight.is_flying

func _on_reveal_requested() -> void:
	# Left-click on the face-down placed card in the timeline
	if not _can_reveal():
		return
	_request_reveal()

func _request_reveal() -> void:
	var my_id: int = _local_peer_id()
	SoundManager.play_card_place()
	if _is_remote_client():
		rpc_id(1, "_server_reveal_now", my_id)
	else:
		_server_reveal_now(my_id)

## The one button in the bar does two jobs: it reveals while a placement is pending, and
## it continues once the verdict is shown. The reference table splits it the same way.
func _on_reveal_button_pressed() -> void:
	if is_awaiting_continue:
		_request_continue()
	else:
		_on_reveal_requested()

func _can_continue() -> bool:
	var my_id: int = _local_peer_id()
	return is_awaiting_continue and (my_id == active_peer_id or my_id == 1)

func _request_continue() -> void:
	if not _can_continue():
		return
	var my_id: int = _local_peer_id()
	SoundManager.play_chip_clack()
	if _is_remote_client():
		rpc_id(1, "_server_confirm_reveal", my_id)
	else:
		_server_confirm_reveal(my_id)

@rpc("any_peer", "reliable")
func _server_confirm_reveal(peer_id: int) -> void:
	if _is_remote_client():
		return
	if not is_awaiting_continue:
		return
	if (peer_id != active_peer_id and peer_id != 1) or not _sent_by(peer_id):
		return
	_server_continue_after_reveal()

## Authority: starts the reveal deadline once the verdict beat is over. Solo waits for
## CONTINUA with no deadline on an ordinary reveal, and a timeout moves on after 4 s.
## Multiplayer waits 60 s, or 45 s after a timeout, matching the reference.
func _server_arm_continue_deadline(is_timeout: bool) -> void:
	continue_token += 1
	var token: int = continue_token
	var multi: bool = multiplayer.has_multiplayer_peer() and peer_order.size() > 1
	var seconds: float = -1.0
	if bot_players.has(active_peer_id):
		seconds = 5.0
	elif multi:
		seconds = 45.0 if is_timeout else 60.0
	elif is_timeout:
		seconds = 4.0
	if seconds <= 0.0:
		return
	get_tree().create_timer(seconds).timeout.connect(func():
		# The scene may have been left before the deadline fires.
		if is_instance_valid(self) and token == continue_token and is_awaiting_continue:
			_server_continue_after_reveal()
	)

## Authority: the verdict is confirmed. Clears the reveal on every peer, then either
## ends the match on a completed timeline or hands the turn to the next seat.
func _server_continue_after_reveal() -> void:
	if not is_awaiting_continue:
		return
	continue_token += 1
	if multiplayer.has_multiplayer_peer():
		rpc("_client_continue_reveal")
	else:
		_client_continue_reveal()
	variant.continue_after_reveal()

@rpc("authority", "call_local", "reliable")
func _client_continue_reveal() -> void:
	is_awaiting_continue = false
	hud.update_reveal_affordances()

@rpc("any_peer", "reliable")
func _server_reveal_now(peer_id: int) -> void:
	if _is_remote_client():
		return
	if (peer_id != active_peer_id and not bot_players.has(active_peer_id)) or not _sent_by(peer_id):
		return
	if is_challenging_phase or submitted_placement_slot < 0 or is_turn_transitioning or is_naming_paused:
		return
	betting.server_start_betting()

## Bot AI Turn Handling
func _handle_bot_active_turn(bot_id: int, token: int) -> void:
	var bot: BotPlayer = bot_players.get(bot_id)
	if bot == null:
		return

	# Listen before claiming a name or placing a card: the track starts on the tape drop.
	await %TapeDrop.wait_for_drop()
	var think_time: float = bot.get_think_time()
	await get_tree().create_timer(think_time).timeout

	# Guard against state changes during think delay
	if token != bot_turn_timer_token or match_over or active_peer_id != bot_id or is_challenging_phase:
		return
	if server_live_card == null:
		return
	if bot.pull_naming_decision():
		naming.server_claim(bot_id, server_live_card.title, server_live_card.artist, server_live_card.year)

	# 3. Calculate target slot on bot's own timeline
	var target_timeline: Array = peer_timelines.get(bot_id, [])
	var chosen_slot: int = bot.calculate_placement_slot(target_timeline, server_live_card.year)

	# 4. Place card, leave it on the timeline for a beat so humans see it, then reveal
	_server_place_card(chosen_slot)
	await get_tree().create_timer(_flight().bot_reveal_wait).timeout
	if not is_instance_valid(self) or token != bot_turn_timer_token or match_over or active_peer_id != bot_id:
		return
	betting.server_start_betting()

@rpc("any_peer", "reliable")
func _server_pass_bet(peer_id: int) -> void:
	betting.server_pass_bet(peer_id)

@rpc("authority", "call_local", "reliable")
func _client_bet_passed(passed: Array) -> void:
	betting.client_bet_passed(passed)

@rpc("any_peer", "reliable")
func _server_confirm_bet(peer_id: int) -> void:
	betting.server_confirm_bet(peer_id)

@rpc("authority", "call_local", "reliable")
func _client_bet_confirmed(confirmed: Array) -> void:
	betting.client_bet_confirmed(confirmed)

func _on_recall_pressed() -> void:
	if not _can_recall():
		return
	_request_unplace()

func _on_recall_requested() -> void:
	# Right-click on the face-down placed card in the timeline
	if not _can_recall():
		return
	_request_unplace()

func _request_unplace() -> void:
	var my_id: int = _local_peer_id()
	if _is_remote_client():
		rpc_id(1, "_server_unplace_card", my_id)
	else:
		_server_unplace_card(my_id)

@rpc("any_peer", "reliable")
func _server_unplace_card(peer_id: int) -> void:
	if _is_remote_client():
		return
	if peer_id != active_peer_id or not _sent_by(peer_id):
		return
	if is_challenging_phase or submitted_placement_slot < 0 or is_turn_transitioning:
		return

	# Bets only exist after the reveal, and the reveal locks the card: nothing to refund.
	submitted_placement_slot = -1
	submitted_placement_rotation = 0.0

	if multiplayer.has_multiplayer_peer():
		rpc("_client_unplace_card", peer_tokens)
	else:
		_client_unplace_card(peer_tokens)

@rpc("authority", "call_local", "reliable")
func _client_unplace_card(updated_tokens: Dictionary) -> void:
	is_challenging_phase = false
	is_verdict_revealing = false
	peer_tokens = updated_tokens

	var placed_node: CardUI = timeline_view.get_placed_card_node()
	if placed_node:
		stage_flight.enter_top_level()
		mystery_card.global_position = placed_node.global_position
		mystery_card.scale = Vector2.ONE

	submitted_placement_slot = -1
	submitted_placement_rotation = 0.0
	timeline_view.placed_card_rotation = 0.0

	# Fly the mystery card back from the timeline slot onto the stage
	stage_flight.fly_back()
	SoundManager.play_card_place()

	_update_header_stats()
	_update_seats()
	_refresh_displayed_timeline()
	hud.update_action_bar()
	hud.update_reveal_affordances()

func _server_resolve_turn() -> void:
	is_challenging_phase = false
	var target_timeline: Array = peer_timelines.get(active_peer_id, [])
	var placed_right: bool = GameRules.is_placement_valid(target_timeline, server_live_card.year, submitted_placement_slot)
	# The claim pays its tokens here; the variant decides whether naming is also needed (PRO).
	var named: Dictionary = naming.server_judge(server_live_card)
	var naming_reward_granted: bool = named["rewarded"]
	var is_valid: bool = variant.keeps_card(placed_right, named)

	var winner_peer_id: int = active_peer_id
	var final_slot_idx: int = submitted_placement_slot

	# Bets steal only a wrong placement, as in Classic: a right one left unnamed is discarded.
	if not placed_right and not current_bets.is_empty() and variant.bets_steal():
		var winning_bet: Dictionary = GameRules.resolve_theft(target_timeline, server_live_card.year, current_bets)
		if not winning_bet.is_empty():
			winner_peer_id = winning_bet["peer_id"]
			final_slot_idx = winning_bet["bet_index"]
			is_valid = true

	variant.on_verdict(is_valid, winner_peer_id)
	if multiplayer.has_multiplayer_peer():
		rpc("_broadcast_verdict", is_valid, server_live_card.to_dict(), final_slot_idx, winner_peer_id, naming_reward_granted, peer_tokens, variant.awaits_continue(), submitted_placement_rotation, named)
	else:
		_broadcast_verdict(is_valid, server_live_card.to_dict(), final_slot_idx, winner_peer_id, naming_reward_granted, peer_tokens, variant.awaits_continue(), submitted_placement_rotation, named)

## `named`: which parts of the active player's claim were right (`NamingController.server_judge`).
@rpc("authority", "call_local", "reliable")
func _broadcast_verdict(is_valid: bool, card_dict: Dictionary, slot_idx: int, winner_peer_id: int, naming_reward: bool, updated_tokens: Dictionary, awaits_continue: bool, rot_deg: float = 0.0, named: Dictionary = {}) -> void:
	is_turn_transitioning = true
	is_challenging_phase = false
	is_verdict_revealing = true
	timeline_view.is_interactive = false
	peer_tokens = updated_tokens
	if cassette_player and cassette_player.is_playing:
		cassette_player.stop_playback()
	# The banner tells the outcome; the deck only says it stopped.
	cassette_player.status_lbl.text = ""

	verdict_is_valid = is_valid
	verdict_winner_peer = winner_peer_id if is_valid else -1
	is_verdict_shown = false
	hud.compose_verdict(card_dict, slot_idx < 0, naming_reward, not awaits_continue and variant.awaits_continue(), named)

	_update_header_stats()
	# Locks the action bar and, through it, hides the reveal affordances: the verdict
	# is already decided, so nothing should look clickable from here on.
	hud.update_action_bar()

	var revealed_card: Card = Card.from_dict(card_dict)
	variant.record_reveal(%MatchRecap, revealed_card, is_valid, winner_peer_id, naming_reward)
	%ProgressTracker.note_verdict(slot_idx < 0, active_peer_id, peer_tokens)

	# Reveal on the card the player is actually looking at. With a placement on the
	# board that is TimelineView's card, otherwise it is the stage card: the reveal
	# used to play on the stage card unconditionally, which left the face-down
	# placeholder sitting on top of it for the whole beat (and, on a wrong guess, for
	# the rest of the turn, because the placeholder was only rebuilt on the valid
	# branch). reveal_placed_card returns null when there is no placeholder, which is
	# the case for a Trade or a listening timeout, and falls back to the stage card.
	var placed: CardUI = timeline_view.reveal_placed_card(revealed_card, is_valid) if slot_idx >= 0 else null
	var revealed_on_stage: bool = placed == null
	if revealed_on_stage:
		mystery_card.setup(revealed_card, false)
		mystery_card.reveal(true)
		mystery_card.show_verdict(is_valid)

	var revealed_node: Control = mystery_card if revealed_on_stage else placed
	var verdict_turn: int = turn_number
	_sync_mystery_card_visibility()

	var tween: Tween = create_tween()
	tween.tween_interval(_flight().verdict_hold)

	if is_valid:
		tween.tween_callback(func():
			SoundManager.play_success()
			SoundManager.play_card_place()
			var was_stolen: bool = (winner_peer_id != active_peer_id)
			if naming_reward:
				SoundManager.play_token_bling()
			# The reveal beat is over: the banner and the seats now tell the outcome.
			is_verdict_shown = true
			hud.announce_claim()
			hud.react_to_verdict(true, winner_peer_id)

			if not peer_timelines.has(winner_peer_id):
				peer_timelines[winner_peer_id] = []
			var target_list: Array = peer_timelines[winner_peer_id]
			var insert_idx: int = slot_idx
			if was_stolen:
				insert_idx = GameRules.find_correct_index(target_list, revealed_card.year)

			var final_rot: float = rot_deg if rot_deg != 0.0 else submitted_placement_rotation
			if not card_rotation_enabled:
				final_rot = 0.0
			elif was_stolen or final_rot == 0.0:
				final_rot = timeline_view.calc_placement_rotation(insert_idx, revealed_card) if timeline_view else PlacedCard.calc_slot_rotation(insert_idx, revealed_card)
			var placed_card: PlacedCard = PlacedCard.create(revealed_card, winner_peer_id, false, final_rot)
			(target_list as Array[PlacedCard]).insert(clampi(insert_idx, 0, target_list.size()), placed_card)

			# The card is committed to the board now, so the pending placement is over:
			# clearing these before the rebuild is what stops the row from growing a
			# placeholder on top of the card it just committed.
			submitted_placement_slot = -1
			submitted_placement_rotation = 0.0
			timeline_view.placed_card_rotation = 0.0
			is_verdict_revealing = false
			_update_seats()
			_refresh_displayed_timeline()
			stage_drag.reset_stage_card()
			_sync_mystery_card_visibility()
			_update_header_stats()
			hud.update_reveal_affordances()
		)
	else:
		tween.tween_callback(func():
			SoundManager.play_failure()
			if naming_reward:
				SoundManager.play_token_bling()
			is_verdict_shown = true
			hud.update_hud()
			hud.announce_claim()
			hud.react_to_verdict(false, -1)

			# Shake & fadeout on revealed_node. While shaking, the card stays in the timeline.
			# When the fadeout finishes, clean up the timeline and reset the stage card.
			# Bound to the scene, not the card: the callback below must run even if the card node
			# is rebuilt mid-shake.
			var flight: FlightJuice = _flight()
			var shake: Tween = create_tween()
			revealed_node.modulate = flight.burn_tint
			var rest_x: float = revealed_node.global_position.x
			for offset: float in flight.burn_shake_offsets:
				shake.tween_property(revealed_node, "global_position:x", rest_x + offset, flight.burn_shake_step)
			shake.tween_property(revealed_node, "global_position:x", rest_x, flight.burn_shake_step)
			flight.burn_fade.tween_property(shake, revealed_node, ^"modulate:a", 0.0)
			shake.tween_callback(func():
				# The card is burned: drop the pending placement and refresh timeline. A next turn
				# that already started (no CONTINUA, or a quick one) owns the placement now.
				if turn_number != verdict_turn:
					return
				submitted_placement_slot = -1
				submitted_placement_rotation = 0.0
				timeline_view.placed_card_rotation = 0.0
				is_verdict_revealing = false
				_refresh_displayed_timeline()
				stage_drag.reset_stage_card()
				_sync_mystery_card_visibility()
				hud.update_reveal_affordances()
			)
		)

	# Give the shake animation time to complete before enabling CONTINUA
	tween.tween_interval(_flight().verdict_settle)

	# The turn does not advance on a timer: the verdict stays on screen until CONTINUA.
	# The flag is raised only after the beat above has played, so a confirmation cannot
	# land while the card is still being inserted into the timeline. A purchase has
	# nothing to confirm and passes straight through, as in the reference.
	var was_timeout: bool = slot_idx < 0
	tween.tween_callback(func():
		if not awaits_continue:
			if _is_server_authority():
				is_awaiting_continue = true
				_server_continue_after_reveal()
			return
		is_awaiting_continue = true
		hud.update_reveal_affordances()
		if _is_server_authority():
			_server_arm_continue_deadline(was_timeout)
	)

## The match is over: the variant ranks the players (Classic: most cards).
func _server_end_game() -> void:
	var result: Array = variant.summary()
	if multiplayer.has_multiplayer_peer():
		rpc("_broadcast_podium", result[0], result[1])
	else:
		_broadcast_podium(result[0], result[1])

## What the variant shows on every peer (lives, points, a session clock), after every change.
@rpc("authority", "call_local", "reliable")
func _client_variant_state(state: Dictionary) -> void:
	variant.apply_state(state)
	_update_seats()
	hud.update_phase_banner()

## A private message of the variant to this player (the cards to pick from, say).
@rpc("authority", "reliable")
func _client_variant_event(event: String, data: Dictionary) -> void:
	variant.on_event(event, data)

## A player's answer to a variant event; the variant checks who sent it.
@rpc("any_peer", "reliable")
func _server_variant_action(action: String, data: Dictionary) -> void:
	if _is_server_authority():
		var sender: int = multiplayer.get_remote_sender_id()
		variant.on_action(sender if sender != 0 else _local_peer_id(), action, data)

@rpc("authority", "call_local", "reliable")
func _broadcast_podium(players_summary: Array, winner_name: String) -> void:
	cassette_player.stop_playback(tr("PODIUM_TITLE"))
	match_over = true
	is_turn_transitioning = true
	hud.update_action_bar()
	# The podium used to be a scene child toggled with `visible`. Everything else in
	# this screen goes through the OverlayManager stack, so it now does too: that is
	# what gives it the modal dimmer, the ESC priority and the runtime theming a bare
	# scene child never had.
	var overlay: GameOverPodium = GameOverPodiumScene.instantiate() as GameOverPodium
	overlay.rematch_requested.connect(_on_rematch_requested)
	overlay.waiting_room_requested.connect(lifecycle.return_to_waiting_room)
	overlay.menu_requested.connect(_on_menu_pressed)
	OverlayManager.push_modal(overlay)
	overlay.setup(players_summary, winner_name, GameRules.active_mode.timeline_length)
	current_podium = overlay

func _on_rematch_requested() -> void:
	if _is_server_authority():
		if current_podium != null and is_instance_valid(current_podium):
			OverlayManager.pop_modal(current_podium)
			current_podium = null
		peer_timelines.clear()
		_initialize_game()

## The host's cassette expired: the end of either the listening or the betting window.
func _on_listening_timeout() -> void:
	# The end of the betting window is not a "time's up" for anyone.
	if cassette_player and cassette_player.is_playing and not is_challenging_phase:
		cassette_player.stop_playback(tr("GS_TIMEOUT"))
	if not _is_server_authority() or is_turn_transitioning:
		return
	if is_challenging_phase:
		_server_resolve_turn() # the betting window is over
	elif submitted_placement_slot >= 0:
		betting.server_start_betting() # out of time with a card down: it counts as final
	else:
		_server_resolve_turn() # nothing placed: TEMPO SCADUTO

## Naming the song: the RPC entry points of `NamingController` (one-line delegates, the wire
## protocol stays put). The pause is capped, the sender is checked there.
@rpc("any_peer", "reliable")
func _server_set_naming_pause(paused: bool) -> void:
	naming.server_set_pause(paused)

@rpc("authority", "call_local", "reliable")
func _client_naming_pause(paused: bool, time_left: float, naming_left: float) -> void:
	naming.client_pause(paused, time_left, naming_left)

@rpc("any_peer", "reliable")
func _server_claim_naming(peer_id: int, t: String, a: String, year: int = 0) -> void:
	naming.server_claim(peer_id, t, a, year)

func _on_menu_pressed() -> void:
	SoundManager.play_chip_clack()
	lifecycle.open_pause_menu()

func _on_overlay_modal_opened(modal: Node) -> void:
	if modal is ExitConfirmModal or modal is RemotePauseOverlay:
		if cassette_player and cassette_player.is_playing:
			was_cassette_playing_before_pause = true
			cassette_player.pause_playback(tr("PAUSE_TITLE"))
		else:
			was_cassette_playing_before_pause = false
			if AudioDirector.has_stream() and not AudioDirector.is_paused:
				AudioDirector.pause_stream()

		# Tell the other players the host paused (a no-op for clients and solo play)
		pause_sync.announce(true, NetworkManager.local_player_name)

func _on_overlay_modal_closed(modal: Node) -> void:
	if modal is SettingsModal:
		_sync_mystery_card_visibility()
	if modal is ExitConfirmModal or modal is RemotePauseOverlay:
		if was_cassette_playing_before_pause and cassette_player:
			cassette_player.resume_playback(tr("GS_IN_PLAYBACK"))
		elif AudioDirector.is_paused and not is_naming_paused:
			AudioDirector.resume_stream()
		was_cassette_playing_before_pause = false

		pause_sync.announce(false, "")

## The match was paused or resumed from the pause button (the protocol is `PauseSync`'s):
## stop or restart the audio the same way on every peer.
func _on_pause_changed(is_paused: bool, _by_name: String, _is_authority: bool) -> void:
	if is_paused:
		if cassette_player and cassette_player.is_playing:
			was_cassette_playing_before_pause = true
			cassette_player.pause_playback(tr("GAME_PAUSE_TITLE"))
		else:
			was_cassette_playing_before_pause = false
			if AudioDirector.has_stream() and not AudioDirector.is_paused:
				AudioDirector.pause_stream()
	else:
		# A title guess in progress keeps the turn frozen past the game pause.
		if cassette_player and not is_naming_paused:
			cassette_player.resume_playback(tr("GS_IN_PLAYBACK"))
		elif not cassette_player and AudioDirector.is_paused:
			AudioDirector.resume_stream()
		was_cassette_playing_before_pause = false

func _on_skip_pressed() -> void:
	var my_id: int = _local_peer_id()
	if my_id != active_peer_id or is_challenging_phase or is_turn_transitioning or submitted_placement_slot >= 0:
		return
	var tokens: int = peer_tokens.get(my_id, GameRules.active_mode.starting_tokens)
	if tokens < GameRules.active_mode.skip_cost:
		return

	SoundManager.play_chip_clack()
	is_turn_transitioning = true
	hud.update_action_bar()
	if _is_remote_client():
		rpc_id(1, "_server_handle_skip", my_id)
	else:
		_server_handle_skip(my_id)

@rpc("any_peer", "reliable")
func _server_handle_skip(peer_id: int) -> void:
	if _is_remote_client():
		return
	if peer_id != active_peer_id or not _sent_by(peer_id) or is_challenging_phase or submitted_placement_slot >= 0:
		return

	var tokens: int = peer_tokens.get(peer_id, GameRules.active_mode.starting_tokens)
	if tokens < GameRules.active_mode.skip_cost:
		return
	peer_tokens[peer_id] = max(0, tokens - GameRules.active_mode.skip_cost)
	if multiplayer.has_multiplayer_peer():
		rpc("_sync_tokens", peer_tokens)
	else:
		_sync_tokens(peer_tokens)

	# Through the variant: Scelta del Nemico deals a new choice instead of a random card.
	variant.start_turn()

func _on_trade_pressed() -> void:
	var my_id: int = _local_peer_id()
	if my_id != active_peer_id or is_challenging_phase or is_turn_transitioning or submitted_placement_slot >= 0:
		return
	var tokens: int = peer_tokens.get(my_id, GameRules.active_mode.starting_tokens)
	if tokens < GameRules.active_mode.trade_cost:
		return

	var my_cards: Array = peer_timelines.get(my_id, [])
	if my_cards.size() + 1 >= GameRules.active_mode.timeline_length:
		return

	SoundManager.play_chip_clack()
	is_turn_transitioning = true
	hud.update_action_bar()
	if _is_remote_client():
		rpc_id(1, "_server_handle_trade", my_id)
	else:
		_server_handle_trade(my_id)

@rpc("any_peer", "reliable")
func _server_handle_trade(peer_id: int) -> void:
	if _is_remote_client():
		return
	if peer_id != active_peer_id or not _sent_by(peer_id) or is_challenging_phase or submitted_placement_slot >= 0:
		return
	if not variant.allows_trade():
		return

	var tokens: int = peer_tokens.get(peer_id, GameRules.active_mode.starting_tokens)
	if tokens < GameRules.active_mode.trade_cost:
		return

	var my_cards: Array = peer_timelines.get(peer_id, [])
	if my_cards.size() + 1 >= GameRules.active_mode.timeline_length:
		return

	peer_tokens[peer_id] = max(0, tokens - GameRules.active_mode.trade_cost)
	if multiplayer.has_multiplayer_peer():
		rpc("_sync_tokens", peer_tokens)
	else:
		_sync_tokens(peer_tokens)

	var correct_slot: int = GameRules.find_correct_index(my_cards, server_live_card.year)
	variant.on_verdict(true, peer_id)

	if multiplayer.has_multiplayer_peer():
		rpc("_broadcast_verdict", true, server_live_card.to_dict(), correct_slot, peer_id, false, peer_tokens, false)
	else:
		_broadcast_verdict(true, server_live_card.to_dict(), correct_slot, peer_id, false, peer_tokens, false)
