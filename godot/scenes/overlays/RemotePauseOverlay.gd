class_name RemotePauseOverlay
extends BaseModal

## Remote Pause Overlay displayed when a host or remote player pauses the game.
## Two views of the same frozen table:
##   - the pauser (has a resume callback) sees "you paused" and RIPRENDI as the primary;
##   - everyone else sees who paused, three pulsing pips and "only <name> can resume",
##     with ABBANDONA as a dense button so leaving is possible but not the headline.
## ESC resumes for the pauser and does nothing for the others. A click on the backdrop
## never dismisses it.

signal resumed
signal aborted

@onready var header: ModalHeader = %Header
@onready var title_lbl: Label = header.title_label
@onready var subtitle_lbl: Label = %SubtitleLabel
@onready var tip_lbl: Label = %TipLabel
## The pauser's avatar sticker.
@onready var avatar: AvatarSticker = %Avatar
@onready var wait_pips: PulsePips = %WaitPips
@onready var resume_btn: Button = %ResumeButton
@onready var abort_btn: Button = %AbortButton

var resume_callback: Callable = Callable()
var _paused_by_name: String = ""

func _ready() -> void:
	close_on_backdrop = false  # Cannot dismiss pause by clicking outside
	super._ready()
	resume_btn.pressed.connect(_on_resume_pressed)
	abort_btn.pressed.connect(_on_abort_pressed)
	_refresh()

## True for the player who paused: only they were handed a way to resume.
func _is_pauser() -> bool:
	return resume_callback.is_valid()

func set_paused_by(player_name: String) -> void:
	_paused_by_name = player_name
	if is_node_ready():
		_refresh()

func set_resume_callback(cb: Callable) -> void:
	resume_callback = cb
	if is_node_ready():
		_refresh()

func _refresh() -> void:
	var pauser: bool = _is_pauser()
	var shown_name: String = _paused_by_name
	var peer_id: int = _find_peer_id(shown_name)
	if pauser:
		peer_id = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
		shown_name = str(NetworkManager.players.get(peer_id, {}).get("name", NetworkManager.local_player_name))
	subtitle_lbl.text = tr("GAME_PAUSE_SELF") if pauser else tr("GAME_PAUSE_SUBTITLE") % shown_name
	tip_lbl.text = "" if pauser else tr("GAME_PAUSE_WAIT") % shown_name
	tip_lbl.visible = not pauser
	wait_pips.visible = not pauser
	resume_btn.visible = pauser
	# A name the roster does not know shows no character rather than someone else's.
	avatar.show_avatar(Avatars.def_for_peer(peer_id) if peer_id > 0 else null, AvatarCatalog.get_default().frame_of(AvatarCatalog.Pose.IDLE))

## The caller passes a name, not an id; the roster is the only place the colour is known.
func _find_peer_id(player_name: String) -> int:
	for peer_id: int in NetworkManager.players:
		if str(NetworkManager.players[peer_id].get("name", "")) == player_name:
			return peer_id
	return -1

func _on_resume_pressed() -> void:
	if resume_callback.is_valid():
		resume_callback.call()
	resumed.emit()
	close()

func _on_abort_pressed() -> void:
	aborted.emit()
	AudioDirector.stop_stream()
	NetworkManager.disconnect_session()
	close()
	SceneRouter.change_scene(SceneRouter.AppScene.LOBBY)

func on_esc() -> void:
	# Only the pauser (who has a valid resume_callback) can dismiss with ESC
	if _is_pauser():
		_on_resume_pressed()
	# Non-pausers: ESC does nothing - they must wait for the pauser to resume
