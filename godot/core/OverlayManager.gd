extends Node

## Central Overlay & Modal Stack Manager for Musicster.
## Handles modal layers, modal dimmer fade, backdrop clicks, and priority ESC handling.

signal modal_opened(modal: Node)
signal modal_closed(modal: Node)

var modal_stack: Array[Node] = []
var dimmer_rect: ColorRect = null
var modal_container: Control = null

func _ready() -> void:
	call_deferred("_setup_nodes")

func _setup_nodes() -> void:
	var main: Node = get_tree().root.get_node_or_null("Main")
	if main:
		dimmer_rect = main.get_node_or_null("OverlayLayer/ModalDimmer")
		modal_container = main.get_node_or_null("OverlayLayer/ModalStack")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if not modal_stack.is_empty():
			# Close top-most modal
			var top_modal: Node = modal_stack.back()
			if top_modal.has_method("on_esc"):
				top_modal.on_esc()
			else:
				pop_modal(top_modal)
			get_viewport().set_input_as_handled()
		else:
			# Global ESC fallback: open confirmation / pause modal depending on current scene
			_trigger_global_esc()

func push_modal(modal: Node) -> void:
	modal_stack.append(modal)
	if modal_container:
		modal_container.add_child(modal)
	_update_dimmer()
	SoundManager.play("modal_open")
	modal_opened.emit(modal)

func pop_modal(modal: Node) -> void:
	var idx: int = modal_stack.find(modal)
	if idx != -1:
		modal_stack.remove_at(idx)
		modal.queue_free()
		_update_dimmer()
		modal_closed.emit(modal)

func is_any_modal_open() -> bool:
	return not modal_stack.is_empty()

func clear_all_modals() -> void:
	while not modal_stack.is_empty():
		pop_modal(modal_stack.back())

## How much a modal fades when another one opens on top of it. The dimmer sits under the
## whole stack, so without this two cream sheets read as one.
const BURIED_MODAL_TINT: Color = Color(0.42, 0.42, 0.46, 1.0)
## The z_index gap between two stacked modals. A node inside a modal may raise its own z_index
## to poke over its neighbours (the avatar stickers do); z_index is global to the canvas layer,
## so without this gap it would also poke over the modal opened on top.
const MODAL_Z_STEP: int = 16

func _update_dimmer() -> void:
	_restack_modals()
	_tint_buried_modals()
	if not dimmer_rect:
		return
	var empty: bool = modal_stack.is_empty()
	dimmer_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE if empty else Control.MOUSE_FILTER_STOP
	JuiceProfile.get_default().modals.dimmer_fade.tween_property(create_tween(), dimmer_rect, ^"modulate:a", 0.0 if empty else 1.0)

## Each modal draws above every node of the modals under it, raised z_index included.
func _restack_modals() -> void:
	for i in modal_stack.size():
		var modal: CanvasItem = modal_stack[i] as CanvasItem
		if modal != null and is_instance_valid(modal):
			modal.z_index = i * MODAL_Z_STEP

## Every modal but the top one is tinted down. Only the RGB of `modulate` is touched: the
## modals' own open/close fades animate its alpha.
func _tint_buried_modals() -> void:
	var top_index: int = modal_stack.size() - 1
	for i in modal_stack.size():
		var modal: CanvasItem = modal_stack[i] as CanvasItem
		if modal == null or not is_instance_valid(modal):
			continue
		var tint: Color = BURIED_MODAL_TINT if i < top_index else Color.WHITE
		modal.modulate = Color(tint.r, tint.g, tint.b, modal.modulate.a)

func _trigger_global_esc() -> void:
	match SceneRouter.current_scene_type:
		SceneRouter.AppScene.LOBBY:
			var exit_modal_scene: PackedScene = preload("res://scenes/overlays/ExitConfirmModal.tscn")
			var modal: ExitConfirmModal = exit_modal_scene.instantiate() as ExitConfirmModal
			modal.set_context(ExitConfirmModal.ExitContext.APP_QUIT)
			push_modal(modal)
		SceneRouter.AppScene.WAITING_ROOM:
			PauseMenuModal.open_for_waiting_room()
		SceneRouter.AppScene.GAME:
			var scene: Node = SceneRouter.current_scene_node
			var lifecycle: MatchLifecycle = scene.get_node_or_null("%MatchLifecycle") as MatchLifecycle if scene else null
			if lifecycle != null:
				lifecycle.open_pause_menu()
			else:
				var pause_menu_scene: PackedScene = preload("res://scenes/overlays/PauseMenuModal.tscn")
				var pause_menu: Node = pause_menu_scene.instantiate()
				push_modal(pause_menu)
		_:
			var exit_modal_scene: PackedScene = preload("res://scenes/overlays/ExitConfirmModal.tscn")
			var modal: ExitConfirmModal = exit_modal_scene.instantiate() as ExitConfirmModal
			modal.set_context(ExitConfirmModal.ExitContext.APP_QUIT)
			push_modal(modal)
