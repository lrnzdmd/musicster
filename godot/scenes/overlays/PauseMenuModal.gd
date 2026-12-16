class_name PauseMenuModal
extends BaseModal

## In-game menu modal.
## Provides options to resume the match, open settings, toggle game pause, or exit to the main menu.
## In the waiting room (`open_for_waiting_room`) it is the same menu without PAUSA: there is no
## match to pause, and leaving asks the "leave the room" confirmation.

enum Context { MATCH, WAITING_ROOM }

signal resumed
signal settings_requested
signal pause_requested
signal exit_requested

@onready var header: ModalHeader = %Header
@onready var resume_btn: Button = %ResumeButton
@onready var settings_btn: Button = %SettingsButton
@onready var tutorial_btn: Button = %TutorialButton
@onready var pause_btn: Button = %PauseButton
@onready var exit_btn: Button = %ExitButton

var lifecycle: MatchLifecycle = null
var pause_sync: PauseSync = null
## Set before the modal enters the tree.
var context: Context = Context.MATCH


## The waiting room's menu: its MENU button and ESC both open it.
static func open_for_waiting_room() -> void:
	var modal: PauseMenuModal = load("res://scenes/overlays/PauseMenuModal.tscn").instantiate() as PauseMenuModal
	modal.context = Context.WAITING_ROOM
	OverlayManager.push_modal(modal)


func setup(p_lifecycle: MatchLifecycle = null, p_pause_sync: PauseSync = null) -> void:
	lifecycle = p_lifecycle
	pause_sync = p_pause_sync


func _ready() -> void:
	super._ready()
	header.title = tr("PAUSE_MENU_TITLE")
	header.kicker = tr("PAUSE_MENU_KICKER")
	resume_btn.text = tr("PAUSE_MENU_RESUME")
	settings_btn.text = tr("PAUSE_MENU_SETTINGS")
	tutorial_btn.text = tr("TUTORIAL_HOW_TO_PLAY")
	pause_btn.text = tr("PAUSE_MENU_PAUSE")
	exit_btn.text = tr("PAUSE_MENU_EXIT")
	if context == Context.WAITING_ROOM:
		header.kicker = tr("PODIUM_WAITING_ROOM")
		resume_btn.text = tr("WR_MENU_RESUME")
		pause_btn.visible = false
		# A match starting (or the room being left) under an open menu must not leave it on top.
		var room: Node = SceneRouter.current_scene_node
		if room != null:
			room.tree_exiting.connect(_on_room_scene_exiting, CONNECT_ONE_SHOT)

	resume_btn.pressed.connect(_on_resume_pressed)
	settings_btn.pressed.connect(_on_settings_pressed)
	tutorial_btn.pressed.connect(_on_tutorial_pressed)
	pause_btn.pressed.connect(_on_pause_pressed)
	exit_btn.pressed.connect(_on_exit_pressed)

	for btn: Button in [resume_btn, settings_btn, tutorial_btn, pause_btn, exit_btn]:
		ButtonJuice.attach(btn)


func _on_room_scene_exiting() -> void:
	if is_inside_tree() and not is_queued_for_deletion() and OverlayManager.modal_stack.has(self):
		close()


func on_esc() -> void:
	_on_resume_pressed()


func _on_resume_pressed() -> void:
	resumed.emit()
	close()


func _on_settings_pressed() -> void:
	settings_requested.emit()
	var settings_modal_scene: PackedScene = preload("res://scenes/overlays/SettingsModal.tscn")
	var modal: Node = settings_modal_scene.instantiate()
	OverlayManager.push_modal(modal)


func _on_tutorial_pressed() -> void:
	Tutorials.show_intro(GameRules.active_mode.tutorial_id(), true)


func _on_pause_pressed() -> void:
	pause_requested.emit()
	close()
	if pause_sync != null:
		pause_sync.request_pause()
	else:
		var scene: Node = SceneRouter.current_scene_node
		if scene != null:
			var ps: PauseSync = scene.get_node_or_null("%PauseSync") as PauseSync
			if ps != null:
				ps.request_pause()


func _on_exit_pressed() -> void:
	exit_requested.emit()
	close()
	if context == Context.WAITING_ROOM:
		var leave_modal: ExitConfirmModal = preload("res://scenes/overlays/ExitConfirmModal.tscn").instantiate() as ExitConfirmModal
		leave_modal.set_context(ExitConfirmModal.ExitContext.LEAVE_ROOM)
		OverlayManager.push_modal(leave_modal)
		return
	if lifecycle != null:
		lifecycle.open_exit_modal()
	else:
		var scene: Node = SceneRouter.current_scene_node
		if scene != null:
			var lc: MatchLifecycle = scene.get_node_or_null("%MatchLifecycle") as MatchLifecycle
			if lc != null:
				lc.open_exit_modal()
				return
		var modal: ExitConfirmModal = preload("res://scenes/overlays/ExitConfirmModal.tscn").instantiate() as ExitConfirmModal
		modal.set_context(ExitConfirmModal.ExitContext.ABORT_MATCH)
		OverlayManager.push_modal(modal)
