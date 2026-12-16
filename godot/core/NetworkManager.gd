extends Node

## Network Manager for Musicster on Godot's high-level multiplayer API.
## Provides room hosting, joining, player tracking, and server-authoritative RPCs.
##
## How the `MultiplayerPeer` is made — ENet, LAN announce, UPnP — belongs to the active
## `NetTransport` (`core/net/`); this node owns the room itself: roster, code, registration.
##
## Rooms carry a short spoken code: with the host port reachable from the internet
## (UPnP, see `EnetTransport`) anyone could otherwise connect, so a peer that does not
## present the code is refused before it ever reaches the roster. A guest of another
## game version is refused too: the two builds' RPCs would not match.

const DEFAULT_PORT: int = EnetTransport.DEFAULT_PORT
const MAX_PLAYERS: int = 8
## Seconds the host waits after telling a guest why it was refused before hanging up,
## so the reason arrives before the disconnect (the guest normally leaves first).
const REFUSAL_GRACE_SEC: float = 1.0
## Seconds the host waits before asking a lobby again whether a guest is a member: the member
## list can reach the host after the guest's own P2P connection.
const MEMBERSHIP_GRACE_SEC: float = 2.0

## Why the host turned a guest away. Sent to the guest before it is dropped. The values travel on
## the wire: new reasons are only ever appended.
enum Refusal { NONE, WRONG_CODE, ROOM_FULL, VERSION_MISMATCH, WRONG_PASSWORD, NOT_IN_LOBBY, KICKED, MATCH_STARTED }
## The message for each reason a join can end without a seat: the host's refusals, then the
## failures before the host could answer (`NetTransport.JoinFailure`). Every screen that joins
## shows these through `last_join_problem_key()`.
const REFUSAL_KEYS: Dictionary[Refusal, String] = {
	Refusal.WRONG_CODE: "PM_CODE_INVALID",
	Refusal.ROOM_FULL: "PM_ROOM_FULL",
	Refusal.VERSION_MISMATCH: "PM_VERSION_MISMATCH",
	Refusal.WRONG_PASSWORD: "PM_WRONG_PASSWORD",
	Refusal.NOT_IN_LOBBY: "PM_NOT_IN_LOBBY",
	Refusal.KICKED: "PM_KICKED",
	Refusal.MATCH_STARTED: "PM_MATCH_STARTED",
}
const FAILURE_KEYS: Dictionary[NetTransport.JoinFailure, String] = {
	NetTransport.JoinFailure.FAILED: "PM_CONNECT_FAILED",
	NetTransport.JoinFailure.ROOM_FULL: "PM_ROOM_FULL",
	NetTransport.JoinFailure.ROOM_GONE: "PM_ROOM_GONE",
	NetTransport.JoinFailure.NOT_JOINABLE: "PM_MATCH_STARTED",
	NetTransport.JoinFailure.TIMEOUT: "PM_JOIN_TIMEOUT",
}
const ROOM_CODE_LENGTH: int = 4
## Alphabet without the glyph pairs that get misread when a code is read aloud.
const ROOM_CODE_ALPHABET: String = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
## One colour per player, tuned by artists in `data/look/player_colors.tres`.
##
## The colour is DERIVED from the peer id, never negotiated and never sent: every
## machine runs the same arithmetic on the same number, so all peers agree without a
## single message, and a late joiner computes it for players it never saw join.
const PLAYER_COLORS: PlayerColorSet = preload("res://data/look/player_colors.tres")


## The colour of a player, derived from its peer id. See PLAYER_COLORS for why it
## is a formula rather than state. Returns WHITE for an unknown id so a bug shows
## up as a white circle rather than as an invisible one.
func player_color(p_id: int) -> Color:
	if PLAYER_COLORS == null or PLAYER_COLORS.colors.is_empty():
		return Color.WHITE
	return PLAYER_COLORS.colors[posmod(p_id - 1, PLAYER_COLORS.colors.size())]


## The same colour as a packed int, for the fields that travel inside a dictionary
## (a bet carries one, and the timeline only ever sees the slot).
func player_color_int(p_id: int) -> int:
	return player_color(p_id).to_rgba32()

signal player_joined(peer_id: int, player_info: Dictionary)
signal player_left(peer_id: int)
signal roster_updated(players: Dictionary)
## The transport reached the host; the host has not accepted this guest yet.
signal connection_succeeded
## Guest: the host accepted this player into the roster.
signal join_accepted
## Guest: the host turned this player away (`Refusal`); the connection is closed right after.
signal join_refused(reason: Refusal)
signal connection_failed
signal server_disconnected
## Host: whether players outside the local network can reach the room changed (`room_reach()`).
signal room_reach_changed
## The answer to `request_room_list()`: one Dictionary per open room (fields in `SteamTransport`).
## Off Steam it is always empty.
signal room_list_received(rooms: Array[Dictionary])

