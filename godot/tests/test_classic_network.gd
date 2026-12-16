extends Node

## Two real ENet processes on loopback 17782: --classic-host / --classic-client.
## Plays the first turn of a Classic match across the network, which no other suite does:
##   1. the host (active player) places a card and reveals it   -> both peers see the placement
##   2. the guest bets on the free slot                          -> both peers see one bet and one token less
##   3. the guest withdraws the bet                              -> both see no bet, the token is back
##   4. the guest bets again and confirms                        -> the window closes and the verdict plays
## Every step goes through the RPC entry points of `GameScene`, which delegate to
## `BettingController`, so this is the test that the delegation keeps the protocol intact.
## The harness-only RPCs below carry test sequencing, never a game payload.

const PORT: int = 17782
const TIMEOUT_SEC: float = 90.0

var gs: GameScene
var is_host: bool = false
var elapsed: float = 0.0
var failures: int = 0
var finishing: bool = false
var guest_ready: bool = false
var started: bool = false
var step: int = 0
## The guest's peer id (ENet hands clients random ids), known to the host.
var guest_id: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _wait_until(pred: Callable, timeout: float) -> bool:
	var waited: float = 0.0
	while waited < timeout:
		if pred.call():
			return true
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	return pred.call()


func _ready() -> void:
	is_host = OS.get_cmdline_user_args().has("--classic-host")
	# The podium is a modal: when a slow run reaches it, it needs somewhere to go, as Main's
	# overlay layer would be (without one its setup ran outside the tree and crashed).
	var container: Control = Control.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	OverlayManager.modal_container = container
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	NetworkManager.local_player_name = "Host" if is_host else "Guest"
	NetworkManager.roster_updated.connect(_roster_changed)
	if is_host:
		GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
		var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		if peer.create_server(PORT, 2) != OK:
			get_tree().quit(1)
			return
		NetworkManager.peer = peer
		NetworkManager.is_host = true
		NetworkManager.room_code = "TEST"
		NetworkManager.players = {1: {"name": "Host"}}
		multiplayer.multiplayer_peer = peer
	elif NetworkManager.join_room("127.0.0.1", PORT, "TEST") != OK:
		get_tree().quit(1)


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > TIMEOUT_SEC and not finishing:
		finishing = true
		print("[FAIL] ENet test timed out at step ", step)
		get_tree().quit(1)


func _roster_changed(roster: Dictionary) -> void:
	# The guest builds its scene first; only then does the host build its own, whose first
	# RPCs (the boards, the tokens) would otherwise reach a peer that has no scene yet.
	if started or is_host or roster.size() != 2:
		return
	started = true
	_install_scene()
	_guest_has_scene.rpc_id(1)


@rpc("any_peer", "reliable")
func _guest_has_scene() -> void:
	if is_host and not guest_ready:
		guest_ready = true
		guest_id = multiplayer.get_remote_sender_id()
		_install_scene()
		_run_host()


func _install_scene() -> void:
	gs = (load("res://scenes/app/GameScene.tscn") as PackedScene).instantiate() as GameScene
	gs.name = "GameScene"
	add_child(gs)


## Harness: the host tells the guest which step to run.
@rpc("authority", "reliable")
func _guest_step(which: int) -> void:
	step = which
	match which:
		1:
			_guest_bet()
		2:
			_guest_withdraw()
		3:
			_guest_bet_and_confirm()
		4:
			gs.rpc_id(1, "_server_confirm_reveal", 1)


func _both_have(pred: Callable, timeout: float, label: String) -> bool:
	# Checks the local side; the other process checks its own side the same way.
	var ok: bool = await _wait_until(pred, timeout)
	check(ok, label)
	return ok


# --- host -----------------------------------------------------------------------------------

