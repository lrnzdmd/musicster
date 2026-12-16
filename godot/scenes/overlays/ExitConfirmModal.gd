class_name ExitConfirmModal
extends BaseModal

## Modal triggered by ESC or ESCI button.
## Adapts title, subtitle, and action buttons depending on whether the game is in LOBBY, WAITING ROOM, or IN MATCH.

enum ExitContext {
	APP_QUIT,
	LEAVE_ROOM,
	ABORT_MATCH
}

@onready var header: ModalHeader = %Header
@onready var title_lbl: Label = header.title_label
@onready var subtitle_lbl: Label = %SubtitleLabel
@onready var tip_lbl: Label = %TipLabel
@onready var confirm_btn: Button = %ConfirmButton
@onready var cancel_btn: Button = %CancelButton

signal resumed
signal aborted

var current_context: ExitContext = ExitContext.APP_QUIT
var resume_callback: Callable = Callable()

func _ready() -> void:
	super._ready()
	confirm_btn.pressed.connect(_on_confirm_pressed)
	cancel_btn.pressed.connect(_on_cancel_pressed)
	_update_ui()

func set_resume_callback(cb: Callable) -> void:
	resume_callback = cb

func _on_cancel_pressed() -> void:
	if resume_callback.is_valid():
		resume_callback.call()
	resumed.emit()
	close()

func on_esc() -> void:
	_on_cancel_pressed()


func set_context(ctx: ExitContext) -> void:
	current_context = ctx
	if is_inside_tree():
		_update_ui()

func _update_ui() -> void:
	match current_context:
		ExitContext.APP_QUIT:
			header.title = tr("EXIT_QUIT_TITLE")
			subtitle_lbl.text = tr("EXIT_QUIT_BODY")
			tip_lbl.text = tr("EXIT_TIP")
			confirm_btn.text = tr("EXIT_QUIT_CONFIRM")
			cancel_btn.text = tr("EXIT_CANCEL")
		ExitContext.LEAVE_ROOM:
			header.title = tr("EXIT_LEAVE_TITLE")
			subtitle_lbl.text = tr("EXIT_LEAVE_BODY")
			tip_lbl.text = tr("EXIT_LEAVE_TIP")
			confirm_btn.text = tr("EXIT_LEAVE_CONFIRM")
			cancel_btn.text = tr("EXIT_CANCEL")
		ExitContext.ABORT_MATCH:
			header.title = tr("EXIT_ABORT_TITLE")
			subtitle_lbl.text = tr("EXIT_BODY")
			tip_lbl.text = tr("EXIT_ABORT_TIP")
			confirm_btn.text = tr("EXIT_CONFIRM")
			cancel_btn.text = tr("PAUSE_RESUME")

func _on_confirm_pressed() -> void:
	aborted.emit()
	match current_context:
		ExitContext.APP_QUIT:
			AudioDirector.stop_stream()
			get_tree().quit()
		ExitContext.LEAVE_ROOM:
			NetworkManager.disconnect_session()
			close()
			SceneRouter.change_scene(SceneRouter.AppScene.LOBBY)
		ExitContext.ABORT_MATCH:
			AudioDirector.stop_stream()
			NetworkManager.disconnect_session()
			close()
			SceneRouter.change_scene(SceneRouter.AppScene.LOBBY)
