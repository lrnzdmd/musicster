class_name PauseSync
extends Node

## The "who paused the match" protocol every mode shares (docs/REFACTOR_PLAN.md, Phase 5).
##
## Any player may pause, only the player who paused may resume. The host (or the single
## player, who has no multiplayer peer) is the authority: clients ask it by RPC, it decides,
## and it tells every peer. On each peer this node shows the `RemotePauseOverlay` and emits
## `pause_changed`; what pausing MEANS (stop the cassette, freeze the timer, mute the effects)
## is the mode's business, connected to that signal.
##
## It is a child of the mode scene with the same name on every peer, which is what lets its
## RPCs find each other. Pauses that come from a modal (settings, exit) are not handled here:
## they are the scene's own `OverlayManager` hooks.

## Emitted on every peer when the match is paused or resumed, after the paused state is set
## and before the overlay is shown (pause) or after it is closed (resume).
## `by_name` is the pauser as the players know them; `is_authority` is true on the peer
## that decided (host or solo), which a few modes treat differently.
signal pause_changed(paused: bool, by_name: String, is_authority: bool)

const OVERLAY_SCENE: PackedScene = preload("res://scenes/overlays/RemotePauseOverlay.tscn")

## Peer that paused, known on the authority only; -1 when nobody paused.
var paused_by_peer: int = -1
## Name of the pauser, synced to every peer so the resume check works everywhere.
var paused_by_name: String = ""


func _ready() -> void:
	NetworkManager.player_left.connect(_on_player_left)


func _authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


## Only the pauser may resume, so a pauser who drops out (a crash, a lost connection) would leave
## the table frozen for good: the authority lifts their pause.
func _on_player_left(peer_id: int) -> void:
	if _authority() and paused_by_peer == peer_id:
		_decide(false, peer_id)


func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1


func _local_name() -> String:
	return NetworkManager.players.get(_local_peer(), {}).get("name", NetworkManager.local_player_name)


func is_paused() -> bool:
	return paused_by_peer != -1 or not paused_by_name.is_empty()


## True when the local player is the one who paused.
func is_local_pauser() -> bool:
	return is_paused() and paused_by_name == _local_name()


## The pause button: pauses, or resumes when the local player is already the pauser.
func request_pause() -> void:
	if is_paused():
		if is_local_pauser():
			request_resume()
		return
	if _authority():
		_decide(true, _local_peer())
	else:
		_server_request_pause.rpc_id(1)


## Only the pauser can resume; anybody else's request is ignored on the spot.
func request_resume() -> void:
	if not is_local_pauser():
		return
	if _authority():
		_decide(false, _local_peer())
	else:
		_server_request_resume.rpc_id(1)


@rpc("any_peer", "reliable")
func _server_request_pause() -> void:
	if _authority() and paused_by_peer == -1:
		_decide(true, multiplayer.get_remote_sender_id())


@rpc("any_peer", "reliable")
func _server_request_resume() -> void:
	if _authority() and paused_by_peer == multiplayer.get_remote_sender_id():
		_decide(false, paused_by_peer)


## Authority only: records the pause, applies it here and tells every other peer.
func _decide(pause: bool, peer_id: int) -> void:
	if pause:
		paused_by_peer = peer_id
		paused_by_name = NetworkManager.players.get(peer_id, {}).get("name", "Giocatore %d" % peer_id)
		pause_changed.emit(true, paused_by_name, true)
		_show_overlay(paused_by_name, peer_id == _local_peer())
	else:
		paused_by_peer = -1
		paused_by_name = ""
		dismiss_overlay()
		pause_changed.emit(false, "", true)
	announce(pause, paused_by_name)


## Authority only: tells the other peers the match is (not) paused by `by_name`. `_decide`
## uses it; a scene whose own modal pauses the table for everyone (the host opening the exit
## dialog) can use it too, without touching the pauser state.
func announce(pause: bool, by_name: String) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_sync_remote_pause.rpc(pause, by_name)


@rpc("authority", "call_local", "reliable")
func _sync_remote_pause(pause: bool, by_name: String) -> void:
	if _authority():
		return # the authority already applied it (or this is a single-player match)
	if pause:
		paused_by_name = by_name
		pause_changed.emit(true, by_name, false)
		_show_overlay(by_name, by_name == _local_name())
	else:
		paused_by_name = ""
		dismiss_overlay()
		pause_changed.emit(false, "", false)


## Forgets the pause and closes its overlay without emitting anything: for a scene that is
## being torn down, where resuming the audio or telling peers would be wrong.
func reset() -> void:
	paused_by_peer = -1
	paused_by_name = ""
	dismiss_overlay()


## Closes the pause overlay if one is open.
func dismiss_overlay() -> void:
	for modal: Node in OverlayManager.modal_stack.duplicate():
		if modal is RemotePauseOverlay:
			OverlayManager.pop_modal(modal)


## `mine` is true when the local player is the pauser: they get the RIPRENDI button.
func _show_overlay(by_name: String, mine: bool) -> void:
	dismiss_overlay() # a duplicated RPC must not stack two overlays
	var overlay: RemotePauseOverlay = OVERLAY_SCENE.instantiate() as RemotePauseOverlay
	overlay.set_paused_by(tr("CHAT_YOU").strip_edges() if mine else by_name)
	if mine:
		overlay.set_resume_callback(request_resume)
	OverlayManager.push_modal(overlay)