func _run_host() -> void:
	step = 0
	var up: bool = await _both_have(func() -> bool: return gs.has_turn_started and gs.active_peer_id == 1, 40.0, "host: the first turn started, the host is active")
	if not up:
		return _finish()
	await get_tree().create_timer(1.0).timeout
	gs._on_slot_chosen(0)
	var placed: bool = await _both_have(func() -> bool: return gs.submitted_placement_slot == 0 and not gs.stage_flight.is_flying, 8.0, "host: the card is placed on slot 0")
	if not placed:
		return _finish()
	gs._request_reveal()
	var betting: bool = await _both_have(func() -> bool: return gs.is_challenging_phase, 8.0, "host: the betting window is open")
	if not betting:
		return _finish()

	var tokens_before: int = int(gs.peer_tokens.get(guest_id, -1))
	_guest_step.rpc_id(guest_id, 1)
	await _both_have(func() -> bool: return gs.current_bets.size() == 1, 8.0, "host: the guest's bet reached the host")
	check(int(gs.peer_tokens.get(guest_id, -1)) == tokens_before - GameRules.active_mode.challenge_cost, "host: the bet cost the guest one token")
	check(int(gs.current_bets[0].get("peer_id", 0)) == guest_id and int(gs.current_bets[0].get("bet_index", -1)) == 1, "host: the bet is the guest's, on slot 1")

	_guest_step.rpc_id(guest_id, 2)
	await _both_have(func() -> bool: return gs.current_bets.is_empty(), 8.0, "host: the withdrawn bet is gone")
	check(int(gs.peer_tokens.get(guest_id, -1)) == tokens_before, "host: the withdrawal refunded the token")

	_guest_step.rpc_id(guest_id, 3)
	var verdict: bool = await _both_have(func() -> bool: return gs.is_verdict_revealing or gs.is_awaiting_continue or gs.is_verdict_shown, 15.0, "host: the confirmed bet closed the window and the verdict played")
	check(verdict and not gs.is_challenging_phase, "host: betting is over after the verdict")
	var awaiting: bool = await _wait_until(func() -> bool: return gs.is_awaiting_continue, 10.0)
	if awaiting:
		# The guest names the host in a CONTINUA it sends itself: only the real sender counts.
		_guest_step.rpc_id(guest_id, 4)
		await get_tree().create_timer(1.5).timeout
		check(gs.is_awaiting_continue, "host: a guest cannot confirm the reveal in the host's name")
	await get_tree().create_timer(1.5).timeout
	_finish()


# --- guest ----------------------------------------------------------------------------------

func _guest_bet() -> void:
	await _wait_until(func() -> bool: return gs.is_challenging_phase, 8.0)
	gs._on_slot_chosen(1)
	var ok: bool = await _both_have(func() -> bool: return gs.current_bets.size() == 1, 8.0, "guest: its own bet came back from the host")
	check(ok and int(gs.current_bets[0].get("peer_id", 0)) == gs._local_peer_id(), "guest: the bet carries the guest's peer id")


func _guest_withdraw() -> void:
	gs.betting.on_withdraw_pressed()
	await _both_have(func() -> bool: return gs.current_bets.is_empty(), 8.0, "guest: the withdrawal came back from the host")


func _guest_bet_and_confirm() -> void:
	gs._on_slot_chosen(1)
	await _wait_until(func() -> bool: return gs.current_bets.size() == 1, 8.0)
	check(gs.betting.can_confirm(), "guest: a bet that is down can be confirmed")
	gs.betting.on_confirm_pressed()
	await _both_have(func() -> bool: return gs.betting_confirmed.has(gs._local_peer_id()) or gs.is_verdict_revealing or gs.is_awaiting_continue or gs.is_verdict_shown, 8.0, "guest: the confirmation came back from the host")
	var verdict: bool = await _both_have(func() -> bool: return gs.is_verdict_revealing or gs.is_awaiting_continue or gs.is_verdict_shown, 15.0, "guest: the verdict reached the guest")
	if verdict:
		# Stays up for the host's spoofed-CONTINUA step (4).
		await _wait_until(func() -> bool: return step == 4, 12.0)
		await get_tree().create_timer(2.5).timeout
	_finish()


func _finish() -> void:
	if finishing:
		return
	finishing = true
	print("CLASSIC NETWORK RESULT (%s): %s" % ["host" if is_host else "guest", "OK" if failures == 0 else "FAILURES=%d" % failures])
	await get_tree().create_timer(0.8).timeout
	NetworkManager.disconnect_session()
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
