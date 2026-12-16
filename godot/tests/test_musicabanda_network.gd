extends Node

## Two real ENet processes on loopback 17780. --banda-host / --banda-client;
## add --banda-hardcore to both for the private draft/twenty-second timeout test.
## The harness-only answer RPC supplies test input, never a production payload.
var scene: MusicabandaScene
var elapsed: float = 0.0
var stage: int = 0
var guest: int = 0
var answer_index: int = -1
var answer_artist: String = ""
var answer_title: String = ""
var hardcore: bool = false
var fixture_path: String = "user://banda_network_%d.json" % OS.get_process_id()
var finishing: bool = false
var shared_pitch_heard: bool = false

func _ready() -> void:
	hardcore = OS.get_cmdline_user_args().has("--banda-hardcore")
	GameRules.set_mode(GameRules.GameModeType.MUSICABANDA_HARDCORE if hardcore else GameRules.GameModeType.MUSICABANDA)
	NetworkManager.local_player_name = "ENet tester"
	if OS.get_cmdline_user_args().has("--banda-host"):
		var cards: Array = []
		for index: int in range(18):
			cards.append({"artist": "Artist %d" % index, "title": "Song %d" % index, "year": 2000 + index, "url": ""})
		var file: FileAccess = FileAccess.open(fixture_path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"name": "ENet fixture", "cards": cards}))
		file.close()
		GameSession.selected_deck_path = fixture_path
		var port: int = 17783 if hardcore else 17780
		var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		if peer.create_server(port, 2) != OK:
			get_tree().quit(1)
			return
		NetworkManager.peer = peer
		NetworkManager.is_host = true
		NetworkManager.room_code = "TEST"
		NetworkManager.players = {1: {"name": "Host"}}
		multiplayer.multiplayer_peer = peer
		NetworkManager.roster_updated.connect(_roster_changed)
	else:
		var port: int = 17783 if hardcore else 17780
		if NetworkManager.join_room("127.0.0.1", port, "TEST") != OK:
			get_tree().quit(1)

func _roster_changed(roster: Dictionary) -> void:
	if scene != null or roster.size() != 2:
		return
	for peer: int in roster:
		if peer != 1:
			guest = peer
			_install()
			_client_install.rpc_id(peer, roster)

@rpc("authority", "reliable")
func _client_install(roster: Dictionary) -> void:
	NetworkManager.players = roster
	_install()

func _install() -> void:
	if multiplayer.is_server():
		GameSession.selected_deck_path = fixture_path
	scene = load("res://scenes/app/MusicabandaScene.tscn").instantiate() as MusicabandaScene
	add_child(scene)

@rpc("authority", "reliable")
func _client_test_answer(index: int, artist: String, title: String) -> void:
	answer_index = index
	answer_artist = artist
	answer_title = title

@rpc("any_peer", "reliable")
func _server_shared_pitch_heard() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == guest:
		shared_pitch_heard = true

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > 30.0:
		print("[FAIL] Musicabanda ENet timeout at stage ", stage)
		get_tree().quit(1)
	if scene == null or finishing or scene.turn == 0:
		return
	if multiplayer.is_server():
		if stage == 0 and scene.tokens.get(guest, 10) == (8 if hardcore else 6) and shared_pitch_heard:
			if not hardcore and (scene.options_row.get_child(0) as CardUI).title_lbl.modulate.a != 0.0:
				_client_done.rpc(false)
				return
			if not is_equal_approx(scene.audio.pitch_effect.pitch_scale, 1.6):
				_client_done.rpc(false)
				return
			stage = 1
			var card: Card = scene.state.options[scene.state.correct_index]
			if hardcore:
				scene._request_naming()
				scene.artist_input.text = card.artist
				scene.title_input.text = card.title
				scene._submit_text()
			else:
				scene._request_guess(scene.state.correct_index)
			scene._process(scene._mode().verdict_cooldown_seconds + 0.1)
			# The next track's tape drops first (the guest's readiness is still on the wire, so
			# the host waits out its longest wait); only then does the turn clock run out.
			for step: int in 40:
				if not scene.tape_drop.is_holding():
					break
				scene._process(0.25)
			scene._process(31.0)
			# The turn ran out: the open question is revealed (TEMPO SCADUTO), then turn 2 starts.
			if not (scene.resolving and scene._is_timeout_verdict()):
				_client_done.rpc(false)
				return
			scene._process(scene._verdict_cooldown_timer + 0.1)
			card = scene.state.options[scene.state.correct_index]
			_client_test_answer.rpc_id(guest, scene.state.correct_index, card.artist, card.title)
		elif stage == 1 and hardcore and scene.state.phase == "NAMING" and not scene.state.draft_title.is_empty():
			stage = 2
			var frozen: float = scene.state.seconds_left
			scene._process(20.1)
			if scene.state.seconds_left != frozen:
				_client_done.rpc(false)
				return
		if scene.turn == 2 and scene.scores.get(guest, 0) > 0:
			var expected: int = 3 if hardcore else 1
			_client_done.rpc(scene.scores[1] == expected and scene.scores[guest] == expected)
	else:
		if scene.turn == 1 and not shared_pitch_heard and scene.tokens.get(multiplayer.get_unique_id(), 10) == (8 if hardcore else 6):
			if not is_equal_approx(scene.audio.pitch_effect.pitch_scale, 1.6):
				print("[FAIL] opponent did not hear shared pitch effect")
				get_tree().quit(1)
				return
			shared_pitch_heard = true
			if not hardcore and (scene.options_row.get_child(0) as CardUI).title_lbl.modulate.a != 0.0:
				print("[FAIL] opponent did not see shared title mask")
				get_tree().quit(1)
				return
			_server_shared_pitch_heard.rpc_id(1)
		if scene.turn == 1 and stage == 0:
			stage = 1
			if not hardcore:
				scene._request_power("hide_titles")
			scene._request_power("pitch")
		elif scene.turn == 2 and stage == 1 and answer_index >= 0:
			if scene.state != null or scene.options_row.get_child_count() != (0 if hardcore else 6):
				print("[FAIL] invalid client projection")
				get_tree().quit(1)
				return
			stage = 2
			if hardcore:
				scene._request_naming()
			else:
				scene._request_guess(answer_index)
		elif hardcore and stage == 2 and scene.naming:
			stage = 3
			scene.artist_input.text = answer_artist
			scene.title_input.text = answer_title
			scene._sync_draft()

@rpc("authority", "call_local", "reliable")
func _client_done(valid: bool) -> void:
	if finishing:
		return
	valid = valid and scene.feedback.points_label.text == ("+3!" if hardcore else "+1!")
	finishing = true
	print("[ok] Musicabanda ENet power, projection, scoring and naming deadline" if valid else "[FAIL] Musicabanda ENet mismatch")
	await get_tree().create_timer(0.4).timeout
	scene.match_over = true
	scene.on_exit()
	scene.queue_free()
	scene = null
	await get_tree().process_frame
	NetworkManager.disconnect_session()
	if FileAccess.file_exists(fixture_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path))
	get_tree().quit(0 if valid else 1)
