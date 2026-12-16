class_name ClassicVariant
extends RefCounted

## How a mode played on the Classic table differs from Classic (docs/GAME_DESIGN_PROPOSALS.md
## §1.4-1.8, §1.10): *Sopravvivenza*, *Timeline Condivisa*, *Contro il Tempo*, *Scelta del
## Nemico*, *A Squadre*, *Musicster PRO* and *EXPERT*. This base class IS Classic: every hook does what `GameScene` always did,
## so the Classic mode runs through it unchanged.
##
## `GameScene` owns the turn flow and calls these hooks at a few fixed points; a variant changes
## only what its rules change. A variant is made by its mode (`ClassicGameMode.make_variant()`).
## What a variant must show on every peer (lives, points, a session clock) travels in `state()`,
## sent by `GameScene._client_variant_state`; private messages to one player go through
## `GameScene._client_variant_event`, and a player's answer back through
## `GameScene._server_variant_action`.

var scene: GameScene


func setup(p_scene: GameScene) -> void:
	scene = p_scene


func _mode() -> ClassicGameMode:
	return GameRules.active_mode as ClassicGameMode


# --- Boards ------------------------------------------------------------------------------------

## Server, before the first turn: the anchor cards of each player (peer -> card dicts). A variant
## that shares boards gives the anchors to one owner per board.
func anchor_boards(boards: Dictionary) -> Dictionary:
	return boards


## Every peer, once the anchors are on the boards. A variant that shares boards makes the players
## of one board point at the same array here.
func boards_synced() -> void:
	pass


# --- Turn flow ---------------------------------------------------------------------------------

## Server: the next turn begins (a variant may run a step of its own first).
func start_turn() -> void:
	scene._server_start_turn()


## Server: the verdict was confirmed. The match ends or the next seat plays.
func continue_after_reveal() -> void:
	# A variant can end the match on its own (a session clock): nothing left to continue.
	if scene.match_over:
		return
	if is_over():
		scene._server_end_game()
		return
	advance_seat()
	start_turn()


func is_over() -> bool:
	for pid: int in scene.peer_timelines.keys():
		if (scene.peer_timelines[pid] as Array).size() >= GameRules.active_mode.timeline_length:
			return true
	return false


func advance_seat() -> void:
	scene.current_turn_seat = (scene.current_turn_seat + 1) % scene.peer_order.size()


## Server: the verdict is decided, before it is sent. `winner_peer` keeps the card (the active
## player, a thief, or nobody when `is_valid` is false).
func on_verdict(_is_valid: bool, _winner_peer: int) -> void:
	pass


## Server: `peer` left the table and is already out of `peer_order` (it sat at `seat`). True when
## the variant settled the turn itself; false lets `GameScene._player_left` do what Classic does.
func player_left(_peer: int, _seat: int) -> bool:
	return false


## True when SCAMBIA (buy the card for tokens) means something in this variant.
func allows_trade() -> bool:
	return true


## False: the next turn starts as soon as the verdict has played, without CONTINUA.
func awaits_continue() -> bool:
	return true


## Every peer, while the verdict banner is composed: [title, subtitle] to show instead of
## `banner` (the same pair, by default). `card` is the revealed card's dictionary.
func decorate_verdict(banner: Array, _card: Dictionary) -> Array:
	return banner


## Every peer, at the reveal: who got the card, for the end-of-match recap. Classic: the active
## player was right or wrong, a thief stole it, the active player may have named it as well.
func record_reveal(recap: MatchRecap, card: Card, is_valid: bool, winner_peer: int, naming_reward: bool) -> void:
	if recap == null:
		return
	var active: int = scene.active_peer_id
	var results: Array = [MatchRecap.result(active, MatchRecap.Kind.RIGHT if is_valid and winner_peer == active else MatchRecap.Kind.WRONG)]
	if is_valid and winner_peer != active:
		results.append(MatchRecap.result(winner_peer, MatchRecap.Kind.STOLE))
	if naming_reward:
		results.append(MatchRecap.result(active, MatchRecap.Kind.NAMED))
	recap.record(card, results)


