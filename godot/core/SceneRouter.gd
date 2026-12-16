extends Node

## Central Scene Router for Musicster.
## Handles macro scene changes (Lobby, WaitingRoom, Game) and background cross-fade.

enum AppScene {
	NONE,
	LOBBY,
	WAITING_ROOM,
	GAME
}

signal scene_changed(new_scene: AppScene)

var current_scene_type: AppScene = AppScene.NONE
var current_scene_node: Node = null

var scene_slot: Node = null

func _get_scene_slot() -> Node:
	if is_instance_valid(scene_slot):
		return scene_slot
	var tree: SceneTree = get_tree()
	if tree and tree.root:
		var main: Node = tree.root.get_node_or_null("Main")
		if main and main.has_node("SceneSlot"):
			scene_slot = main.get_node("SceneSlot")
			return scene_slot
		# Fallback directly to root or current scene if SceneSlot not found
		if tree.current_scene:
			return tree.current_scene
	return null

func change_scene(target_scene: AppScene, _data: Dictionary = {}) -> void:
	if current_scene_type == target_scene:
		return

	if current_scene_node:
		if current_scene_node.has_method("on_exit"):
			current_scene_node.on_exit()
		current_scene_node.queue_free()
		current_scene_node = null

	current_scene_type = target_scene
	var scene_path: String = ""

	match target_scene:
		AppScene.LOBBY:
			scene_path = "res://scenes/app/LobbyScene.tscn"
		AppScene.WAITING_ROOM:
			scene_path = "res://scenes/app/WaitingRoomScene.tscn"
		AppScene.GAME:
			# Every mode names its own scene: the router never asks which mode it is.
			scene_path = GameRules.active_mode.scene_path()

	if ResourceLoader.exists(scene_path):
		var packed: PackedScene = load(scene_path)
		current_scene_node = packed.instantiate()
		var slot: Node = _get_scene_slot()
		if slot:
			slot.add_child(current_scene_node)
		if current_scene_node.has_method("on_enter"):
			current_scene_node.on_enter(_data)

	scene_changed.emit(target_scene)