var peer: MultiplayerPeer = null
var players: Dictionary = {} # peer_id -> { "name": String, "ready": bool, "tokens": int, "card_skin": String, "avatar": String }
var local_player_name: String = "Dr. GanjaWeed"

## Host only: the code a guest must present.
var room_code: String = ""
## Client only: the code to send to the host.
var provided_code: String = ""
## Host on Steam: the password a guest must present, "" for an open room. Set it before
## `host_room()`; it is cleared when the room closes and never leaves the host (the lobby only
## says that the room is locked).
var room_password: String = ""
## Client on Steam: the password to send to the host.
var provided_password: String = ""

var is_host: bool = false
## Guest: the host has accepted this player (the roster names it).
var is_accepted: bool = false
## Guest: why the last join was refused, `Refusal.NONE` if it was not.
var last_refusal: Refusal = Refusal.NONE
## Guest: why the last join failed before the host answered, `JoinFailure.NONE` if it did not.
var last_failure: NetTransport.JoinFailure = NetTransport.JoinFailure.NONE
## Host: whether a guest may still join (false while a match is played; the waiting room sets it).
var room_joinable: bool = true
## Host: peers kicked from this room, refused until the room closes.
var _kicked_ids: Dictionary[int, bool] = {}
## Host: the platform ids (EOS PUID) of the kicked players. A peer id is new on every connection;
## the PUID is the machine's, so a kicked player who reconnects is still refused.
var _kicked_puids: Dictionary[String, bool] = {}

## The transports, created once and reused (see `NetTransport`); `transport` is the active one.
var enet_transport: EnetTransport = EnetTransport.new()
var transport: NetTransport = enet_transport
var eos_transport: EosTransport = EosTransport.new()

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_join_failed.bind(NetTransport.JoinFailure.FAILED))
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	for each: NetTransport in [enet_transport, eos_transport]:
		each.reach_changed.connect(_on_transport_reach_changed)
		each.join_failed.connect(_on_join_failed)
		each.rooms_listed.connect(func(rooms: Array[Dictionary]) -> void: room_list_received.emit(rooms))
	eos_transport.peer_opened.connect(_on_eos_peer_opened)
	roster_updated.connect(_on_roster_changed)

## The game version a guest must share with the host (`application/config/version`).
static func game_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "0"))

## Whether players outside the host's local network can reach the room.
func room_reach() -> NetTransport.Reach:
	return transport.reach

## The address to show guests outside the network, "" when there is none.
func room_public_address() -> String:
	return transport.public_address

## Seconds of round trip to `peer_id` as the transport measures it (0 when it cannot tell).
func round_trip_seconds(peer_id: int) -> float:
	return transport.round_trip_seconds(multiplayer.multiplayer_peer, peer_id)

## The track the waiting room plays, the host's pick (`&""` before a guest's roster arrives).
func room_waiting_track() -> StringName:
	return StringName(players.get(1, {}).get("waiting_track", ""))

## Whether rooms are online (EOS): listed, joined by invite or code, protected by password.
## Off online transports only the local network and direct IP remain; the Play modal shows what applies.
func has_online_rooms() -> bool:
	return EosService != null and EosService.is_available

## Opens a room: online when `has_online_rooms()`, on the local network (ENet) otherwise.
func host_room(port: int = DEFAULT_PORT) -> Error:
	if not has_online_rooms():
		return host_lan_room(port)
	room_code = generate_room_code()
	transport = eos_transport
	return _open_room(eos_transport.open_host(MAX_PLAYERS, local_player_name, room_code))

## Opens a room on the local network (ENet), also when online rooms exist.
func host_lan_room(port: int = DEFAULT_PORT) -> Error:
	if has_online_rooms():
		enet_transport.use_upnp = false
	room_code = generate_room_code()
	transport = enet_transport
	return _open_room(enet_transport.open_host(MAX_PLAYERS, local_player_name, room_code, port))

