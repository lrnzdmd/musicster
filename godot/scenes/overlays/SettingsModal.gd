class_name SettingsModal
extends BaseModal

## Modal allowing users to adjust Master Volume, Game Music Volume, Lobby Music Volume, Preview Volume, SFX Volume, Fullscreen, and Display settings.
##
## The volume sliders and the two toggles are SettingRows authored in the scene; the volume rows
## are percentages (0-100) while SettingsManager stores fractions.

var master_row: SettingRow
var game_music_row: SettingRow
var lobby_music_row: SettingRow
var preview_row: SettingRow
var sfx_row: SettingRow
var normalize_row: SettingRow
var fullscreen_row: SettingRow
var drag_drop_row: SettingRow
var tutorials_row: SettingRow
var replay_tutorials_btn: Button
## The CheckButtons inside the toggle rows (tests drive them directly).
var normalize_check: CheckButton
var fullscreen_check: CheckButton
var drag_drop_check: CheckButton
var tutorials_check: CheckButton
var theme_option: OptionButton
var card_skin_option: OptionButton
var language_option: OptionButton
var save_btn: Button
var cancel_btn: Button

var initial_master_volume: float = 1.0
var initial_game_music_volume: float = 0.8
var initial_lobby_music_volume: float = 0.5
var initial_preview_volume: float = 0.7
var initial_sfx_volume: float = 0.8
var initial_normalize_volume: bool = true
var initial_fullscreen: bool = false
var initial_drag_drop: bool = true
var initial_tutorials_enabled: bool = true
var initial_theme_name: String = ThemeManager.DEFAULT_THEME
var initial_card_skin: String = ""
var initial_language: String = "it"

func _ready() -> void:
	super._ready()

	master_row = find_child("MasterRow", true, false) as SettingRow
	game_music_row = find_child("GameMusicRow", true, false) as SettingRow
	lobby_music_row = find_child("LobbyMusicRow", true, false) as SettingRow
	preview_row = find_child("PreviewRow", true, false) as SettingRow
	sfx_row = find_child("SfxRow", true, false) as SettingRow
	normalize_row = find_child("NormalizeRow", true, false) as SettingRow
	fullscreen_row = find_child("FullscreenRow", true, false) as SettingRow
	drag_drop_row = find_child("DragDropRow", true, false) as SettingRow
	tutorials_row = find_child("TutorialsRow", true, false) as SettingRow
	replay_tutorials_btn = find_child("ReplayTutorialsButton", true, false) as Button
	normalize_check = normalize_row.control as CheckButton if normalize_row else null
	fullscreen_check = fullscreen_row.control as CheckButton if fullscreen_row else null
	drag_drop_check = drag_drop_row.control as CheckButton if drag_drop_row else null
	tutorials_check = tutorials_row.control as CheckButton if tutorials_row else null
	theme_option = find_child("ThemeOption", true, false) as OptionButton
	card_skin_option = find_child("CardSkinOption", true, false) as OptionButton
	language_option = find_child("LanguageOption", true, false) as OptionButton
	save_btn = find_child("SaveButton", true, false) as Button
	cancel_btn = find_child("CancelButton", true, false) as Button
	# The header's close button reverts, like CANCEL and ESC.
	var header: ModalHeader = find_child("Header", true, false) as ModalHeader
	if header:
		header.close_pressed.connect(_on_cancel_pressed)
	if master_row:
		master_row.value_changed.connect(_on_master_volume_changed)
	if game_music_row:
		game_music_row.value_changed.connect(_on_game_music_volume_changed)
	if lobby_music_row:
		lobby_music_row.value_changed.connect(_on_lobby_music_volume_changed)
	if preview_row:
		preview_row.value_changed.connect(_on_preview_volume_changed)
	if sfx_row:
		sfx_row.value_changed.connect(_on_sfx_volume_changed)
	if normalize_row:
		normalize_row.value_changed.connect(func(v: float) -> void: _on_normalize_toggled(v > 0.5))
	if fullscreen_row:
		fullscreen_row.value_changed.connect(func(v: float) -> void: _on_fullscreen_toggled(v > 0.5))
	if drag_drop_row:
		drag_drop_row.value_changed.connect(func(v: float) -> void: _on_drag_drop_toggled(v > 0.5))
	if tutorials_row:
		tutorials_row.value_changed.connect(func(v: float) -> void: SettingsManager.tutorials_enabled = v > 0.5)
	if replay_tutorials_btn:
		replay_tutorials_btn.pressed.connect(func() -> void:
			Tutorials.reset_all()
			replay_tutorials_btn.text = tr("TUTORIAL_REPLAY_DONE")
			SoundManager.play("star_sparkle")
		)
	if theme_option:
		theme_option.item_selected.connect(_on_theme_selected)
	if card_skin_option:
		card_skin_option.item_selected.connect(_on_card_skin_selected)
	if language_option:
		language_option.item_selected.connect(_on_language_selected)
	if save_btn:
		save_btn.pressed.connect(_on_save_pressed)
	if cancel_btn:
		cancel_btn.pressed.connect(_on_cancel_pressed)

	_load_current_values()
	Tutorials.show_intro(&"screen_settings")

