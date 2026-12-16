class_name EnemyChoiceVariant
extends ClassicVariant

## *Scelta del Nemico* on the Classic table: before each turn the player after the active one
## picks, from a few cards only they can see, the card the active player must place.
##
## The host deals the candidates to the chooser alone (an event), takes their pick back (an
## action), moves the picked card to the top of the deck and starts the turn. Everybody else
## learns only who is choosing for whom, until the verdict: then every peer is told which other
## cards were offered (title, artist, year), so the table sees how cruel the pick was. Those
## cards go to the bottom of the deck at the pick, so the next chooser gets fresh ones and a
## revealed card comes back only once the rest of the deck is used up.
##
## A bot chooser picks the candidate hardest for the target's timeline (`hardest_index`).

const PICK_MODAL: PackedScene = preload("res://scenes/overlays/EnemyPickModal.tscn")

## The player picking this turn's card (0 = nobody), and whether the pick is still open.
var chooser: int = 0
var choosing: bool = false
## Server: the active player of the turn being prepared.
var _for_peer: int = 0
## Server: invalidates the timeout of a pick already made.
var _pick_token: int = 0
var _modal: EnemyPickModal = null
## Server: the candidates of this turn that were not picked (card dicts), kept for the verdict.
var _offered: Array = []
## Every peer, from the verdict to the next pick: the other candidates, shown in the verdict.
var revealed: Array = []


func _rules() -> EnemyChoiceGameMode:
	return GameRules.active_mode as EnemyChoiceGameMode


## Server: deal the candidates to the chooser, then wait for the pick (or the clock).
func start_turn() -> void:
	var order: Array = scene.peer_order
	var count: int = mini(_rules().candidates, scene.current_deck.cards.size() - scene.current_deck_index)
	if order.size() < 2 or count < 1:
		scene._server_start_turn()
		return
	_for_peer = order[scene.current_turn_seat]
	chooser = order[(scene.current_turn_seat + 1) % order.size()]
	choosing = true
	_pick_token += 1
	_offered.clear()
	revealed.clear()
	broadcast_state()
	var cards: Array[Dictionary] = []
	for offset: int in count:
		cards.append(scene.current_deck.cards[scene.current_deck_index + offset].to_dict())
	send_event(chooser, "pick", {"cards": cards, "for": _for_peer, "seconds": _rules().choose_seconds})
	var token: int = _pick_token
	var wait: float = (scene.bot_players[chooser] as BotPlayer).get_think_time() * 0.5 if scene.bot_players.has(chooser) else _rules().choose_seconds
	scene.get_tree().create_timer(minf(wait, _rules().choose_seconds)).timeout.connect(func() -> void:
		if is_instance_valid(scene) and token == _pick_token and choosing:
			# A bot picks with intent; a human who let the clock run out gets a random card.
			_pick(hardest_index(count) if scene.bot_players.has(chooser) else randi_range(0, count - 1))
	)


## Server: the candidate among the first `count` of the draw pile that is hardest to place on the
## target's timeline: the one whose year is closest to a card already there. A year equal to a
## card's counts against the next nearest one, since the same-year rule makes either side right.
## Ties are broken at random.
func hardest_index(count: int) -> int:
	var board: Array = scene.peer_timelines.get(_for_peer, [])
	var best: Array[int] = []
	var best_gap: int = 1 << 30
	for offset: int in count:
		var year: int = scene.current_deck.cards[scene.current_deck_index + offset].year
		var gap: int = 1 << 29
		for placed: PlacedCard in board:
			if placed.year != year:
				gap = mini(gap, absi(placed.year - year))
		if gap < best_gap:
			best_gap = gap
			best = [offset]
		elif gap == best_gap:
			best.append(offset)
	return best.pick_random() if not best.is_empty() else 0


func on_action(sender: int, action: String, data: Dictionary) -> void:
	if action == "pick" and choosing and sender == chooser:
		_pick(int(data.get("index", 0)))


## Server: the picked candidate goes to the top of the deck and the turn starts with it; the
## others go to the bottom, remembered for the verdict.
func _pick(index: int) -> void:
	var count: int = mini(_rules().candidates, scene.current_deck.cards.size() - scene.current_deck_index)
	index = clampi(index, 0, count - 1)
	choosing = false
	_pick_token += 1
	var deck: Array[Card] = scene.current_deck.cards
	var top: int = scene.current_deck_index
	var picked: Card = deck[top + index]
	deck[top + index] = deck[top]
	deck[top] = picked
	_offered.clear()
	for step: int in count - 1:
		var other: Card = deck.pop_at(top + 1)
		_offered.append(other.to_dict())
		deck.append(other)
	broadcast_state()
	scene._server_start_turn()


