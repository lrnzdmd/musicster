extends Node

# Phase 0 two-account probe (App ID 480). Run with no argument = host: creates a friends-only
# lobby, opens the invite dialog and copies the lobby id. A friend with this build already
# running accepts the invite, or launches `Spike.exe +connect_lobby <id>`.
# Once connected: RPCs both ways on channel 0, then 1 MiB in 64 KiB chunks on channel 3
# (TrackRelay's shape) to measure relay throughput, once as a burst and once paced.
# Everything goes to spike_log.txt next to the exe, each line stamped with its tick.

const CHUNK: int = 64 * 1024
const TOTAL: int = 1024 * 1024
const PACE_MS: int = 50

var _log_file: FileAccess
var _label: Label
var _lobby_id: int = 0
var _rx_bytes: int = 0
var _rx_start: int = 0

func _ready() -> void:
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(_label)
	# Appended, not overwritten: a guest who relaunches with +connect_lobby keeps the first run's lines.
	var log_path: String = OS.get_executable_path().get_base_dir().path_join("spike_log.txt")
	_log_file = FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
	if _log_file:
		_log_file.seek_end()
		_log_file.store_line("--- run %s ---" % Time.get_datetime_string_from_system())
	var res: Dictionary = Steam.steamInitEx(480, true)
	_log("steamInitEx %s persona=%s steam_id=%d" % [res, Steam.getPersonaName(), Steam.getSteamID()])
	if int(res.get("status", -1)) != 0:
		return
	Steam.join_requested.connect(_on_join_requested)
	Steam.lobby_joined.connect(_on_lobby_joined)
	Steam.lobby_created.connect(_on_lobby_created)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _log("peer_disconnected %d (received %d bytes of the current pass)" % [id, _rx_bytes]))
	multiplayer.connected_to_server.connect(func() -> void: _log("connected_to_server, my id=%d" % multiplayer.get_unique_id()))
	multiplayer.connection_failed.connect(func() -> void: _log("connection_failed"))
	var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	var at: int = args.find("+connect_lobby")
	if at >= 0 and at + 1 < args.size():
		_join(int(args[at + 1]))
	else:
		_log("HOST: creating friends-only lobby")
		Steam.createLobby(Steam.LOBBY_TYPE_FRIENDS_ONLY, 8)

func _on_lobby_created(result: int, id: int) -> void:
	_lobby_id = id
	Steam.setLobbyData(id, "game", "musicster_spike")
	var peer := SteamMultiplayerPeer.new()
	_log("lobby_created result=%d id=%d host_with_lobby err=%d" % [result, id, peer.host_with_lobby(id)])
	multiplayer.multiplayer_peer = peer
	DisplayServer.clipboard_set(str(id))
	_log("Lobby id copied to clipboard. Friend: accept the invite, or run  Spike.exe +connect_lobby %d" % id)
	Steam.activateGameOverlayInviteDialog(id)

func _on_join_requested(lobby_id: int, friend_id: int) -> void:
	_log("join_requested lobby=%d from=%d (overlay invite while running)" % [lobby_id, friend_id])
	_join(lobby_id)

func _join(lobby_id: int) -> void:
	# Started without arguments, this copy hosts a lobby of its own: drop it before joining,
	# or the guest would keep a server peer and never connect.
	if multiplayer.multiplayer_peer is SteamMultiplayerPeer:
		_log("leaving own lobby %d to join %d" % [_lobby_id, lobby_id])
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
		Steam.leaveLobby(_lobby_id)
	_lobby_id = lobby_id
	_log("CLIENT: joining lobby %d" % lobby_id)
	Steam.joinLobby(lobby_id)

func _on_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	_log("lobby_joined id=%d response=%d owner=%d" % [lobby_id, response, Steam.getLobbyOwner(lobby_id)])
	if Steam.getLobbyOwner(lobby_id) == Steam.getSteamID():
		return # the host also gets this for its own lobby
	var peer := SteamMultiplayerPeer.new()
	_log("connect_to_lobby err=%d" % peer.connect_to_lobby(lobby_id))
	multiplayer.multiplayer_peer = peer

func _on_peer_connected(id: int) -> void:
	var peer := multiplayer.multiplayer_peer as SteamMultiplayerPeer
	_log("peer_connected id=%d steam_id=%d (I am %d)" % [id, peer.get_steam_id_for_peer_id(id), multiplayer.get_unique_id()])
	_ping.rpc_id(id, Time.get_ticks_msec(), multiplayer.get_unique_id())
	if multiplayer.is_server():
		await get_tree().create_timer(1.0).timeout
		# Pass 1 queues every chunk in one frame, as TrackRelay does today; pass 2 sends one
		# chunk every PACE_MS, to tell a send-buffer limit apart from the relay's bandwidth.
		await _send_pass(id, 1, 0)
		await get_tree().create_timer(10.0).timeout
		await _send_pass(id, 2, PACE_MS)
		_log("both passes sent; keep both windows open until the guest logs pass 2")

func _send_pass(id: int, pass_no: int, pace_ms: int) -> void:
	var data := PackedByteArray()
	data.resize(CHUNK)
	data.fill(7)
	_log("pass %d: sending %d bytes on channel 3 in %d-byte chunks, %d ms apart" % [pass_no, TOTAL, CHUNK, pace_ms])
	for offset in range(0, TOTAL, CHUNK):
		if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED or not (id in multiplayer.get_peers()):
			_log("pass %d: peer gone at offset %d" % [pass_no, offset])
			return
		var err: Error = rpc_id(id, &"_chunk", pass_no, offset, data)
		if err != OK:
			_log("pass %d: rpc_id err=%d at offset %d" % [pass_no, err, offset])
		if pace_ms > 0:
			await get_tree().create_timer(pace_ms / 1000.0).timeout
	_log("pass %d: all chunks queued" % pass_no)

@rpc("any_peer", "call_remote", "reliable")
func _ping(sent_at: int, from_id: int) -> void:
	_log("ping from %d (sender id %d)" % [from_id, multiplayer.get_remote_sender_id()])
	_pong.rpc_id(multiplayer.get_remote_sender_id(), sent_at)

@rpc("any_peer", "call_remote", "reliable")
func _pong(sent_at: int) -> void:
	_log("RTT %d ms" % (Time.get_ticks_msec() - sent_at))

@rpc("authority", "call_remote", "reliable", 3)
func _chunk(pass_no: int, offset: int, data: PackedByteArray) -> void:
	if offset == 0:
		_rx_start = Time.get_ticks_msec()
		_rx_bytes = 0
	_rx_bytes += data.size()
	_log("pass %d: chunk at %d, %d bytes so far" % [pass_no, offset, _rx_bytes])
	if _rx_bytes >= TOTAL:
		var ms: int = max(1, Time.get_ticks_msec() - _rx_start)
		_log("pass %d channel 3: %d bytes in %d ms = %.0f KB/s" % [pass_no, _rx_bytes, ms, _rx_bytes / 1024.0 / (ms / 1000.0)])

func _log(text: String) -> void:
	text = "[%7d ms] %s" % [Time.get_ticks_msec(), text]
	print(text)
	_label.text += text + "\n"
	if _log_file:
		_log_file.store_line(text)
		_log_file.flush()

func _exit_tree() -> void:
	if _lobby_id != 0:
		Steam.leaveLobby(_lobby_id)
	Steam.steamShutdown()