func _load_current_values() -> void:
	initial_master_volume = SettingsManager.master_volume
	initial_game_music_volume = SettingsManager.game_music_volume
	initial_lobby_music_volume = SettingsManager.lobby_music_volume
	initial_preview_volume = SettingsManager.preview_volume
	initial_sfx_volume = SettingsManager.sfx_volume
	initial_normalize_volume = SettingsManager.normalize_volume
	initial_fullscreen = SettingsManager.fullscreen
	initial_drag_drop = SettingsManager.drag_drop_enabled
	initial_tutorials_enabled = SettingsManager.tutorials_enabled
	initial_theme_name = SettingsManager.theme_name
	initial_card_skin = SettingsManager.card_skin
	initial_language = SettingsManager.language

	# Loading is not a change by the player: no signal, so no SFX click and no re-apply.
	if master_row:
		master_row.set_value_no_signal(initial_master_volume * 100.0)
	if game_music_row:
		game_music_row.set_value_no_signal(initial_game_music_volume * 100.0)
	if lobby_music_row:
		lobby_music_row.set_value_no_signal(initial_lobby_music_volume * 100.0)
	if preview_row:
		preview_row.set_value_no_signal(initial_preview_volume * 100.0)
	if sfx_row:
		sfx_row.set_value_no_signal(initial_sfx_volume * 100.0)
	if normalize_row:
		normalize_row.set_value_no_signal(1.0 if initial_normalize_volume else 0.0)

	if fullscreen_row:
		fullscreen_row.set_value_no_signal(1.0 if initial_fullscreen else 0.0)
	if drag_drop_row:
		drag_drop_row.set_value_no_signal(1.0 if initial_drag_drop else 0.0)
	if tutorials_row:
		tutorials_row.set_value_no_signal(1.0 if initial_tutorials_enabled else 0.0)

	if theme_option and ThemeManager:
		theme_option.clear()
		var themes: PackedStringArray = ThemeManager.available_themes()
		var selected_idx: int = 0
		for i in range(themes.size()):
			var t_name: String = themes[i]
			var display_name: String
			match t_name:
				"neo-dark":
					display_name = "Neo Dark (Default)"
				"neo-light":
					display_name = "Neo Light"
				_:
					display_name = t_name.capitalize()
			var theme_locked: bool = not Progression.is_theme_unlocked(t_name)
			theme_option.add_item(_locked_text(display_name, Progression.unlocker_of_theme(t_name)) if theme_locked else display_name, i)
			theme_option.set_item_metadata(i, t_name)
			theme_option.set_item_disabled(i, theme_locked)
			if t_name == initial_theme_name:
				selected_idx = i
		theme_option.select(selected_idx)

	if card_skin_option and CardSkins:
		card_skin_option.clear()
		var current: StringName = CardSkins.resolve(StringName(initial_card_skin))
		for skin: CardSkin in CardSkins.available():
			var skin_locked: bool = not Progression.is_skin_unlocked(skin.id)
			card_skin_option.add_item(_locked_text(tr(skin.name_key), Progression.unlocker_of_skin(skin.id)) if skin_locked else tr(skin.name_key))
			card_skin_option.set_item_metadata(card_skin_option.item_count - 1, String(skin.id))
			card_skin_option.set_item_disabled(card_skin_option.item_count - 1, skin_locked)
			if skin.id == current:
				card_skin_option.select(card_skin_option.item_count - 1)

	if language_option:
		language_option.clear()
		for entry: Array in SettingsManager.LANGUAGES:
			language_option.add_item(entry[1], language_option.item_count)
			language_option.set_item_metadata(language_option.item_count - 1, entry[0])
		var lang_idx: int = 0
		for i in language_option.item_count:
			if str(language_option.get_item_metadata(i)) == initial_language:
				lang_idx = i
		language_option.select(lang_idx)

