class_name MatchLifecycle
extends Node

## How a match ends and what happens when the network drops (docs/REFACTOR_PLAN.md, Phase 5).
##
## One behaviour for every mode, so the three scenes can no longer drift apart:
##  - **The host disconnects** (seen by a client): the scene is stopped through its own
##    `on_exit()`, the session is closed, the player is told, and the lobby opens.
##  - **A player leaves**: re-emitted as `player_left` so the mode, which owns the rules, can
##    skip their turn or end the match. Nothing is decided here.
##  - **The menu button**: `open_pause_menu()`.
##
## A child of the mode scene. The scene is expected to offer `on_exit()` (the router calls it
## too before freeing the scene, so it has to be safe to call twice).

## A player other than the local one dropped out of the room.
signal player_left(peer: int)

## The host's connection was lost and the lobby is about to open. Emitted before `on_exit()`.
signal host_lost


func _ready() -> void:
	NetworkManager.player_left.connect(_on_player_left)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)


## The in-game pause menu every mode opens from its menu button.
func open_pause_menu() -> void:
	var modal: Node = load("res://scenes/overlays/PauseMenuModal.tscn").instantiate()
	var scene: Node = get_parent()
	var pause_sync: PauseSync = scene.get_node_or_null("%PauseSync") as PauseSync if scene else null
	if modal.has_method("setup"):
		modal.setup(self, pause_sync)
	OverlayManager.push_modal(modal)


## The exit confirmation every mode opens from its menu button.
func open_exit_modal() -> void:
	var modal: ExitConfirmModal = load("res://scenes/overlays/ExitConfirmModal.tscn").instantiate() as ExitConfirmModal
	modal.set_context(ExitConfirmModal.ExitContext.ABORT_MATCH)
	OverlayManager.push_modal(modal)


## Authority requests returning to the waiting room for all players.
func return_to_waiting_room() -> void:
	var has_peer: bool = multiplayer.has_multiplayer_peer() and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
	var is_multiplayer: bool = (NetworkManager.peer != null or has_peer) and not GameSession.is_single_player
	if not is_multiplayer:
		return
	if multiplayer.is_server():
		_client_return_to_waiting_room.rpc()


@rpc("authority", "call_local", "reliable")
func _client_return_to_waiting_room() -> void:
	var scene: Node = get_parent()
	if scene != null and scene.has_method("on_exit"):
		scene.on_exit()
	OverlayManager.clear_all_modals()
	AudioDirector.stop_stream()
	GameSession.reset_session()
	SceneRouter.change_scene(SceneRouter.AppScene.WAITING_ROOM)


func _on_player_left(peer: int) -> void:
	player_left.emit(peer)


func _on_server_disconnected() -> void:
	host_lost.emit()
	# Stop the scene first: once the session is closed its `_process` has no peer to ask.
	var scene: Node = get_parent()
	if scene != null and scene.has_method("on_exit"):
		scene.on_exit()
	NetworkManager.disconnect_session()
	MessageModal.show_message(tr("HOST_DISCONNECTED_TITLE"), tr("HOST_DISCONNECTED_BODY"))
	await get_tree().create_timer(0.1).timeout
	SceneRouter.change_scene(SceneRouter.AppScene.LOBBY)
