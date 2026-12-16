extends Node

## Contract of `EosTransport`.
##
## 1. Pure functions: lobby metadata formatting and parsing.
## 2. Filters: joinable_only and code lookup.
## 3. Instance invariants: membership check, reach settlement, lobby_id.
## 4. The lobby gate: only lobby members get in, and a kick follows the PUID across reconnections.

## A lobby transport whose peers' PUIDs the test decides.
class FakeLobbyTransport extends NetTransport:
	var puids: Dictionary = {}
	var kicked_from_lobby: Array[int] = []

	func checks_membership() -> bool:
		return true

	func puid_for_peer(peer_id: int) -> String:
		return String(puids.get(peer_id, ""))

	func kick_from_lobby(peer_id: int) -> void:
		kicked_from_lobby.append(peer_id)

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_check_lobby_metadata()
	_check_filters_and_lookup()
	await _check_instance_defaults()
	_check_lobby_gate()
	_check_kick_follows_puid()
	print("EOS LOBBY RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_lobby_metadata() -> void:
	print("\n[GROUP] lobby metadata building & parsing")
	var room := {
		"host": "Dr. GanjaWeed",
		"mode": "Classic",
		"deck": "Rock",
		"players": 2,
		"max": 6,
		"locked": true,
		"joinable": true,
		"code": "JAM4"
	}
	var data := EosTransport.build_lobby_data(room, "0.5.0")
	check(data.get("game") == "musicster", "game id is musicster")
	check(data.get("version") == "0.5.0", "version matches")
	check(data.get("host") == "Dr. GanjaWeed", "host matches")
	check(data.get("locked") == "1", "locked is '1'")
	check(data.get("code") == "JAM4", "code matches")
	
	# Parse back
	var parsed := EosTransport.parse_lobby_data("eos_lobby_99", data)
	check(parsed.get("lobby_id") == "eos_lobby_99", "lobby_id preserved")
	check(parsed.get("host_name") == "Dr. GanjaWeed", "host_name parsed")
	check(parsed.get("mode") == "Classic", "mode parsed")
	check(parsed.get("deck") == "Rock", "deck parsed")
	check(parsed.get("players") == 2, "players parsed as int")
	check(parsed.get("max") == 6, "max parsed as int")
	check(parsed.get("locked") == true, "locked parsed as bool")
	check(parsed.get("joinable") == true, "joinable parsed as bool")
	check(parsed.get("code") == "JAM4", "code parsed")
	
	# Alien game ignored
	var alien := data.duplicate()
	alien["game"] = "other_game"
	check(EosTransport.parse_lobby_data("xyz", alien).is_empty(), "alien game lobby ignored")


func _check_filters_and_lookup() -> void:
	print("\n[GROUP] filters and code lookup")
	var rooms: Array[Dictionary] = [
		{"lobby_id": "1", "code": "AB2C", "joinable": true},
		{"lobby_id": "2", "code": "ZZ99", "joinable": false},
		{"lobby_id": "3", "code": "K7MP", "joinable": true},
	]
	var joinable := EosTransport.joinable_only(rooms)
	check(joinable.size() == 2, "joinable_only filtered closed rooms")
	check(joinable[0]["lobby_id"] == "1" and joinable[1]["lobby_id"] == "3", "joinable IDs correct")
	
	check(EosTransport.room_with_code(rooms, " ab2c ")["lobby_id"] == "1", "code found case-insensitive with whitespace")
	check(EosTransport.room_with_code(rooms, "ZZ99")["lobby_id"] == "2", "closed room still found by code")
	check(EosTransport.room_with_code(rooms, "NOPE").is_empty(), "unknown code returns empty dict")
	check(EosTransport.room_with_code(rooms, "").is_empty(), "empty query returns empty dict")


func _check_instance_defaults() -> void:
	print("\n[GROUP] instance defaults")
	var transport := EosTransport.new()
	check(transport.reach == NetTransport.Reach.UNKNOWN, "reach starts as UNKNOWN")
	check(transport.checks_membership() == true, "checks_membership is true")
	check(transport.admits(1) == true, "off the host there is nobody to gate")
	check(transport.can_invite() == false, "can_invite is false")
	check(transport.lobby_id() == "", "lobby_id starts empty")
	
	var received: Array = []
	transport.rooms_listed.connect(func(rooms: Array[Dictionary]) -> void: received.append(rooms.size()))
	transport.request_room_list()
	await get_tree().process_frame
	await get_tree().process_frame
	check(received == [0], "request_room_list answers with an empty list")

	transport.close()


func _check_lobby_gate() -> void:
	print("\n[GROUP] only lobby members get in")
	var members := PackedStringArray(["host_puid", "guest_puid"])
	check(EosTransport.is_member(members, "guest_puid"), "a lobby member is admitted")
	check(not EosTransport.is_member(members, "stranger_puid"), "a stranger who knows the host's PUID is not")
	check(not EosTransport.is_member(members, ""), "a peer without a PUID is not")
	var transport := EosTransport.new()
	transport._is_hosting = true
	check(not transport.admits(2), "a host whose lobby is not there yet admits nobody")
	transport.close()


func _check_kick_follows_puid() -> void:
	print("\n[GROUP] a kick follows the PUID")
	var fake := FakeLobbyTransport.new()
	fake.puids = {5: "kicked_puid", 9: "kicked_puid", 12: "other_puid"}
	var previous: NetTransport = NetworkManager.transport
	NetworkManager.transport = fake
	NetworkManager.is_host = true
	NetworkManager.players[5] = {"name": "Guest", "is_bot": false}
	NetworkManager.kick_player(5)
	var version: String = NetworkManager.game_version()
	check(fake.kicked_from_lobby == [5], "the kicked guest is removed from the lobby too")
	check(NetworkManager._admission_refusal(5, "", version) == NetworkManager.Refusal.KICKED, "the kicked peer id is refused")
	check(NetworkManager._admission_refusal(9, "", version) == NetworkManager.Refusal.KICKED, "the same PUID on a new peer id is refused")
	check(NetworkManager._admission_refusal(12, "", version) == NetworkManager.Refusal.NONE, "another player still gets in")
	NetworkManager.disconnect_session()
	check(NetworkManager._kicked_puids.is_empty(), "closing the room forgets the kicks")
	NetworkManager.transport = previous
