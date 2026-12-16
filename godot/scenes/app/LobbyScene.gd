extends Control

## Main menu / Lobby scene for Musicster.
## Replicates the exact dimensions, positions, animated background, and widgets from working/mickigodot,
## while preserving our clean, modular OverlayManager modal architecture.

@onready var title_box: Control = $CenterContainer/VBoxContainer/TitleBox
@onready var logo_texture: TextureRect = $CenterContainer/VBoxContainer/TitleBox/LogoTexture

@onready var single_player_btn: Button = $CenterContainer/VBoxContainer/ButtonsContainer/SinglePlayerButton
@onready var play_btn: Button = $CenterContainer/VBoxContainer/ButtonsContainer/PlayButton
@onready var collection_btn: Button = $CenterContainer/VBoxContainer/ButtonsContainer/CollectionButton
@onready var settings_btn: Button = $CenterContainer/VBoxContainer/ButtonsContainer/SettingsButton

@onready var cassette_profile: Control = $CassetteProfile
@onready var pronto_sticker: Control = $CassetteProfile/ProntoSticker
## The player's avatar sticker; clicking it opens the avatar picker.
@onready var avatar_button: Button = %AvatarButton
@onready var avatar_sticker: AvatarSticker = %Avatar
@onready var name_line_edit: LineEdit = %PlayerNameInput

@onready var music_background: Control = $MusicBackground

@onready var achievements_btn: Button = $FooterButtons/AchievementsButton
@onready var quit_btn: Button = $FooterButtons/QuitButton
@onready var quick_settings_btn: Button = $FooterButtons/QuickSettingsButton
@onready var version_label: Label = $TopRightControls/VersionLabel

func _ready() -> void:
	if logo_texture and title_box:
		logo_texture.pivot_offset = title_box.custom_minimum_size * 0.5
	version_label.text = tr("LOBBY_VERSION") + ProjectSettings.get_setting("application/config/version", "x.x.x") as String
	_setup_buttons()
	_setup_profile_box()

	# Initial focus on GIOCATORE SINGOLO
	if single_player_btn:
		single_player_btn.call_deferred("grab_focus")
	elif play_btn:
		play_btn.call_deferred("grab_focus")

## Called by SceneRouter when entering the lobby.
func on_enter(_data: Dictionary = {}) -> void:
	AudioDirector.start_lobby_music()
	Tutorials.show_intro(&"screen_welcome")

## Called by SceneRouter when leaving the lobby (e.g., starting a game).
func on_exit() -> void:
	AudioDirector.stop_lobby_music(true)

func _setup_buttons() -> void:
	var buttons: Array[Button] = [
		single_player_btn,
		play_btn,
		collection_btn,
		settings_btn,
		achievements_btn,
		quit_btn,
		quick_settings_btn,
		avatar_button
	]

	# The lobby look is smaller on purpose: the theme's pressed box already carries the
	# "it went in" cue by dropping its shadow, so the juice only adds the give.
	for btn in buttons:
		if not btn:
			continue
		ButtonJuice.attach(btn, null, ButtonJuice.Style.LOBBY, true)

	# Connect action signals
	if single_player_btn:
		single_player_btn.pressed.connect(_on_single_player_pressed)
	play_btn.pressed.connect(_on_play_pressed)
	collection_btn.pressed.connect(_on_collection_pressed)
	settings_btn.pressed.connect(_on_settings_pressed)
	achievements_btn.pressed.connect(_on_achievements_pressed)
	Progression.achievement_unlocked.connect(_refresh_achievements_button.unbind(1))
	_refresh_achievements_button()
	quit_btn.pressed.connect(_on_exit_pressed)
	avatar_button.pressed.connect(_on_avatar_pressed)
	quick_settings_btn.pressed.connect(_on_settings_pressed)

func _punch_button(btn: Button) -> void:
	if not btn:
		return
	ButtonJuice.attach(btn, null, ButtonJuice.Style.LOBBY, true).punch()

# Player profile
func _setup_profile_box() -> void:
	var initial_name: String = SettingsManager.player_name if not SettingsManager.player_name.is_empty() else NetworkManager.local_player_name
	if initial_name.is_empty():
		initial_name = "Dr. GanjaWeed"

	name_line_edit.text = initial_name
	NetworkManager.local_player_name = initial_name
	_refresh_avatar()
	Avatars.avatar_changed.connect(_refresh_avatar.unbind(1))

	name_line_edit.text_changed.connect(_on_name_text_changed)
	name_line_edit.text_submitted.connect(_on_name_submitted)
	name_line_edit.focus_exited.connect(_on_name_focus_exited)
	name_line_edit.focus_entered.connect(_on_name_focus_entered)