# --- Naming the song ---------------------------------------------------------------------------

## True when naming the song is what keeps a right placement (PRO, EXPERT), not a token bonus.
func naming_required() -> bool:
	return false


## True when the naming dialog asks for the exact year as well (EXPERT).
func naming_asks_year() -> bool:
	return false


## Server, at the verdict: whether the active player keeps the card, from whether the placement
## was right and which parts of the claim were (`NamingController.server_judge`). Classic: the
## placement alone decides.
func keeps_card(placed_right: bool, _named: Dictionary) -> bool:
	return placed_right


# --- Betting -----------------------------------------------------------------------------------

func betting_enabled() -> bool:
	return true


func can_bet(_pid: int) -> bool:
	return true


## True: a right bet on a wrong placement steals the card (Classic). False: the card is discarded
## anyway and the variant scores the bet itself in `on_verdict` (Timeline Condivisa).
func bets_steal() -> bool:
	return true


## The banner's line for `pid` while the bets are open, or "" for Classic's own lines.
func betting_subtitle(_pid: int) -> String:
	return ""


# --- Every frame, HUD --------------------------------------------------------------------------

func process(_delta: float) -> void:
	pass


## [TurnClock.Mode, caption, seconds, max seconds] to show instead of the turn clock, or [].
func clock_state() -> Array:
	return []


## [title, subtitle, accent] for the banner instead of the turn's own, or [].
func banner_state() -> Array:
	return []


## Adds what the variant shows on a seat (lives, points, a team).
func decorate_seat(_model: SeatModel) -> void:
	pass


# --- State, events, actions --------------------------------------------------------------------

## What every peer must know, sent after every change.
func state() -> Dictionary:
	return {}


func apply_state(_state: Dictionary) -> void:
	pass


## Server: sends `state()` to every peer.
func broadcast_state() -> void:
	if scene.multiplayer.has_multiplayer_peer():
		scene.rpc("_client_variant_state", state())
	else:
		scene._client_variant_state(state())


## Server: sends an event to one peer (the host handles its own locally, bots none).
func send_event(peer: int, event: String, data: Dictionary) -> void:
	if peer == scene._local_peer_id():
		on_event(event, data)
	elif scene.multiplayer.has_multiplayer_peer() and not scene.bot_players.has(peer):
		scene.rpc_id(peer, "_client_variant_event", event, data)


## Client: a private event from the host.
func on_event(_event: String, _data: Dictionary) -> void:
	pass


## Server: a player's answer to an event.
func on_action(_sender: int, _action: String, _data: Dictionary) -> void:
	pass


## Client: sends an answer to the host.
func send_action(action: String, data: Dictionary) -> void:
	if scene._is_remote_client():
		scene.rpc_id(1, "_server_variant_action", action, data)
	else:
		scene._server_variant_action(action, data)


# --- End of the match --------------------------------------------------------------------------

## [entries, winner name] from summary entries that carry a "score": the highest wins, a tie
## names everybody on top.
func ranked(entries: Array) -> Array:
	var best: int = -1
	for entry: Dictionary in entries:
		best = maxi(best, int(entry["score"]))
	var winners: PackedStringArray = []
	for entry: Dictionary in entries:
		if int(entry["score"]) == best:
			winners.append(str(entry["name"]))
	return [entries, ", ".join(winners) if not winners.is_empty() else scene.tr("GS_NOBODY")]


## [players summary, winner name] for the podium. Classic: most cards wins; a tie (an exhausted
## deck) names everybody on top instead of handing it to the first seat.
func summary() -> Array:
	var players_summary: Array = []
	for pid: int in scene.peer_order:
		var cards: int = (scene.peer_timelines[pid] as Array).size() if scene.peer_timelines.has(pid) else 0
		players_summary.append({"id": pid, "name": scene._name_of(pid), "score": cards, "tokens": scene.peer_tokens.get(pid, GameRules.active_mode.starting_tokens)})
	return ranked(players_summary)