## The host's half of `host_room` / `host_lan_room` once the transport answered `err`.
func _open_room(err: Error) -> Error:
	if err != OK:
		room_code = ""
		return err
	room_joinable = true
	_kicked_ids.clear()
	_kicked_puids.clear()
	peer = transport.peer
	multiplayer.multiplayer_peer = peer
	is_host = true
	players[1] = {
		"name": local_player_name,
		"ready": true,
		"tokens": GameRules.active_mode.starting_tokens,
		"is_host": true,
		"puid": transport.puid_for_peer(1),
		"card_skin": String(CardSkins.local_skin),
		"avatar": String(Avatars.local_avatar),
		# The music of the waiting room, drawn once for the whole life of the room: the roster
		# carries it to every guest, so everybody hears the same track.
		"waiting_track": String(AudioDirector.pick_waiting_track()),
	}
	transport.update_room_info({"locked": not room_password.is_empty(), "players": players.size()})
	Progression.emit(ProgressStats.ROOMS_HOSTED)
	return OK

## Guest: joins an online lobby (EOS) from the room list or an invite. Asynchronous:
## `join_accepted`, `join_refused` or `connection_failed` follow.
func join_lobby(lobby_id: Variant, password: String = "") -> Error:
	if EosService != null and EosService.is_available:
		var err: Error = eos_transport.join_lobby(lobby_id)
		if err != OK:
			return err
		transport = eos_transport
		provided_password = password.strip_edges()
		_reset_join_outcome()
		return OK
	return ERR_UNAVAILABLE

func _reset_join_outcome() -> void:
	is_accepted = false
	last_refusal = Refusal.NONE
	last_failure = NetTransport.JoinFailure.NONE

## Guest: the message key of why the last join ended without a seat, "" when it did not.
func last_join_problem_key() -> String:
	if last_refusal != Refusal.NONE:
		return REFUSAL_KEYS.get(last_refusal, "PM_CONNECT_FAILED")
	if last_failure != NetTransport.JoinFailure.NONE:
		return FAILURE_KEYS.get(last_failure, "PM_CONNECT_FAILED")
	return ""

## The platform's id of the current room (a Steam or EOS lobby), 0 or "" off online transports.
func room_lobby_id() -> Variant:
	return transport.lobby_id()

## Whether the players of the current room can invite friends through the platform.
func can_invite() -> bool:
	return transport.can_invite()

## Opens the invite dialog; false when it cannot be shown (the screen then says to invite from
## the Steam friends list).
func invite_friends() -> bool:
	return transport.open_invite_dialog()

## Host: removes a human player from the room.
func kick_player(peer_id: int) -> void:
	if not is_host or peer_id == 1 or not players.has(peer_id) or bool(players[peer_id].get("is_bot", false)):
		return
	_kicked_ids[peer_id] = true
	var puid: String = transport.puid_for_peer(peer_id)
	if not puid.is_empty():
		_kicked_puids[puid] = true
	transport.kick_from_lobby(peer_id)
	_refuse(peer_id, Refusal.KICKED)

## Asks for the open rooms; the answer is `room_list_received`.
func request_room_list() -> void:
	if EosService != null and EosService.is_available:
		eos_transport.request_room_list()
	else:
		room_list_received.emit([] as Array[Dictionary])

## Host: what the lobby advertises. The waiting room calls it when the mode or the deck change and
## when a match starts (`joinable` false) or ends. The player count follows the roster by itself.
## Does nothing where rooms are not listed (ENet).
func update_room_info(mode_name: String, deck_name: String, joinable: bool) -> void:
	if is_host:
		room_joinable = joinable
		transport.update_room_info({"mode": mode_name, "deck": deck_name, "joinable": joinable})

func _on_roster_changed(_players: Dictionary) -> void:
	if is_host:
		transport.update_room_info({"players": players.size()})

## Guest on EOS: the lobby answered and the client peer exists; the multiplayer API takes it.
func _on_eos_peer_opened() -> void:
	peer = eos_transport.peer
	multiplayer.multiplayer_peer = peer
	provided_code = eos_transport.joined_room_code

func join_room(address: String, port: int = DEFAULT_PORT, code: String = "") -> Error:
	transport = enet_transport
	var err: Error = enet_transport.open_client(address, port)
	if err != OK:
		return err

	peer = transport.peer
	multiplayer.multiplayer_peer = peer
	provided_code = code.strip_edges().to_upper()
	_reset_join_outcome()
	return OK

## A code that is easy to dictate: no 0/O and no 1/I/L to confuse over the phone.
func generate_room_code() -> String:
	var code: String = ""
	for _i in ROOM_CODE_LENGTH:
		code += ROOM_CODE_ALPHABET[randi() % ROOM_CODE_ALPHABET.length()]
	return code

