extends Node

## Two real ENet processes on loopback 17783: --net-host / --net-client.
## The room as `NetworkManager` opens it through `EnetTransport` (docs/STEAM_MULTIPLAYER_PLAN.md,
## Phase 2), and the reasons a host gives when it turns a guest away:
##   1. a guest of another game version -> refused with VERSION_MISMATCH, never in the roster
##   2. a guest with the wrong room code -> refused with WRONG_CODE
##   3. a guest with the right code      -> accepted (`join_accepted`), in both rosters
## The host opens the room with `host_room()` (UPnP off: the suite never touches a real router)
## and pins the code to "TEST" so the client process can know it.

const PORT: int = 17783
const TIMEOUT_SEC: float = 20.0
## Seconds a step waits for its signal before failing.
const STEP_TIMEOUT_SEC: float = 5.0

var failures: int = 0
var is_host: bool = false
var elapsed: float = 0.0
var finishing: bool = false
## Host: every name that ever reached the roster.
var seen_names: Array[String] = []
var guest_accepted: bool = false


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	is_host = OS.get_cmdline_user_args().has("--net-host")
	if is_host:
		_run_host()
	else:
		_run_client()


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > TIMEOUT_SEC and not finishing:
		print("[FAIL] transport test timed out (%s)" % ("host" if is_host else "client"))
		get_tree().quit(1)


func _finish() -> void:
	finishing = true
	NetworkManager.disconnect_session()
	print("NET TRANSPORT RESULT (%s): " % ("host" if is_host else "client"), "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


# --- host -------------------------------------------------------------------

func _run_host() -> void:
	NetworkManager.local_player_name = "Host"
	NetworkManager.enet_transport.use_upnp = false
	check(NetworkManager.host_room(PORT) == OK, "host_room opens the room through the ENet transport")
	NetworkManager.room_code = "TEST"
	check(NetworkManager.transport == NetworkManager.enet_transport, "the ENet transport is the active one")
	check(NetworkManager.peer is ENetMultiplayerPeer and multiplayer.is_server(), "the room is an ENet server")
	check(NetworkManager.room_reach() == NetTransport.Reach.LOCAL_ONLY, "without UPnP the room is local-only")
	NetworkManager.roster_updated.connect(_on_host_roster)
	NetworkManager.player_left.connect(_on_host_player_left)


func _on_host_roster(roster: Dictionary) -> void:
	for info: Dictionary in roster.values():
		var player_name: String = String(info.get("name", ""))
		if not seen_names.has(player_name):
			seen_names.append(player_name)
	if roster.size() == 2:
		guest_accepted = true


func _on_host_player_left(_peer_id: int) -> void:
	# The refused attempts also leave; the test ends when the accepted guest does.
	if not guest_accepted or finishing:
		return
	check(seen_names.has("Guest-ok"), "the guest with the right code reached the roster")
	check(not seen_names.has("Guest-old") and not seen_names.has("Guest-code"), "refused guests never reached the roster (%s)" % [seen_names])
	_finish()


# --- client -----------------------------------------------------------------

func _run_client() -> void:
	await get_tree().create_timer(0.3).timeout
	var real_version: String = NetworkManager.game_version()
	ProjectSettings.set_setting("application/config/version", "0.0.0-test")
	var reason: int = await _attempt("Guest-old", "TEST")
	ProjectSettings.set_setting("application/config/version", real_version)
	check(reason == NetworkManager.Refusal.VERSION_MISMATCH, "another version is refused with VERSION_MISMATCH (got %s)" % reason)
	check(not NetworkManager.is_accepted, "and is not accepted")

	reason = await _attempt("Guest-code", "NOPE")
	check(reason == NetworkManager.Refusal.WRONG_CODE, "a wrong code is refused with WRONG_CODE (got %s)" % reason)

	reason = await _attempt("Guest-ok", "TEST")
	check(reason == NetworkManager.Refusal.NONE, "the right code is accepted")
	check(NetworkManager.is_accepted, "is_accepted is set")
	check(NetworkManager.players.size() == 2, "the roster names host and guest")
	await get_tree().create_timer(0.3).timeout
	_finish()


## Joins and waits for the host's answer: `Refusal.NONE` once accepted, the reason if refused,
## -1 on a timeout. Leaves the room settled for the next attempt.
func _attempt(player_name: String, code: String) -> int:
	NetworkManager.local_player_name = player_name
	var outcome: Array[int] = []
	var on_accept: Callable = func() -> void: outcome.append(NetworkManager.Refusal.NONE)
	var on_refuse: Callable = func(why: int) -> void: outcome.append(why)
	NetworkManager.join_accepted.connect(on_accept)
	NetworkManager.join_refused.connect(on_refuse)
	if NetworkManager.join_room("127.0.0.1", PORT, code) != OK:
		outcome.append(-1)
	var waited: float = 0.0
	while outcome.is_empty() and waited < STEP_TIMEOUT_SEC:
		await get_tree().process_frame
		waited += get_process_delta_time()
	NetworkManager.join_accepted.disconnect(on_accept)
	NetworkManager.join_refused.disconnect(on_refuse)
	# A refusal closes the connection on the next frame; let it settle before the next try.
	await get_tree().create_timer(0.3).timeout
	return outcome[0] if not outcome.is_empty() else -1
