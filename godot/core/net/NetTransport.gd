class_name NetTransport
extends RefCounted

## How a room's `MultiplayerPeer` is created and announced (docs/STEAM_MULTIPLAYER_PLAN.md, §2.4).
##
## `NetworkManager` owns the room — roster, room code, registration, every RPC — and asks its
## active transport for the rest: opening the host, closing, whether the room can be reached from
## outside the local network, and a peer's round trip. `EnetTransport` (LAN, direct IP, the test
## suite) and the Steam transport (Phase 3) implement it; no screen ever asks which one is active.
##
## A transport lives as long as `NetworkManager`: it is reused across rooms, `close()` resets it.
## Worker threads may still hold its methods after a room closed, so it is never freed under them.

## Whether players outside the host's local network can reach the room.
enum Reach {
	## Not hosting, or still finding out (UPnP asking the router).
	UNKNOWN,
	## Reachable from the internet; `public_address` says where when that is meaningful.
	PUBLIC,
	## Only the local network can join (no port mapping on ENet).
	LOCAL_ONLY,
}

## Why a join failed before the host could answer it (a refusal from the host is a `Refusal`).
enum JoinFailure {
	NONE,
	## No answer or no connection, without a more precise reason.
	FAILED,
	## The room has no free seat.
	ROOM_FULL,
	## The room does not exist any more (the host left).
	ROOM_GONE,
	## The room is closed to joiners (a match is being played).
	NOT_JOINABLE,
	## Nothing answered in time.
	TIMEOUT,
}

## The host's reach settled or changed.
signal reach_changed
## A join that was still being set up (before the multiplayer API had a peer to fail) did not work.
## `NetworkManager` turns it into `connection_failed`.
signal join_failed(reason: JoinFailure)
## The answer to `request_room_list()`: one Dictionary per open room (see `SteamTransport`).
signal rooms_listed(rooms: Array[Dictionary])

var peer: MultiplayerPeer = null
var reach: Reach = Reach.UNKNOWN
## The address a guest outside the network would use, "" when there is none to show.
var public_address: String = ""


## Opens the room as its host. The peer is in `peer` on OK.
func open_host(_max_players: int, _host_name: String, _room_code: String) -> Error:
	push_error("%s does not implement open_host" % get_script().resource_path)
	return ERR_UNAVAILABLE


## Closes the room or the connection and forgets everything about it.
func close() -> void:
	if peer:
		peer.close()
		peer = null
	_set_reach(Reach.UNKNOWN, "")


## Seconds of round trip to `peer_id` on `active_peer` (the multiplayer API's peer, which the
## network tests hand in directly instead of opening it here), 0 when the transport cannot tell.
func round_trip_seconds(_active_peer: MultiplayerPeer, _peer_id: int) -> float:
	return 0.0


## Whether this transport knows who may join (a lobby), so the host gates on `admits()` and the
## room password instead of the room code. ENet does not: the code is its only gate.
func checks_membership() -> bool:
	return false


## Whether the peer is allowed to be in this room. Only meaningful when `checks_membership()`.
func admits(_peer_id: int) -> bool:
	return true


## The EOS product user ID behind a peer, "" when the transport has none (ENet, bots).
func puid_for_peer(_peer_id: int) -> String:
	return ""


## Host: the peer was kicked; a lobby transport also removes it from the lobby, freeing its seat.
## Called before the peer is disconnected, while the transport still knows who it is.
func kick_from_lobby(_peer_id: int) -> void:
	pass


## The Steam account behind a peer, 0 when the transport has none (ENet, bots).
func steam_id_for_peer(_peer_id: int) -> int:
	return 0


## The Steam persona name behind a peer, "" when there is none.
func persona_name_for_peer(_peer_id: int) -> String:
	return ""


## Host: publishes what the room is showing (`mode`, `deck`, `players`, `joinable`, `locked`) so
## a browser can list it. Does nothing where rooms are not listed.
func update_room_info(_info: Dictionary) -> void:
	pass


## Asks for the open rooms; the answer is `rooms_listed`. A transport without a room list answers
## at once with an empty one, so a screen waiting for it never hangs.
func request_room_list() -> void:
	rooms_listed.emit.call_deferred([] as Array[Dictionary])


## Host: the connected guests changed; a transport that shares the host's upload between them
## (Steam) re-tunes each connection. ENet sends as fast as the link allows.
func tune_for_guests(_guest_ids: Array[int]) -> void:
	pass


## The platform's id of this room (a Steam or EOS lobby), 0 or "" when it has none.
func lobby_id() -> Variant:
	return 0


## Joins a lobby on this transport. Implemented by SteamTransport and EosTransport.
func join_lobby(_lobby_id: Variant) -> Error:
	return ERR_UNAVAILABLE


## Whether the players of this room can invite friends through the platform (a Steam lobby).
func can_invite() -> bool:
	return false


## Opens the platform's invite dialog for this room. False when it cannot be shown (no lobby, or
## the Steam overlay is not running), so the screen can say where else to invite from.
func open_invite_dialog() -> bool:
	return false


func _set_reach(value: Reach, address: String) -> void:
	if reach == value and public_address == address:
		return
	reach = value
	public_address = address
	reach_changed.emit()