func disconnect_session() -> void:
	transport.close()
	# A peer handed in directly (the network tests) is not the transport's: close it too.
	if peer and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		peer.close()
	peer = null
	multiplayer.multiplayer_peer = null
	players.clear()
	is_host = false
	is_accepted = false
	room_code = ""
	provided_code = ""
	room_password = ""
	provided_password = ""
	room_joinable = true
	_kicked_ids.clear()
	_kicked_puids.clear()
	roster_updated.emit(players)

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		# Send current roster to the new peer
		rpc_id(id, "_sync_roster", players)
		_tune_transport()

func _on_peer_disconnected(id: int) -> void:
	players.erase(id)
	player_left.emit(id)
	# The signal can arrive while the session is being torn down, with no peer left to ask.
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_sync_roster", players)
		_tune_transport()

## Host: the transport shares the upload between the guests connected now.
func _tune_transport() -> void:
	var guests: Array[int] = []
	for peer_id: int in multiplayer.get_peers():
		guests.append(peer_id)
	transport.tune_for_guests(guests)

func _on_connected_to_server() -> void:
	# A lobby-gated room asks for its password where the ENet room asks for its code.
	var presented: String = provided_password if transport.checks_membership() else provided_code
	rpc_id(1, "_register_player", local_player_name, presented, String(CardSkins.local_skin), String(Avatars.local_avatar), game_version())
	connection_succeeded.emit()

func _on_join_failed(reason: NetTransport.JoinFailure) -> void:
	last_failure = reason
	disconnect_session()
	connection_failed.emit()

func _on_server_disconnected() -> void:
	disconnect_session()
	server_disconnected.emit()

## A joining peer presents its name, the room code, its card skin, its avatar and its game version.
## Skin and avatar are cosmetic: the host keeps each only if this build knows it (the default
## otherwise), and the roster shows them to everyone, so each timeline wears its owner's skin
## (`CardSkins.look_for_peer`) and each seat its owner's avatar (`Avatars.def_for_peer`).
##
## The version is the first thing checked, and must stay the last argument: a guest of an older
## build calls this with fewer arguments, Godot rejects the call, and the guest only sees the drop.
@rpc("any_peer")
func _register_player(player_name: String, code: String, card_skin: String, avatar: String, version: String) -> void:
	if not multiplayer.is_server():
		return
	_admit_player(multiplayer.get_remote_sender_id(), player_name, code, {"card_skin": card_skin, "avatar": avatar}, version, true)

## Host: seats the guest that registered, or refuses it. A guest not (yet) in the lobby's member
## list gets one more look after `MEMBERSHIP_GRACE_SEC` when `may_wait`. `looks` holds the
## cosmetic choices it presented (`card_skin`, `avatar`).
func _admit_player(sender_id: int, player_name: String, code: String, looks: Dictionary, version: String, may_wait: bool) -> void:
	var refusal: Refusal = _admission_refusal(sender_id, code, version)
	if refusal == Refusal.NOT_IN_LOBBY and may_wait:
		get_tree().create_timer(MEMBERSHIP_GRACE_SEC).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer and multiplayer.is_server() and multiplayer.get_peers().has(sender_id):
				_admit_player(sender_id, player_name, code, looks, version, false)
		)
		return
	if refusal != Refusal.NONE:
		# The port may be reachable from the internet: an unknown peer never reaches the roster.
		push_warning("NetworkManager: peer %d refused (%s), host version %s" % [sender_id, Refusal.find_key(refusal), game_version()])
		_refuse(sender_id, refusal)
		return

	# If this ID was previously taken by a bot, relocate the bot to a new free ID
	if players.has(sender_id) and players[sender_id].get("is_bot", false):
		var bot_data: Dictionary = players[sender_id]
		players.erase(sender_id)
		var new_bot_id: int = 100
		while players.has(new_bot_id) or new_bot_id == sender_id:
			new_bot_id += 1
		players[new_bot_id] = bot_data

	# If room is full, replace an existing bot to prioritize human player; else reject
	if players.size() >= MAX_PLAYERS:
		var bot_to_remove: int = -1
		for pid in players.keys():
			if players[pid].get("is_bot", false):
				bot_to_remove = pid
				break
		if bot_to_remove != -1:
			players.erase(bot_to_remove)
		else:
			push_warning("NetworkManager: room full, refusing peer %d" % sender_id)
			_refuse(sender_id, Refusal.ROOM_FULL)
			return

	# Check for duplicate name (case-insensitive) and prefix with "L'altro" / "The other"
	var final_name: String = player_name
	var clean_name: String = player_name.strip_edges()
	for pid in players:
		var existing_name: String = players[pid].get("name", "").strip_edges()
		if existing_name.to_lower() == clean_name.to_lower():
			final_name = tr("DUPLICATE_NAME_PREFIX") + player_name
			break

	players[sender_id] = {
		"name": final_name,
		"ready": false,
		"tokens": GameRules.active_mode.starting_tokens,
		"is_host": false,
		"is_bot": false,
		"puid": transport.puid_for_peer(sender_id),
		"card_skin": String(CardSkins.resolve(StringName(str(looks.get("card_skin", ""))))),
		"avatar": String(Avatars.resolve(StringName(str(looks.get("avatar", ""))))),
	}
	rpc("_sync_roster", players)