func _refresh_avatar() -> void:
	avatar_sticker.show_avatar(Avatars.local_def(), Avatars.frame_of(AvatarCatalog.Pose.IDLE))

func _on_name_text_changed(new_text: String) -> void:
	SoundManager.play("chip_clack", randf_range(0.96, 1.04))
	var trimmed: String = new_text.strip_edges()
	NetworkManager.local_player_name = trimmed if not trimmed.is_empty() else tr("LOBBY_GUEST")

func _on_name_submitted(_new_text: String) -> void:
	_commit_player_name()
	play_btn.grab_focus()

func _on_name_focus_entered() -> void:
	SoundManager.play_chip_clack()
	_pop_avatar()

func _on_name_focus_exited() -> void:
	_commit_player_name()

func _commit_player_name() -> void:
	var current: String = name_line_edit.text.strip_edges()
	if current.is_empty():
		current = "Dr. GanjaWeed"
		name_line_edit.text = current

	NetworkManager.local_player_name = current
	SettingsManager.player_name = current
	SettingsManager.save_settings()
	_pop_avatar()
	SoundManager.play("token_bling")

func _pop_avatar() -> void:
	avatar_button.pivot_offset = avatar_button.size * 0.5
	Juice.pop(avatar_button, JuiceProfile.get_default().seat.chip_pop)

func _on_avatar_pressed() -> void:
	_punch_button(avatar_button)
	SoundManager.play_card_place()
	var picker_scene: PackedScene = preload("res://scenes/overlays/AvatarPickerModal.tscn")
	OverlayManager.push_modal(picker_scene.instantiate())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if not OverlayManager.is_any_modal_open():
			_on_exit_pressed()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_focus_next"):
		var focused_control: Control = get_viewport().gui_get_focus_owner()
		if focused_control == null:
			play_btn.grab_focus()
			get_viewport().set_input_as_handled()

func _on_single_player_pressed() -> void:
	if single_player_btn:
		_punch_button(single_player_btn)
	SoundManager.play_card_place()
	var sp_modal_scene: PackedScene = preload("res://scenes/overlays/SinglePlayerModal.tscn")
	var modal: Node = sp_modal_scene.instantiate()
	OverlayManager.push_modal(modal)

func _on_play_pressed() -> void:
	_punch_button(play_btn)
	SoundManager.play_card_place()
	var play_modal_scene: PackedScene = preload("res://scenes/overlays/PlayModal.tscn")
	var modal: Node = play_modal_scene.instantiate()
	OverlayManager.push_modal(modal)

func _on_collection_pressed() -> void:
	_punch_button(collection_btn)
	SoundManager.play_card_place()
	var collection_modal_scene: PackedScene = preload("res://scenes/overlays/CollectionModal.tscn")
	var modal: Node = collection_modal_scene.instantiate()
	OverlayManager.push_modal(modal)

func _on_achievements_pressed() -> void:
	_punch_button(achievements_btn)
	SoundManager.play_card_place()
	var achievements_modal_scene: PackedScene = preload("res://scenes/overlays/AchievementsModal.tscn")
	var modal: AchievementsModal = achievements_modal_scene.instantiate() as AchievementsModal
	modal.closed.connect(_refresh_achievements_button)
	OverlayManager.push_modal(modal)

## "TROFEI", or "TROFEI +2" while two unlocked ones have not been looked at yet.
func _refresh_achievements_button() -> void:
	var unseen: int = Progression.unseen_count()
	achievements_btn.text = tr("ACHIEVEMENTS_BUTTON_NEW") % unseen if unseen > 0 else tr("ACHIEVEMENTS_BUTTON")

func _on_settings_pressed() -> void:
	_punch_button(settings_btn)
	if quick_settings_btn:
		_punch_button(quick_settings_btn)
	SoundManager.play_card_place()
	var settings_modal_scene: PackedScene = preload("res://scenes/overlays/SettingsModal.tscn")
	var modal: Node = settings_modal_scene.instantiate()
	OverlayManager.push_modal(modal)

func _on_exit_pressed() -> void:
	if OverlayManager.is_any_modal_open():
		return
	_punch_button(quit_btn)
	SoundManager.play_chip_clack()
	var exit_modal_scene: PackedScene = preload("res://scenes/overlays/ExitConfirmModal.tscn")
	var modal: ExitConfirmModal = exit_modal_scene.instantiate() as ExitConfirmModal
	modal.set_context(ExitConfirmModal.ExitContext.APP_QUIT)
	OverlayManager.push_modal(modal)
