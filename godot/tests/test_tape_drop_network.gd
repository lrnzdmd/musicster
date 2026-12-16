extends Node

## Two real ENet processes on loopback 17786: --tape-host / --tape-client.
## Walks the turn handoff across the network (docs/ARCHITECTURE.md §4 "Turn handoff"):
##   A. the host drops on the lead-in, and the client's tape drops with it at full time
##   B. a client whose track is still loading holds the drop for everybody
##   C. the client whose turn it is starts it early with a click
##   D. the host cannot start another player's turn early
## The harness RPCs stand in for a mode's phase broadcast; they are test input only.

const PORT: int = 17786
const TIMEOUT_SEC: float = 40.0
## Seconds the client keeps its track "loading" past the lead-in in step B.
const LATE_TRACK_SEC: float = 1.0

var is_host: bool = false
var tape: TapeDrop
var cassette: CassettePlayer
var loading: bool = false
var step: String = ""
var drops: int = 0
var failures: int = 0
var elapsed: float = 0.0
var started: bool = false
var finishing: bool = false


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	is_host = OS.get_cmdline_user_args().has("--tape-host")
	NetworkManager.local_player_name = "Host" if is_host else "Guest"
	cassette = (load("res://scenes/ui/CassettePlayer.tscn") as PackedScene).instantiate() as CassettePlayer
	cassette.name = "Cassette"
	add_child(cassette)
	tape = TapeDrop.new()
	tape.name = "TapeDrop"
	tape.cassette = cassette
	tape.audio_ready_check = func() -> bool: return not loading
	add_child(tape)
	tape.dropped.connect(_on_dropped)
	NetworkManager.roster_updated.connect(_roster_changed)
	if is_host:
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
		print("[FAIL] ENet test timed out at step ", step, " after ", drops, " drops")
		get_tree().quit(1)


func _lead() -> float:
	return JuiceProfile.get_default().stinger.lead_in_seconds(TapeDrop.Kind.TURN)


func _roster_changed(roster: Dictionary) -> void:
	if started or not is_host or roster.size() != 2:
		return
	started = true
	await get_tree().create_timer(0.4).timeout
	_run_host()


func _run_host() -> void:
	var client_id: int = multiplayer.get_peers()[0]
	var lead: float = _lead()
	var seconds: float = await _phase("A", 1)
	check(seconds >= lead - 0.05 and seconds < lead + 1.2, "A: the host drops on the lead-in (%.2f s, lead %.2f s)" % [seconds, lead])
	seconds = await _phase("B", 1)
	check(seconds >= lead + LATE_TRACK_SEC - 0.1, "B: the host waits for the client's track (%.2f s)" % seconds)
	seconds = await _phase("C", client_id)
	check(seconds < lead - 0.5, "C: the client whose turn it is starts it early (%.2f s)" % seconds)
	seconds = await _phase("D", client_id, true)
	check(seconds >= lead - 0.05, "D: the host cannot start another player's turn early (%.2f s)" % seconds)
	await get_tree().create_timer(0.5).timeout
	_harness_done.rpc()
	await get_tree().create_timer(0.5).timeout
	_finish()


## Starts a held phase on both peers and returns the seconds the host held it.
func _phase(name: String, actor: int, host_tries_skip: bool = false) -> float:
	var start: int = Time.get_ticks_msec()
	_harness_phase.rpc(name, actor)
	if host_tries_skip:
		await get_tree().create_timer(0.3).timeout
		check(not tape.can_skip_locally(), "%s: the host may not start the client's turn" % name)
		tape.request_skip()
	if tape.is_holding():
		await tape.dropped
	var seconds: float = (Time.get_ticks_msec() - start) / 1000.0
	await get_tree().create_timer(0.4).timeout
	return seconds


@rpc("authority", "call_local", "reliable")
func _harness_phase(name: String, actor: int) -> void:
	step = name
	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, actor)
	if is_host:
		return
	check(tape.is_holding() and cassette.is_armed() and not cassette.is_playing, "%s: the client holds its tape, armed" % name)
	if name == "B":
		loading = true
		await get_tree().create_timer(_lead() + LATE_TRACK_SEC).timeout
		loading = false
	elif name == "C":
		await get_tree().create_timer(0.3).timeout
		check(tape.can_skip_locally(), "C: the client may start its own turn")
		tape.request_skip()


func _on_dropped() -> void:
	drops += 1
	check(cassette.is_playing and cassette.time_left == 30.0, "%s: on the %s the drop starts the cassette at full time" % [step, "host" if is_host else "client"])


@rpc("authority", "reliable")
func _harness_done() -> void:
	check(drops == 4, "the client saw one drop per phase (%d)" % drops)
	_finish()


func _finish() -> void:
	finishing = true
	print("TAPE DROP NETWORK RESULT (%s): " % ("host" if is_host else "client"), "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