## Host: why a peer that presents `code` and `version` may not join, `Refusal.NONE` if it may. The
## version comes first. Then the transport's own gate: in a lobby the peer must be a member and, in
## a locked room, present the password; on ENet it must present the room code.
func _admission_refusal(sender_id: int, code: String, version: String) -> Refusal:
	if version != game_version():
		return Refusal.VERSION_MISMATCH
	if _kicked_ids.has(sender_id) or _kicked_puids.has(transport.puid_for_peer(sender_id)):
		return Refusal.KICKED
	if not room_joinable:
		return Refusal.MATCH_STARTED
	if transport.checks_membership():
		if not transport.admits(sender_id):
			return Refusal.NOT_IN_LOBBY
		if not room_password.is_empty() and code.strip_edges() != room_password:
			return Refusal.WRONG_PASSWORD
	elif code.strip_edges().to_upper() != room_code:
		return Refusal.WRONG_CODE
	return Refusal.NONE

## Host: tells a guest why it cannot join, then hangs up if the guest has not left by itself.
func _refuse(peer_id: int, reason: Refusal) -> void:
	if multiplayer.multiplayer_peer == null:
		return # the room already closed: nobody left to tell
	_join_refused.rpc_id(peer_id, reason, game_version())
	get_tree().create_timer(REFUSAL_GRACE_SEC).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer and multiplayer.is_server() and multiplayer.get_peers().has(peer_id):
			multiplayer.multiplayer_peer.disconnect_peer(peer_id)
	)

## Guest: the host turned this player away. The reason is kept for the screen that asked to
## join, then the guest leaves on its own, so no `server_disconnected` follows.
@rpc("authority", "call_remote", "reliable")
func _join_refused(reason: int, host_version: String) -> void:
	last_refusal = reason as Refusal
	push_warning("NetworkManager: join refused (%s), host version %s" % [Refusal.find_key(reason), host_version])
	disconnect_session.call_deferred()
	join_refused.emit(last_refusal)

## The local player chose another card skin (`CardSkins.set_local`): in a room the roster follows,
## so every timeline of this player changes at once on every screen. Offline it does nothing.
func share_card_skin(skin_id: StringName) -> void:
	if peer == null or multiplayer.multiplayer_peer == null:
		return
	if is_host:
		if players.has(1):
			players[1]["card_skin"] = String(skin_id)
			rpc("_sync_roster", players)
	else:
		rpc_id(1, "_update_card_skin", String(skin_id))

## Host: a player changed card skin. Cosmetic only, kept if this build knows it.
@rpc("any_peer")
func _update_card_skin(card_skin: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not players.has(sender_id) or bool(players[sender_id].get("is_bot", false)):
		return
	players[sender_id]["card_skin"] = String(CardSkins.resolve(StringName(card_skin)))
	rpc("_sync_roster", players)

## The local player chose another avatar (`Avatars.set_local`): in a room the roster follows, so
## every seat of this player changes on every screen. Offline it does nothing.
func share_avatar(avatar_id: StringName) -> void:
	if peer == null or multiplayer.multiplayer_peer == null:
		return
	if is_host:
		if players.has(1):
			players[1]["avatar"] = String(avatar_id)
			rpc("_sync_roster", players)
	else:
		rpc_id(1, "_update_avatar", String(avatar_id))

## Host: a player changed avatar. Cosmetic only, kept if this build knows it.
@rpc("any_peer")
func _update_avatar(avatar: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if not players.has(sender_id) or bool(players[sender_id].get("is_bot", false)):
		return
	players[sender_id]["avatar"] = String(Avatars.resolve(StringName(avatar)))
	rpc("_sync_roster", players)

@rpc("authority", "call_local")
func _sync_roster(server_players: Dictionary) -> void:
	players = server_players
	roster_updated.emit(players)
	var my_id: int = multiplayer.get_unique_id()
	if players.has(my_id):
		player_joined.emit(my_id, players[my_id])
		if not is_host and not is_accepted:
			is_accepted = true
			join_accepted.emit()

func _on_transport_reach_changed() -> void:
	room_reach_changed.emit()
