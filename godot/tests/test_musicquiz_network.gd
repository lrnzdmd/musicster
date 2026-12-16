extends Node

## Run two instances with -- --quiz-host / --quiz-client, respectively.
## Uses real ENet RPCs on loopback; never contacts a router or external service.
var scene: MusicQuizScene = null
var elapsed: float = 0.0
var acted_turn: int = 0
var preview_requested_turn: int = 0
var advanced: bool = false
var finishing: bool = false

func _ready() -> void:
	GameRules.set_mode(GameRules.GameModeType.MUSICQUIZ)
	GameRules.active_mode.timeline_length = 100
	GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
	NetworkManager.local_player_name = "Network test"
	if OS.get_cmdline_user_args().has("--quiz-host"):
		var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		if peer.create_server(17779, 2) != OK:
			get_tree().quit(1)
			return
		NetworkManager.peer = peer
		NetworkManager.is_host = true
		NetworkManager.room_code = "TEST"
		NetworkManager.players = {1: {"name": "Host"}}
		multiplayer.multiplayer_peer = peer
		NetworkManager.roster_updated.connect(_roster_changed)
	else:
		if NetworkManager.join_room("127.0.0.1", 17779, "TEST") != OK:
			get_tree().quit(1)

func _roster_changed(roster: Dictionary) -> void:
	if scene != null or roster.size() != 2:
		return
	for peer: int in roster:
		if peer != 1:
			_install_scene()
			_client_install.rpc_id(peer, roster)
			return

@rpc("authority", "reliable")
func _client_install(roster: Dictionary) -> void:
	NetworkManager.players = roster
	_install_scene()

func _install_scene() -> void:
	scene = load("res://scenes/app/MusicQuizScene.tscn").instantiate() as MusicQuizScene
	add_child(scene)

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > 15.0:
		print("[FAIL] ENet test timed out")
		get_tree().quit(1)
	if scene == null or finishing:
		return
	if multiplayer.is_server() and scene.phase == MusicQuizMatch.PROPOSING:
		for card: Card in scene.match_state.options:
			card.url = ""
	if scene.phase == MusicQuizMatch.PROPOSING and scene.active_peer == multiplayer.get_unique_id() and acted_turn != scene.turn:
		if preview_requested_turn != scene.turn:
			preview_requested_turn = scene.turn
			scene._request_preview(0)
		elif scene.preview_index == 0:
			acted_turn = scene.turn
			print("[ok] chooser received private preview before committing")
			scene._request_choice(0)
	# A guess waits for the track to play (the tape's lead-in refuses it).
	elif scene.phase == MusicQuizMatch.GUESSING and scene.active_peer != multiplayer.get_unique_id() and acted_turn != scene.turn and not scene.tape_drop.is_holding():
		acted_turn = scene.turn
		if (not multiplayer.is_server() and scene.match_state != null) or scene.options_row.get_child_count() != 5:
			print("[FAIL] client received authority state or missing options")
			get_tree().quit(1)
			return
		# Forged choice from the opponent and out-of-range guess must be rejected.
		if not multiplayer.is_server():
			scene._server_choose.rpc_id(1, 1, scene.turn)
			scene._server_preview.rpc_id(1, 0, scene.turn)
			scene._server_guess.rpc_id(1, 5, scene.turn)
		scene._request_guess(0)
	elif scene.phase == MusicQuizMatch.REVEAL and scene.turn == 1 and multiplayer.is_server() and not advanced:
		advanced = true
		scene._continue_turn()
	elif scene.phase == MusicQuizMatch.REVEAL and scene.turn == 2:
		finishing = true
		_finish()

func _finish() -> void:
	scene.match_over = true
	var guest: int = multiplayer.get_peers()[0] if multiplayer.is_server() else multiplayer.get_unique_id()
	# A duel: each guessed the other's pick at once, so 2 points plus the host-timed speed bonus.
	var mode: MusicQuizGameMode = scene._mode()
	var expected: int = mode.points_all_or_none + mode.speed_bonus_points
	var valid: bool = scene.scores.get(guest, 0) == expected and scene.scores.get(1, -1) == expected
	print("[ok] ENet host/client choice, secret state and scoring" if valid else "[FAIL] ENet scoring mismatch")
	await get_tree().create_timer(0.5).timeout
	scene.on_exit()
	scene.queue_free()
	scene = null
	NetworkManager.disconnect_session()
	await get_tree().process_frame
	get_tree().quit(0 if valid else 1)
