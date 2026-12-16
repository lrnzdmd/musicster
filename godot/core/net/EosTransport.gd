class_name EosTransport
extends NetTransport

## The Epic Online Services (EOS) transport: the room is an EOS Lobby plus an
## `EOSGMultiplayerPeer`, relayed via Epic's P2P network so nobody opens a port.
##
## Every Musicster lobby is public: a browser lists open rooms, filtered by game
## and version, with an optional password. The lobby advertises the room
## (`build_lobby_data`); the host decides who enters (`NetworkManager._admission_refusal`).
##
## Neither EOS singletons nor EOSGMultiplayerPeer are referenced statically where
## missing: headless and in tests without EOS, only the pure functions run.

const GAME_ID: String = "musicster"
const SOCKET_NAME: String = "MusicsterSocket"
const DATA_KEYS: PackedStringArray = ["game", "version", "host", "mode", "deck", "players", "max", "locked", "joinable", "code"]
const LIST_RESULT_LIMIT: int = 50
const JOIN_TIMEOUT_SEC: float = 20.0

## A client peer was created after the lobby answered: the multiplayer API can use `peer` now.
signal peer_opened

var _lobby = null # HLobby instance
var _lobby_id: String = ""
var _is_hosting: bool = false
var _joining_lobby: String = ""
var _session: int = 0
var _room: Dictionary = {}
var joined_room_code: String = ""


# ---------------------------------------------------------
# Pure functions: lobby metadata, search filters, code lookup
# ---------------------------------------------------------

static func build_lobby_data(room: Dictionary, version: String) -> Dictionary:
	return {
		"game": GAME_ID,
		"version": version,
		"host": String(room.get("host", "")),
		"mode": String(room.get("mode", "")),
		"deck": String(room.get("deck", "")),
		"players": str(int(room.get("players", 1))),
		"max": str(int(room.get("max", 0))),
		"locked": "1" if bool(room.get("locked", false)) else "0",
		"joinable": "1" if bool(room.get("joinable", true)) else "0",
		"code": String(room.get("code", "")),
	}


static func parse_lobby_data(p_lobby_id: Variant, data: Dictionary) -> Dictionary:
	var lid: String = str(p_lobby_id).strip_edges()
	if lid.is_empty():
		return {}
	var game_val: String = String(data.get("game", ""))
	if not game_val.is_empty() and game_val != GAME_ID:
		return {}
	return {
		"lobby_id": lid,
		"host_name": String(data.get("host", "Host")),
		"mode": String(data.get("mode", "")),
		"deck": String(data.get("deck", "")),
		"players": maxi(1, String(data.get("players", "1")).to_int()),
		"max": maxi(1, String(data.get("max", "8")).to_int()),
		"locked": String(data.get("locked", "0")) == "1",
		"joinable": String(data.get("joinable", "1")) != "0",
		"code": String(data.get("code", "")),
		"is_friend": false,
	}


static func list_filters(version: String) -> Dictionary:
	return {"game": GAME_ID, "version": version}


