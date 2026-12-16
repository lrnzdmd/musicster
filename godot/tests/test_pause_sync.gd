extends Node

## Two real ENet processes on loopback 17781: --pause-host / --pause-client.
## Walks the pause protocol across the network (docs/REFACTOR_PLAN.md, Phase 5):
##   1. the guest pauses            -> both peers see "Guest paused", one overlay each
##   2. the host (not the pauser) tries to resume -> ignored
##   3. the guest resumes           -> both peers see the resume, no overlay left
##   4. the host pauses (asked over RPC by the guest) -> the guest sees "Host paused"
##   5. the guest (not the pauser) tries to resume -> ignored
##   6. the host resumes            -> both peers see the resume
## Each process checks the sequence of `pause_changed` events and overlays it saw.
## The ask RPC is harness-only test input, never a production payload.

const PORT: int = 17781
const TIMEOUT_SEC: float = 20.0

var sync: PauseSync
var is_host: bool = false
var events: Array[String] = []
var overlays: Array[int] = []
var ignored_resume: Array[bool] = []
var elapsed: float = 0.0
var started: bool = false
var finishing: bool = false


func _ready() -> void:
	is_host = OS.get_cmdline_user_args().has("--pause-host")
	NetworkManager.local_player_name = "Host" if is_host else "Guest"
	sync = PauseSync.new()
	sync.name = "PauseSync"
	add_child(sync)
	sync.pause_changed.connect(_on_pause_changed)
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
		print("[FAIL] ENet test timed out after ", events.size(), " events: ", events)
		get_tree().quit(1)


func _roster_changed(roster: Dictionary) -> void:
	# The guest opens the sequence once both players are in the roster.
	if started or is_host or roster.size() != 2:
		return
	started = true
	await get_tree().create_timer(0.4).timeout
	sync.request_pause()


func _on_pause_changed(paused: bool, by_name: String, is_authority: bool) -> void:
	events.append("%s|%s|%s" % ["p" if paused else "r", by_name, is_authority])
	_after_event.call_deferred()


func _overlay_count() -> int:
	var count: int = 0
	for modal: Node in OverlayManager.modal_stack:
		if modal is RemotePauseOverlay:
			count += 1
	return count


func _after_event() -> void:
	overlays.append(_overlay_count())
	var n: int = events.size()
	if is_host:
		if n == 1:
			sync.request_resume() # the host did not pause: must be ignored
			await get_tree().create_timer(0.4).timeout
			ignored_resume.append(sync.is_paused())
		elif n == 3:
			await get_tree().create_timer(0.8).timeout
			sync.request_resume()
		elif n == 4:
			_finish()
	else:
		if n == 1:
			# Give the host time to try (and fail) to resume first.
			await get_tree().create_timer(1.0).timeout
			sync.request_resume()
		elif n == 2:
			_ask_host_to_pause.rpc_id(1)
		elif n == 3:
			# The guest did not pause. Its own check ignores the button; a forged request
			# straight to the host must be refused by the host too.
			sync.request_resume()
			sync._server_request_resume.rpc_id(1)
			await get_tree().create_timer(0.3).timeout
			ignored_resume.append(sync.is_paused())
		elif n == 4:
			_finish()


@rpc("any_peer", "reliable")
func _ask_host_to_pause() -> void:
	if is_host:
		sync.request_pause()


func _finish() -> void:
	if finishing:
		return
	finishing = true
	var expected: Array[String]
	if is_host:
		expected = ["p|Guest|true", "r||true", "p|Host|true", "r||true"]
	else:
		expected = ["p|Guest|false", "r||false", "p|Host|false", "r||false"]
	var ok: bool = true
	if events != expected:
		print("[FAIL] events ", events, " expected ", expected)
		ok = false
	if overlays != [1, 0, 1, 0]:
		print("[FAIL] overlays ", overlays, " expected [1, 0, 1, 0]")
		ok = false
	if ignored_resume != [true]:
		print("[FAIL] a resume from a non-pauser was not ignored: ", ignored_resume)
		ok = false
	if ok:
		print("[ok] pause protocol over ENet: %s" % ("host" if is_host else "guest"))
	# Let the last RPC reach the other peer before this process disappears.
	await get_tree().create_timer(0.6).timeout
	NetworkManager.disconnect_session()
	await get_tree().process_frame
	get_tree().quit(0 if ok else 1)