func _on_master_volume_changed(val: float) -> void:
	SettingsManager.master_volume = val / 100.0
	SettingsManager.apply_audio()

func _on_game_music_volume_changed(val: float) -> void:
	SettingsManager.game_music_volume = val / 100.0
	SettingsManager.apply_audio()

func _on_lobby_music_volume_changed(val: float) -> void:
	SettingsManager.lobby_music_volume = val / 100.0
	SettingsManager.apply_audio()

func _on_preview_volume_changed(val: float) -> void:
	SettingsManager.preview_volume = val / 100.0
	SettingsManager.apply_audio()

func _on_sfx_volume_changed(val: float) -> void:
	SettingsManager.sfx_volume = val / 100.0
	SettingsManager.apply_audio()
	# Play test clack so player hears the adjusted SFX volume level
	SoundManager.play_chip_clack()

func _on_normalize_toggled(toggled: bool) -> void:
	SettingsManager.normalize_volume = toggled
	SettingsManager.apply_audio()
	SoundManager.play_chip_clack()

func _on_fullscreen_toggled(toggled: bool) -> void:
	SettingsManager.fullscreen = toggled
	SettingsManager.apply_display()

func _on_drag_drop_toggled(toggled: bool) -> void:
	SettingsManager.drag_drop_enabled = toggled
	SoundManager.play_chip_clack()

## "Neo Light (sblocca con: Nome)" for a look the player has not earned yet.
func _locked_text(shown: String, unlocker: AchievementDef) -> String:
	if unlocker == null:
		return tr("ACHIEVEMENTS_LOCKED") % shown
	return tr("ACHIEVEMENTS_LOCKED_BY") % [shown, tr(unlocker.name_key)]

func _on_theme_selected(idx: int) -> void:
	if theme_option:
		var selected_theme: String = str(theme_option.get_item_metadata(idx))
		SettingsManager.theme_name = selected_theme
		SettingsManager.apply_theme()
		SoundManager.play_chip_clack()

func _on_card_skin_selected(idx: int) -> void:
	if card_skin_option:
		SettingsManager.card_skin = str(card_skin_option.get_item_metadata(idx))
		SettingsManager.apply_card_skin()
		SoundManager.play_chip_clack()

func _on_language_selected(idx: int) -> void:
	if language_option:
		var selected_lang: String = str(language_option.get_item_metadata(idx))
		SettingsManager.set_language(selected_lang)
		SoundManager.play_chip_clack()

func _on_save_pressed() -> void:
	SettingsManager.save_settings()
	close()

func _on_cancel_pressed() -> void:
	SettingsManager.master_volume = initial_master_volume
	SettingsManager.game_music_volume = initial_game_music_volume
	SettingsManager.lobby_music_volume = initial_lobby_music_volume
	SettingsManager.preview_volume = initial_preview_volume
	SettingsManager.sfx_volume = initial_sfx_volume
	SettingsManager.normalize_volume = initial_normalize_volume
	SettingsManager.fullscreen = initial_fullscreen
	SettingsManager.drag_drop_enabled = initial_drag_drop
	SettingsManager.tutorials_enabled = initial_tutorials_enabled
	SettingsManager.theme_name = initial_theme_name
	SettingsManager.card_skin = initial_card_skin
	SettingsManager.language = initial_language
	SettingsManager.apply_settings()
	close()