static func joinable_only(rooms: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for room: Dictionary in rooms:
		if bool(room.get("joinable", true)):
			out.append(room)
	return out


static func room_with_code(rooms: Array[Dictionary], code: String) -> Dictionary:
	var wanted: String = code.strip_edges().to_upper()
	if wanted.is_empty():
		return {}
	for room: Dictionary in rooms:
		if String(room.get("code", "")).to_upper() == wanted:
			return room
	return {}


static func _get_node_root(p_name: String) -> Node:
	var loop = Engine.get_main_loop()
	if loop and loop.root:
		return loop.root.get_node_or_null(p_name)
	return null


static func _get_eos_service() -> Node:
	return _get_node_root("EosService")


static func _get_hlobbies() -> Node:
	return _get_node_root("HLobbies")


static func _get_hauth() -> Node:
	return _get_node_root("HAuth")


# ---------------------------------------------------------
# NetTransport contract
# ---------------------------------------------------------

func open_host(max_players: int, host_name: String, room_code: String) -> Error:
	var eos_service = _get_eos_service()
	if eos_service == null or not eos_service.is_available or not ClassDB.class_exists("EOSGMultiplayerPeer"):
		return ERR_UNAVAILABLE
	
	close()
	_session += 1
	var current_session: int = _session
	_is_hosting = true
	_room = {
		"host": host_name,
		"code": room_code,
		"max": max_players,
		"players": 1,
		"locked": false,
		"joinable": true,
	}
	
	var eos_peer = ClassDB.instantiate("EOSGMultiplayerPeer")
	if eos_peer == null:
		return ERR_CANT_CREATE
	
	var err: Error = eos_peer.create_server(SOCKET_NAME)
	if err != OK:
		return err
	# A guest's P2P request must be accepted before its packets reach the multiplayer API; the
	# host gate (`NetworkManager._admission_refusal`) decides afterwards who stays.
	eos_peer.set_auto_accept_connection_requests(true)
	_log_peer_events(eos_peer)
	peer = eos_peer
	_set_reach(Reach.PUBLIC, "")
	
	call_deferred("_create_eos_lobby", max_players, host_name, room_code, current_session)
	return OK


func open_client(_address: String, _port: int = 0) -> Error:
	# EOS client connections go through join_lobby() with the lobby ID
	return ERR_UNAVAILABLE


func join_lobby(p_lobby_id: Variant) -> Error:
	var eos_service = _get_eos_service()
	if eos_service == null or not eos_service.is_available or not ClassDB.class_exists("EOSGMultiplayerPeer"):
		return ERR_UNAVAILABLE
	
	var wanted_id: String = str(p_lobby_id).strip_edges()
	if wanted_id.is_empty():
		return ERR_UNAVAILABLE
	
	close()
	_session += 1
	var current_session: int = _session
	_joining_lobby = wanted_id

	call_deferred("_connect_to_eos_lobby", wanted_id, current_session)
	_start_join_watchdog(current_session)
	return OK


## Guest: a join that has not reached the host within `JOIN_TIMEOUT_SEC` (lobby join plus P2P
## connection) fails with TIMEOUT instead of leaving the Play modal waiting forever.
func _start_join_watchdog(session: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	tree.create_timer(JOIN_TIMEOUT_SEC).timeout.connect(_on_join_watchdog.bind(session))


func _on_join_watchdog(session: int) -> void:
	if session != _session or _is_hosting:
		return
	if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		return
	push_warning("EosTransport: join of lobby %s timed out after %d s" % [_joining_lobby, int(JOIN_TIMEOUT_SEC)])
	join_failed.emit(JoinFailure.TIMEOUT)


## Prints the P2P connection events of `eos_peer`, the only trace of a connection that never
## reaches the multiplayer API.
func _log_peer_events(eos_peer: Object) -> void:
	for signal_name: String in ["incoming_connection_request", "peer_connection_established", "peer_connection_interrupted", "peer_connection_closed"]:
		if eos_peer.has_signal(signal_name):
			eos_peer.connect(signal_name, func(data: Variant) -> void: print("EosTransport: %s %s" % [signal_name, data]))


func close() -> void:
	_session += 1
	_is_hosting = false
	_joining_lobby = ""
	_room.clear()
	joined_room_code = ""
	
	if _lobby != null:
		var old_lobby = _lobby
		_lobby = null
		_lobby_id = ""
		call_deferred("_leave_or_destroy_lobby", old_lobby)
	
	super.close()


func _leave_or_destroy_lobby(old_lobby) -> void:
	if old_lobby == null:
		return
	if old_lobby.has_method("is_owner") and old_lobby.is_owner():
		if old_lobby.has_method("destroy_async"):
			await old_lobby.destroy_async()
	else:
		if old_lobby.has_method("leave_async"):
			await old_lobby.leave_async()


func checks_membership() -> bool:
	return true


## Host: a guest is admitted only if its PUID (the P2P connection's remote user) is a member of
## this room's lobby: the lobby is public, so knowing the host's PUID must not be enough to enter.
## Off the host there is nobody to gate.
func admits(p_peer_id: int) -> bool:
	if not _is_hosting:
		return true
	if _lobby == null:
		return false
	var puid: String = puid_for_peer(p_peer_id)
	if is_member(_lobby_member_ids(), puid):
		return true
	# The SDK may already hold a member list newer than the last notification HLobby copied.
	if _lobby.has_method("_copy_lobby_data"):
		_lobby._copy_lobby_data()
	return is_member(_lobby_member_ids(), puid)


static func is_member(member_ids: PackedStringArray, puid: String) -> bool:
	return not puid.is_empty() and member_ids.has(puid)


func _lobby_member_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	if _lobby != null:
		for member in _lobby.members:
			ids.append(String(member.product_user_id))
	return ids


func puid_for_peer(p_peer_id: int) -> String:
	if p_peer_id == 1 and _is_hosting:
		var hauth = _get_hauth()
		return String(hauth.product_user_id) if hauth else ""
	if peer != null and peer.has_method("get_peer_user_id"):
		return String(peer.get_peer_user_id(p_peer_id))
	return ""


func kick_from_lobby(p_peer_id: int) -> void:
	if not _is_hosting or _lobby == null:
		return
	var member = _lobby.get_member_by_product_user_id(puid_for_peer(p_peer_id))
	if member != null and member.has_method("kick_member_async"):
		member.kick_member_async()


func lobby_id() -> Variant:
	return _lobby_id


func can_invite() -> bool:
	return false


func update_room_info(info: Dictionary) -> void:
	for key: String in info:
		_room[key] = info[key]
	if _lobby == null or not _is_hosting:
		return
	
	_push_lobby_attributes(_lobby, _room)


func request_room_list() -> void:
	var eos_service = _get_eos_service()
	if eos_service == null or not eos_service.is_available:
		super.request_room_list()
		return
	call_deferred("_perform_room_search")


func _perform_room_search() -> void:
	var hlobbies = _get_hlobbies()
	if hlobbies == null or not hlobbies.has_method("search_by_attribute_async"):
		super.request_room_list()
		return
	
	var hauth = _get_hauth()
	var puid: String = String(hauth.product_user_id) if hauth else ""
	if puid.is_empty():
		print("EosTransport: search deferred, local user not yet authenticated with EOS")
		super.request_room_list()
		return
	
	hlobbies.max_search_results = LIST_RESULT_LIMIT
	# In Epic Online Services, searching with EOS.Lobby.SEARCH_BUCKET_ID restricts the query
	# to the game partition and does not require manual index creation on backend custom attributes.
	var search_attrs = [
		{
			"key": EOS.Lobby.SEARCH_BUCKET_ID,
			"value": GAME_ID,
			"comparison": EOS.ComparisonOp.Equal
		}
	]
	
	print("EosTransport: searching lobbies in bucket '%s'..." % GAME_ID)
	var result = await hlobbies.search_by_attribute_async(search_attrs)
	var count: int = result.size() if result is Array else 0
	print("EosTransport: search returned %d lobbies" % count)
	
	var out: Array[Dictionary] = []
	if result is Array:
		for lobby in result:
			var data: Dictionary = _extract_lobby_attributes(lobby)
			var parsed: Dictionary = parse_lobby_data(lobby.lobby_id if "lobby_id" in lobby else "", data)
			if not parsed.is_empty():
				out.append(parsed)
	rooms_listed.emit(out)


# ---------------------------------------------------------
# Internal async lobby management
# ---------------------------------------------------------

func _create_eos_lobby(max_players: int, _host_name: String, _room_code: String, session: int) -> void:
	var hlobbies = _get_hlobbies()
	if hlobbies == null or not hlobbies.has_method("create_lobby_async"):
		push_warning("EosTransport: HLobbies autoload missing, cannot create lobby")
		return

	var hauth = _get_hauth()
	var puid: String = String(hauth.product_user_id) if (hauth != null and not String(hauth.product_user_id).is_empty()) else EOSGRuntime.local_product_user_id
	if puid.is_empty():
		push_error("EosTransport: cannot create EOS lobby, local_user_id is empty (not logged in to EOS)")
		join_failed.emit(JoinFailure.FAILED)
		return

	var opts = EOS.Lobby.CreateLobbyOptions.new()
	opts.local_user_id = puid
	opts.bucket_id = GAME_ID
	opts.max_lobby_members = max_players
	opts.permission_level = EOS.Lobby.LobbyPermissionLevel.PublicAdvertised
	opts.presence_enabled = false
	opts.enable_join_by_id = true

	var lobby = await hlobbies.create_lobby_async(opts)
	if session != _session:
		if lobby != null and lobby.has_method("destroy_async"):
			lobby.destroy_async()
		return
	
	if lobby == null:
		push_error("EosTransport: failed to create EOS lobby")
		join_failed.emit(JoinFailure.FAILED)
		return
	
	_lobby = lobby
	_lobby_id = String(lobby.lobby_id)
	print("EosTransport: hosted lobby %s, pushing attributes..." % _lobby_id)
	await _push_lobby_attributes_async(_lobby, _room)
	print("EosTransport: hosted lobby %s ready with attributes" % _lobby_id)


func _connect_to_eos_lobby(wanted_id: String, session: int) -> void:
	var hlobbies = _get_hlobbies()
	if hlobbies == null or not hlobbies.has_method("join_by_id_async"):
		join_failed.emit(JoinFailure.FAILED)
		return
	
	var lobby = await hlobbies.join_by_id_async(wanted_id)
	if session != _session:
		if lobby != null and lobby.has_method("leave_async"):
			lobby.leave_async()
		return
	
	if lobby == null:
		push_warning("EosTransport: failed to join lobby %s" % wanted_id)
		join_failed.emit(JoinFailure.FAILED)
		return
	
	_lobby = lobby
	_lobby_id = wanted_id
	var host_puid: String = String(lobby.owner_product_user_id)
	var data: Dictionary = _extract_lobby_attributes(lobby)
	joined_room_code = String(data.get("code", ""))
	
	var eos_peer = ClassDB.instantiate("EOSGMultiplayerPeer")
	if eos_peer == null:
		join_failed.emit(JoinFailure.FAILED)
		return
	
	if host_puid.is_empty():
		push_warning("EosTransport: lobby %s has no owner, cannot reach its host" % wanted_id)
		join_failed.emit(JoinFailure.ROOM_GONE)
		return

	# EOSG's signature is create_client(socket_id, remote_user_id): socket first, host second.
	var err: Error = eos_peer.create_client(SOCKET_NAME, host_puid)
	if err != OK:
		push_warning("EosTransport: could not open P2P client to host %s (err %d)" % [host_puid, err])
		join_failed.emit(JoinFailure.FAILED)
		return

	_log_peer_events(eos_peer)
	peer = eos_peer
	peer_opened.emit()
	# Connected only when the multiplayer API says so (`connected_to_server`); this is the request.
	print("EosTransport: P2P client opened towards host %s, waiting for the host" % host_puid)


func _push_lobby_attributes(lobby, room: Dictionary) -> void:
	if lobby == null:
		return
	call_deferred("_push_lobby_attributes_async", lobby, room)


func _push_lobby_attributes_async(lobby, room: Dictionary) -> void:
	if lobby == null:
		return
	var version: String = String(ProjectSettings.get_setting("application/config/version", "0"))
	var data: Dictionary = build_lobby_data(room, version)
	for key: String in data:
		if lobby.has_method("add_attribute"):
			lobby.add_attribute(key, data[key])
	if lobby.has_method("update_async"):
		var ok = await lobby.update_async()
		print("EosTransport: lobby attributes push result: %s" % ok)


func _extract_lobby_attributes(lobby) -> Dictionary:
	var data: Dictionary = {}
	if lobby == null:
		return data
	for key: String in DATA_KEYS:
		if lobby.has_method("get_attribute"):
			var attr = lobby.get_attribute(key)
			if attr is Dictionary and attr.has("value"):
				data[key] = String(attr["value"])
	return data