## Client: the chooser's private event opens the picker.
func on_event(event: String, data: Dictionary) -> void:
	if event != "pick":
		return
	_close_modal()
	_modal = PICK_MODAL.instantiate() as EnemyPickModal
	OverlayManager.push_modal(_modal)
	_modal.setup(data.get("cards", []), scene._name_of(int(data.get("for", 0))), float(data.get("seconds", 15.0)))
	_modal.picked.connect(func(index: int) -> void: send_action("pick", {"index": index}))


func _close_modal() -> void:
	if is_instance_valid(_modal) and _modal.is_inside_tree():
		_modal.stop_preview()
		OverlayManager.pop_modal(_modal)
	_modal = null


## Server: a leaver while the pick is open. The chooser or the target leaving voids the pick and
## deals a new one (the target's seat, or the next one if the target left); anybody else leaving
## only shifts the seats, and the pick goes on for the same target.
func player_left(peer: int, seat: int) -> bool:
	if not choosing:
		return false
	if peer == chooser or peer == _for_peer:
		_pick_token += 1
		choosing = false
		broadcast_state()
		scene.current_turn_seat = seat % scene.peer_order.size() if peer == _for_peer else scene.peer_order.find(_for_peer)
		start_turn()
		return true
	scene.current_turn_seat = scene.peer_order.find(_for_peer)
	return true


## The chooser knows the card: they cannot bet on it.
func can_bet(pid: int) -> bool:
	return pid != chooser


## A wrong placement pays the chooser. The cards the chooser did not give are told to every peer
## now, before the verdict is sent, so its banner can show how cruel the pick was.
func on_verdict(is_valid: bool, winner_peer: int) -> void:
	revealed = _offered.duplicate(true)
	broadcast_state()
	if (is_valid and winner_peer == scene.active_peer_id) or _rules().chooser_reward_tokens <= 0:
		return
	var tokens: int = int(scene.peer_tokens.get(chooser, 0))
	scene.peer_tokens[chooser] = mini(tokens + _rules().chooser_reward_tokens, GameRules.active_mode.max_tokens)


## The verdict names the years the chooser kept back ("ALTRE: 1984 · 2003").
func decorate_verdict(banner: Array, _card: Dictionary) -> Array:
	if revealed.is_empty():
		return banner
	var years: PackedStringArray = []
	for card: Dictionary in revealed:
		years.append(str(int(card.get("year", 0))))
	return [banner[0], "%s  ·  %s" % [banner[1], scene.tr("EC_VERDICT_OTHERS") % " · ".join(years)]]


func banner_state() -> Array:
	if not choosing:
		return []
	var me: int = scene._local_peer_id()
	var target: String = scene._name_of(_for_peer).to_upper()
	if me == chooser:
		return [scene.tr("EC_PB_YOU_CHOOSE") % target, scene.tr("EC_PB_YOU_CHOOSE_SUB"), PhaseBanner.Accent.PURPLE]
	if me == _for_peer:
		return [scene.tr("EC_PB_CHOOSING_FOR_YOU") % scene._name_of(chooser).to_upper(), scene.tr("EC_PB_CHOOSING_SUB"), PhaseBanner.Accent.PURPLE]
	return [scene.tr("EC_PB_CHOOSING") % [scene._name_of(chooser).to_upper(), target], scene.tr("EC_PB_CHOOSING_SUB"), PhaseBanner.Accent.PURPLE]


func decorate_seat(model: SeatModel) -> void:
	if model.peer != chooser or chooser == 0:
		return
	if choosing:
		model.set_status_pair([PlayerSeat.Status.GUESSING, scene.tr("EC_SEAT_CHOOSING")])
	elif model.status == PlayerSeat.Status.IDLE or model.status == PlayerSeat.Status.CAN_BET:
		model.set_status_pair([PlayerSeat.Status.IDLE, scene.tr("EC_SEAT_CHOSE")])


func state() -> Dictionary:
	return {"chooser": chooser, "choosing": choosing, "for": _for_peer, "revealed": revealed}


func apply_state(new_state: Dictionary) -> void:
	chooser = int(new_state.get("chooser", 0))
	choosing = bool(new_state.get("choosing", false))
	_for_peer = int(new_state.get("for", 0))
	revealed = (new_state.get("revealed", []) as Array).duplicate(true)
	if choosing:
		# Nothing to place, skip or buy until the card is picked: the table waits like it does
		# between two turns (the next turn's start lifts it).
		scene.is_turn_transitioning = true
		scene.hud.update_action_bar()
	else:
		_close_modal()
